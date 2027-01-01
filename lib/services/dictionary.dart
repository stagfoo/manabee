/// The dictionary: JMdict, offline, with jisho.org only for searching by
/// English meaning.
///
/// Everything the reader asks — "is this exact text a word?", for every
/// prefix of a tapped stretch and every deinflected guess — goes to a
/// SQLite index shipped in the app (assets/dict/jmdict.db, built by
/// tool/build_dictionary.py). That's tens of questions per tap, answered
/// in well under a millisecond each, offline.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../core/kana.dart';
import '../core/scan.dart';
import '../models.dart';
import 'jisho.dart';

abstract class Dictionary {
  Future<List<Entry>> lookup(String query);

  /// Every word tagged with JLPT [level] ("N5"…"N1"), common words first.
  /// Empty where there's no offline dictionary to list them from.
  Future<List<Entry>> jlptWords(String level);
}

/// One JMdict row as an [Entry], shaped by what was looked up: a query
/// that is one of the kanji spellings shows that spelling, and a kana
/// query shows that reading. Pure, so it tests without a database.
Entry entryFromRow(String data, String query, Map<String, String> pos) {
  final j = jsonDecode(data) as Map<String, dynamic>;
  final kanji = [for (final k in j['k'] as List) k as String];
  final kana = [for (final k in j['r'] as List) k as String];
  // A word usually written in kana, met in kana, stays in kana: ここ, not
  // the dictionary's 此処.
  final usuallyKana = j['u'] == 1 && kana.contains(query);
  final word = kanji.contains(query) || usuallyKana
      ? query
      : (kanji.isNotEmpty ? kanji.first : kana.first);
  final hira = katakanaToHiragana(query);
  final reading = kana.contains(query)
      ? query
      : kana.firstWhere(
          (r) => katakanaToHiragana(r) == hira,
          orElse: () => kana.first,
        );
  return Entry(
    word: word,
    reading: reading,
    common: j['c'] == 1,
    jlpt: j['j'] as String?,
    spoken: (j['f'] as num?)?.toInt(),
    senses: [
      for (final s in j['s'] as List)
        Sense(
          glosses: [for (final g in s['g'] as List) g as String],
          partsOfSpeech: [
            for (final p in s['p'] as List) pos[p as String] ?? p,
          ],
        ),
    ],
  );
}

class LocalDictionary implements Dictionary {
  LocalDictionary._(this._db, this._pos, this.meta);

  final Database _db;
  final Map<String, String> _pos;

  /// What the build recorded: JMdict version, entry count. For Settings.
  final Map<String, String> meta;

  static Future<LocalDictionary>? _opening;

  /// Shared: called at launch (main.dart) and by the first lookup, it
  /// unpacks once. A failure isn't kept — the next lookup tries again.
  static Future<LocalDictionary> open() =>
      _opening ??= _open().catchError((Object e) {
        _opening = null;
        throw e;
      });

  static Future<LocalDictionary> _open() async {
    final dir = await getApplicationSupportDirectory();
    final path = '${dir.path}/jmdict.db';
    final versionFile = File('${dir.path}/jmdict.version');
    final bundled = (await rootBundle.loadString('assets/dict/version.txt'))
        .trim();
    // Copied out of the APK on first run and whenever a new build ships a
    // new dictionary. The version file is checked, not the database: the
    // database is 44 MB, and loading it to compare would cost every launch
    // what the copy costs once.
    final current = await versionFile.exists()
        ? (await versionFile.readAsString()).trim()
        : '';
    if (current != bundled || !await File(path).exists()) {
      final data = await rootBundle.load('assets/dict/jmdict.db');
      await File(path).writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await versionFile.writeAsString(bundled);
    }
    return fromDatabase(await openDatabase(path, readOnly: true));
  }

  /// A dictionary over an already-open database — the app's copy, or the
  /// build output itself in tests.
  static Future<LocalDictionary> fromDatabase(Database db) async {
    final pos = {
      for (final r in await db.query('pos'))
        r['code']! as String: r['text']! as String,
    };
    final meta = {
      for (final r in await db.query('meta'))
        r['key']! as String: r['value']! as String,
    };
    return LocalDictionary._(db, pos, meta);
  }

