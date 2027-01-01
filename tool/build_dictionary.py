#!/usr/bin/env python3
"""Builds assets/dict/jmdict.db, the offline dictionary, from open data.

Run:  python3 tool/build_dictionary.py

Lookups used to go to jisho.org one request at a time. Tapping a word in a
bubble checks every prefix from that character plus its deinflected forms
— tens of exact-match questions per tap — which a local index answers in
well under a millisecond, offline, and without leaning on an unofficial
API. jisho.org serves this same data (JMdict), so nothing is lost but its
WaniKani tags.

Sources, both redistributable, credited in the README and Settings:

  jmdict-simplified (JMdict, EDRDG)  CC BY-SA 4.0  the dictionary
  open-anki-jlpt-decks               MIT           JLPT levels N5-N1

Schema, built for one question — "which entries is this exact text?":

  form(text, entry, rank)   every kanji and kana spelling → entry id
  entry(id, data)           the entry as compact JSON, decoded in the app
  pos(code, text)           part-of-speech codes → their English names
  meta(key, value)          versions and counts, shown in Settings

Downloads are cached in tool/.cache/ (gitignored); delete it to refresh.
"""

import csv
import io
import json
import os
import re
import sqlite3
import sys
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CACHE = os.path.join(HERE, ".cache")
OUT_DIR = os.path.join(ROOT, "assets", "dict")
OUT = os.path.join(OUT_DIR, "jmdict.db")
VERSION_FILE = os.path.join(OUT_DIR, "version.txt")

JMDICT_RELEASE = ("https://api.github.com/repos/scriptin/"
                  "jmdict-simplified/releases/latest")
VOCAB_URL = ("https://raw.githubusercontent.com/jamsinclair/"
             "open-anki-jlpt-decks/main/src/n{level}.csv")


def log(msg):
    print(msg, flush=True)


def fetch(url, name):
    """Downloads to the cache, or returns what is already there."""
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, name)
    if not os.path.exists(path):
        log(f"  downloading {name}")
        req = urllib.request.Request(url, headers={"User-Agent": "manabee-build"})
        with urllib.request.urlopen(req, timeout=600) as r, open(path, "wb") as f:
            f.write(r.read())
    with open(path, "rb") as f:
        return f.read()


def load_jmdict():
    """The full English JMdict. Found on the release by substring: the
    filenames carry a build timestamp, so an exact name rots within days."""
    meta = json.loads(fetch(JMDICT_RELEASE, "jmdict.release.json"))
    for asset in meta["assets"]:
        n = asset["name"]
        if n.startswith("jmdict-eng-") and "common" not in n and n.endswith(".zip"):
            blob = fetch(asset["browser_download_url"], "jmdict-eng.zip")
            with zipfile.ZipFile(io.BytesIO(blob)) as z:
                return json.loads(z.read(z.namelist()[0])), meta["tag_name"]
    raise SystemExit("no jmdict-eng asset on the latest release")


def load_jlpt():
    """(level, spellings, readings, meaning) for every listed word. The lists
    are a community reconstruction — the JLPT has published none since 2010."""
    def split(text):
        for mark in "～〜~":
            text = text.replace(mark, "")
        parts = re.split(r"[;；、,/・]", re.sub(r"[（(].*?[)）]", "", text))
        return [p.strip() for p in parts if p.strip()]

    rows = []
    for level in (5, 4, 3, 2, 1):  # easiest first, so easier levels win
        data = fetch(VOCAB_URL.format(level=level), f"vocab-n{level}.csv").decode()
        for r in csv.DictReader(io.StringIO(data)):
            spellings = split(r["expression"])
            if spellings:
                rows.append((f"N{level}", spellings,
                             split(r["reading"]), r["meaning"]))
    return rows


def _words(text):
    """The telling words of a meaning, for comparing two of them."""
    small = {"to", "a", "an", "the", "of", "be", "in", "on", "at", "for", "or",
             "and", "etc", "e", "g", "i", "esp", "one", "s", "something",
             "someone", "with", "by", "as", "from", "up", "out", "it", "is"}
    found = re.findall(r"[a-z]+", text.lower())
    return {w for w in found if w not in small} or set(found)


def assign_levels(words, rows):
    """Entry id → (level, spelling, reading): one entry for each listed word.

    A spelling or a reading is shared by many entries — ペン is a pen and the
    P.E.N. club, かばん a bag and "going off duty" — and the list means one of
    them. Its English says which; then the commoner entry, then the one whose
    main form it is."""
    by_form = {}
    for w in words:
        for k in dict.fromkeys(k["text"] for k in w["kanji"] + w["kana"]):
            by_form.setdefault(k, []).append(w)

    def score(w, spelling, reading, meaning):
        kanji = [k["text"] for k in w["kanji"]]
        kana = [k["text"] for k in w["kana"]]
        common = any(k.get("common") and k["text"] in (spelling, reading)
                     for k in w["kanji"] + w["kana"])
        uk = not kanji or any("uk" in s.get("misc", []) for s in w["sense"])
        # How much of the meaning it shares, its first senses counting more.
        # Part by part, the first counting most: コート is "coat, tennis court".
        parts = [_words(p) for p in re.split(r"[,;]", meaning) if p.strip()]
        alike = 0
        for n, s in enumerate(w["sense"]):
            for m, g in enumerate(s["gloss"]):
                got = _words(g["text"])
                for at, wanted in enumerate(parts):
                    both = len(wanted & got)
                    if both:
                        close = 2 * both / (len(wanted) + len(got))
                        alike = max(alike, close / (1 + 0.15 * n + 0.05 * m
                                                    + 0.15 * at))
        pos = w["sense"][0]["partOfSpeech"] if w["sense"] else []
        affix = any(p in ("suf", "pref", "ctr") for p in pos)
        main = spelling == (kanji or kana)[0] or (uk and spelling in kana)
        return (alike + (0.5 if common else 0) + (0.2 if main else 0)
                + (0.1 if kana[0] == reading else 0) - (0.3 if affix else 0))

    levels = {}
    for level, spellings, readings, meaning in rows:
        # 運転 is listed as うんてんする; the entry is the noun.
        if not any(x in by_form for x in readings or spellings):
            readings = [x.removesuffix("する") for x in readings]
            spellings = [x.removesuffix("する") for x in spellings]
        best = None
        for spelling in spellings:
            for w in by_form.get(spelling, []):
                kana = [k["text"] for k in w["kana"]]
                reading = next((r for r in readings or spellings if r in kana),
                               None)
                if reading is None:
                    continue
                found = (score(w, spelling, reading, meaning), -int(w["id"]))
                if best is None or found > best[0]:
                    best = (found, w["id"], spelling, reading)
        if best is not None:
            levels.setdefault(best[1], (level, best[2], best[3]))
    return levels


def levels_by_form():
    """(expression, reading) → easiest level, as 'N5'..'N1', for every entry
    written that way. Only for ordering search results, which were tuned with
    it; what level a word *is* comes from assign_levels."""
    levels = {}
    for level in (1, 2, 3, 4, 5):  # harder first, so easier levels win
        data = fetch(VOCAB_URL.format(level=level), f"vocab-n{level}.csv").decode()
        for r in csv.DictReader(io.StringIO(data)):
            reading = r["reading"].strip()
            for expr in r["expression"].replace("；", ";").split(";"):
                expr = expr.replace("～", "").replace("〜", "").replace("~", "").strip()
                if expr:
                    levels[(expr, reading)] = f"N{level}"
                    levels.setdefault((expr, ""), f"N{level}")
    return levels