  @override
  Future<List<Entry>> lookup(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    for (final form in [q, ...spellingVariants(q)]) {
      final rows = await _db.rawQuery(
        'SELECT e.data FROM form f JOIN entry e ON e.id = f.entry '
        'WHERE f.text = ? ORDER BY f.rank, f.entry LIMIT 12',
        [form],
      );
      if (rows.isNotEmpty) {
        return [
          for (final r in rows) entryFromRow(r['data']! as String, form, _pos),
        ];
      }
    }
    return const [];
  }

  @override
  Future<List<Entry>> jlptWords(String level) async {
    // The level lives inside each entry's JSON — a scan of the table, but
    // one that runs once per pack imported, not per lookup.
    final rows = await _db.rawQuery(
      'SELECT data FROM entry WHERE data LIKE ? ORDER BY id',
      ['%"j":"$level"%'],
    );
    final common = <Entry>[];
    final rest = <Entry>[];
    for (final r in rows) {
      final data = r['data']! as String;
      final j = jsonDecode(data) as Map<String, dynamic>;
      if (j['j'] != level) continue;
      // Shown the way the JLPT list writes it: 父 as ちち, かばん in kana.
      final [listed as String, reading as String] = j['l'] as List;
      final found = entryFromRow(data, listed, _pos);
      final e = Entry(
        word: listed,
        reading: reading,
        senses: found.senses,
        common: found.common,
        jlpt: found.jlpt,
        spoken: found.spoken,
      );
      (e.common ? common : rest).add(e);
    }
    return [...common, ...rest];
  }
}

/// What the app uses: Japanese to the offline dictionary, English to
/// jisho.org (the offline index has no English search), and only while
/// [online] says English search is switched on.
class AppDictionary implements Dictionary {
  AppDictionary({
    Jisho? jisho,
    Future<Dictionary> Function()? local,
    bool Function()? online,
  }) : _jisho = jisho ?? Jisho(),
       _local = local ?? LocalDictionary.open,
       _online = online ?? (() => true);

  final Jisho _jisho;
  final Future<Dictionary> Function() _local;
  final bool Function() _online;

  @override
  Future<List<Entry>> lookup(String query) async {
    if (!containsJapanese(query)) {
      if (!_online()) throw LookupException(englishSearchOff);
      final found = await _jisho.lookup(query);
      try {
        return await bySpoken(found, await _local());
      } on Object catch (_) {
        return found; // no offline dictionary to rank by: jisho's order
      }
    }
    return (await _local()).lookup(query);
  }

  @override
  Future<List<Entry>> jlptWords(String level) async =>
      (await _local()).jlptWords(level);
}

/// Shown when an English search is made with online search switched off.
const englishSearchOff =
    'English search is off: it asks jisho.org online. Turn on Search in '
    'English online in Settings. Japanese works offline.';

/// [results] — jisho.org's, for an English search — given their spoken
/// rank from [local] and put most-said first. jisho orders by its own
/// idea of relevance, which can put a literary word above the one people
/// say; words it can't rank keep jisho's order, after the ranked ones.
Future<List<Entry>> bySpoken(List<Entry> results, Dictionary local) async {
  final ranked = <(Entry, int?)>[];
  for (final e in results) {
    int? spoken;
    try {
      final here = await local.lookup(e.word);
      spoken = here
          .where((x) => x.reading == e.reading || x.word == e.word)
          .map((x) => x.spoken)
          .whereType<int>()
          .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    } on Exception catch (_) {
      // No local dictionary to ask: jisho's order stands.
    }
    ranked.add((
      Entry(
        word: e.word,
        reading: e.reading,
        senses: e.senses,
        common: e.common,
        jlpt: e.jlpt,
        wanikani: e.wanikani,
        spoken: spoken ?? e.spoken,
      ),
      spoken ?? e.spoken,
    ));
  }
  final indexed = [for (final (i, r) in ranked.indexed) (i, r.$1, r.$2)];
  indexed.sort((a, b) {
    final fa = a.$3;
    final fb = b.$3;
    if (fa != null && fb != null && fa != fb) return fa.compareTo(fb);
    if (fa != null && fb == null) return -1;
    if (fa == null && fb != null) return 1;
    return a.$1.compareTo(b.$1);
  });
  return [for (final r in indexed) r.$2];
}