def main():
    log("loading sources")
    jm, tag = load_jmdict()
    levels = assign_levels(jm["words"], load_jlpt())
    by_form = levels_by_form()
    log(f"  jmdict {tag}: {len(jm['words'])} entries")

    os.makedirs(OUT_DIR, exist_ok=True)
    tmp = OUT + ".tmp"
    if os.path.exists(tmp):
        os.remove(tmp)
    db = sqlite3.connect(tmp)
    db.executescript("""
        CREATE TABLE entry (id INTEGER PRIMARY KEY, data TEXT NOT NULL);
        -- WITHOUT ROWID: the table *is* its index on text, rather than a
        -- table plus a copy of it as an index — about half the size.
        CREATE TABLE form (text TEXT NOT NULL, entry INTEGER NOT NULL,
                           rank INTEGER NOT NULL,
                           PRIMARY KEY (text, entry)) WITHOUT ROWID;
        CREATE TABLE pos (code TEXT PRIMARY KEY, text TEXT NOT NULL);
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    """)

    # Spoken frequency (tool/count_frequency.dart): counts of words as
    # written — by spelling when it has kanji or katakana, by kana when
    # written in hiragana (which homophone it was is decided below).
    # Optional: without it, entries rank as before.
    by_spelling = {}
    by_kana = {}
    freq_path = os.path.join(HERE, "data", "spoken_frequency.tsv")
    if os.path.exists(freq_path):
        with open(freq_path) as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                word, reading, count = line.rstrip("\n").split("\t")
                # A lone kana is a particle (ordered on its own) or a
                # fragment of a word the segmenter split: no evidence.
                if word == reading and len(word) == 1:
                    continue
                bucket = by_kana if word == reading else by_spelling
                bucket[word] = bucket.get(word, 0) + int(count)
        log(f"  spoken frequency: {len(by_spelling) + len(by_kana)} words")
    kana_owners = {}
    owners_path = os.path.join(HERE, "data", "kana_owners.tsv")
    if os.path.exists(owners_path):
        with open(owners_path) as f:
            for line in f:
                if line.startswith("#") or not line.strip():
                    continue
                kana_form, spelling = line.rstrip("\n").split("\t")
                kana_owners[kana_form] = spelling

    # Each count goes to one entry. A spelling to the likeliest entry
    # written that way — common first, then the easier JLPT level (人 is
    # ひと before the suffix じん). A kana form to the word named in
    # kana_owners.tsv, else the likeliest entry usually written in kana.
    best_for_spelling = {}
    best_for_kana = {}
    spoken = {}
    if by_spelling or by_kana:
        for w in jm["words"]:
            kanji = [k["text"] for k in w["kanji"]]
            kana = [k["text"] for k in w["kana"]]
            common = any(k.get("common") for k in w["kanji"] + w["kana"])
            uk = not kanji or any("uk" in s.get("misc", []) for s in w["sense"])
            near = [by_form.get((e, r)) for e in kanji + kana for r in kana]
            near.append(by_form.get(((kanji or kana)[0], "")))
            easiest = max((int(l[1]) for l in near if l), default=0)
            # A suffix, prefix or counter (人 as じん, "-person") loses a tie
            # to the word itself (人, ひと).
            first_pos = w["sense"][0]["partOfSpeech"] if w["sense"] else []
            affix = any(p in ("suf", "pref", "ctr") for p in first_pos)
            prio = (0 if common else 1, 1 if affix else 0, -easiest)
            for k in dict.fromkeys(kanji + kana):
                if k in by_spelling and (k not in best_for_spelling
                                         or prio < best_for_spelling[k][0]):
                    best_for_spelling[k] = (prio, w["id"])
            for r in kana:
                if r not in by_kana:
                    continue
                named = kana_owners.get(r)
                if named is not None:
                    kprio = (0 if named in kanji else 1,) + prio
                else:
                    kprio = (0 if uk else 1,) + prio
                if r not in best_for_kana or kprio < best_for_kana[r][0]:
                    best_for_kana[r] = (kprio, w["id"])
        totals = {}
        for k, (_, eid) in best_for_spelling.items():
            totals[eid] = totals.get(eid, 0) + by_spelling[k]
        for r, (_, eid) in best_for_kana.items():
            totals[eid] = totals.get(eid, 0) + by_kana[r]
        for i, eid in enumerate(sorted(totals, key=lambda e: -totals[e])):
            spoken[eid] = i + 1
    with_freq = 0

    used_pos = set()
    entries = forms = with_level = 0
    for w in jm["words"]:
        kanji = [k["text"] for k in w["kanji"]]
        kana = [k["text"] for k in w["kana"]]
        common = any(k.get("common") for k in w["kanji"] + w["kana"])

        senses = []
        for s in w["sense"]:
            glosses = [g["text"] for g in s["gloss"] if g.get("lang", "eng") == "eng"]
            if not glosses:
                continue
            used_pos.update(s["partOfSpeech"])
            senses.append({"g": glosses, "p": s["partOfSpeech"]})
        if not senses:
            continue

        level, listed, listed_reading = levels.get(w["id"], (None, None, None))
        with_level += level is not None

        data = {"k": kanji, "r": kana, "s": senses}
        if common:
            data["c"] = 1
        # "Usually written in kana" (JMdict's uk) on any sense: ここ, ある,
        # いっぱい ("lots", though 一杯 "one cup" isn't). Shown in kana when
        # met in kana, not as 此処 / 有る / 一杯.
        if any("uk" in s.get("misc", []) for s in w["sense"]):
            data["u"] = 1
        if level:
            data["j"] = level
            # How the list writes it, which is how a pack shows it.
            data["l"] = [listed, listed_reading]
        # Its spoken rank, 1 the most said.
        if w["id"] in spoken:
            data["f"] = spoken[w["id"]]
            with_freq += 1
        eid = int(w["id"])
        db.execute("INSERT INTO entry VALUES (?, ?)",
                   (eid, json.dumps(data, ensure_ascii=False, separators=(",", ":"))))
        entries += 1

        main_form = (kanji or kana)[0]
        listed_form = (main_form, "") in by_form or any(
            (e, r) in by_form for e in kanji + kana for r in kana)
        # Rank: by how often it's said, when that's known — what a reader
        # most likely meant when one spelling has several entries — and
        # after those, common words, then JLPT words, then the rest.
        if "f" in data:
            rank = data["f"]
        else:
            rank = 1_000_000 + (0 if common else 200_000) + (0 if listed_form else 100_000)
        # A kana spelling of a word normally written in kanji ranks behind
        # words actually written that way: は is the particle before it is
        # 羽 (a feather, read は), に before 荷. Words usually written in
        # kana (ここ, ある) keep their place.
        kanji_word = bool(kanji) and "u" not in data
        # Particles go first for their own kana: a small, closed set that
        # JMdict doesn't always flag common (で, の), and the reader colours
        # them by what comes back first.
        particle = any("prt" in sn["p"] for sn in senses[:1])
        for f in dict.fromkeys(kanji + kana):
            form_rank = rank
            # Softly: a very common verb met in kana (かえる → 帰る) still
            # beats a rare word that's usually written that way (蛙).
            if kanji_word and f in kana:
                form_rank = rank * 4
            if particle and f in kana:
                form_rank = -1
            db.execute("INSERT OR IGNORE INTO form VALUES (?, ?, ?)",
                       (f, eid, form_rank))
            forms += 1

    tags = jm.get("tags", {})
    for code in sorted(used_pos):
        db.execute("INSERT INTO pos VALUES (?, ?)", (code, tags.get(code, code)))

    # The app re-copies the database when this changes, so the spoken
    # frequency it was built with is part of it.
    version = f"{tag}-spoken{len(spoken)}b" if spoken else f"{tag}"
    version += "-jlpt2"  # one entry per listed word (tk-03b0)
    for k, v in {
        "jmdict": tag,
        "entries": str(entries),
        "forms": str(forms),
        "with_jlpt": str(with_level),
        "with_spoken_frequency": str(with_freq),
        "version": version,
    }.items():
        db.execute("INSERT INTO meta VALUES (?, ?)", (k, v))
    db.commit()
    db.execute("VACUUM")
    db.close()
    os.replace(tmp, OUT)
    with open(VERSION_FILE, "w") as f:
        f.write(version + "\n")

    size = os.path.getsize(OUT) / 1e6
    log(f"wrote {OUT}: {entries} entries, {forms} forms, "
        f"{with_level} with a JLPT level, {size:.1f} MB")


if __name__ == "__main__":
    sys.exit(main())
