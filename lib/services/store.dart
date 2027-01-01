/// The library, held in memory and written to one JSON file.
///
/// One file rather than a database: a personal library is a few dozen
/// manga and a few thousand words, which is well under a megabyte of JSON,
/// and a file you can open and read is worth more than query speed nobody
/// needs. Writes go to a temp file and are renamed over the original, so a
/// crash mid-write leaves the previous library rather than half of one.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/focus.dart';
import '../core/srs.dart';
import '../models.dart';

/// Where the library lives. Abstract so widget tests run on memory.
abstract class LibraryStorage {
  /// The directory relative page and cover paths resolve against.
  String get root;
  Future<String?> read();
  Future<void> write(String json);
}

class FileStorage implements LibraryStorage {
  FileStorage(this.root);

  @override
  final String root;

  File get _file => File('$root/library.json');

  @override
  Future<String?> read() async =>
      await _file.exists() ? await _file.readAsString() : null;

  @override
  Future<void> write(String json) async {
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(_file.path);
  }
}

class MemoryStorage implements LibraryStorage {
  MemoryStorage([this.content]);

  String? content;

  @override
  String get root => '/memory';

  @override
  Future<String?> read() async => content;

  @override
  Future<void> write(String json) async => content = json;
}

/// The deck id meaning "the focus set" wherever a book id is taken.
const String kFocusDeck = '__focus__';

/// The id of the commonplace book verb forms added from a verb map go
/// into.
const String kVerbFormBookId = 'verb-forms';

/// The id of the commonplace book diary words go into.
const String kDiaryBookId = 'diary-words';

class Library extends ChangeNotifier {
  Library(this.storage);

  final LibraryStorage storage;
  List<Manga> mangas = [];
  List<Word> words = [];

  /// Diary entries, newest last.
  List<DiaryEntry> diary = [];

  /// Grammar practice, scheduled per rule (a particle's job, a joiner),
  /// not per question: what's learned is the rule.
  Map<String, ReviewState> grammar = {};

  /// Sentence shadowing's schedule, by sentence key ('tatoeba:1234').
  Map<String, ReviewState> sentenceSpeaking = {};

  /// Every mock JLPT test taken, oldest first.
  List<MockResult> mockResults = [];
  Settings settings = Settings();
  Timer? _saveTimer;

  String resolve(String relative) => '${storage.root}/$relative';

  Future<void> load() async {
    final raw = await storage.read();
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        mangas = [
          for (final m in j['mangas'] as List? ?? const [])
            Manga.fromJson(m as Map<String, dynamic>),
        ];
        words = [
          for (final w in j['words'] as List? ?? const [])
            Word.fromJson(w as Map<String, dynamic>),
        ];
        settings = Settings.fromJson(j['settings'] as Map<String, dynamic>?);
        diary = [
          for (final d in j['diary'] as List? ?? const [])
            DiaryEntry.fromJson(d as Map<String, dynamic>),
        ];
        grammar = {
          for (final MapEntry(:key, :value)
              in (j['grammar'] as Map<String, dynamic>? ?? const {}).entries)
            key: ReviewState.fromJson(value as Map<String, dynamic>?),
        };
        sentenceSpeaking = {
          for (final MapEntry(:key, :value)
              in (j['sentenceSpeaking'] as Map<String, dynamic>? ?? const {})
                  .entries)
            key: ReviewState.fromJson(value as Map<String, dynamic>?),
        };
        mockResults = [
          for (final m in j['mockTests'] as List? ?? const [])
            MockResult.fromJson(m as Map<String, dynamic>),
        ];
      } catch (e) {
        // A corrupt library must not brick the app. Keep the bad file
        // aside rather than overwriting the only copy of someone's work.
        debugPrint('library.json unreadable: $e');
        if (storage is FileStorage) {
          final f = File('${storage.root}/library.json');
          await f.copy('${storage.root}/library.corrupt.json');
        }
      }
    }
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'mangas': [for (final m in mangas) m.toJson()],
    'words': [for (final w in words) w.toJson()],
    'settings': settings.toJson(),
    'diary': [for (final d in diary) d.toJson()],
    if (mockResults.isNotEmpty)
      'mockTests': [for (final m in mockResults) m.toJson()],
    if (grammar.isNotEmpty)
      'grammar': {
        for (final MapEntry(:key, :value) in grammar.entries)
          key: value.toJson(),
      },
    if (sentenceSpeaking.isNotEmpty)
      'sentenceSpeaking': {
        for (final MapEntry(:key, :value) in sentenceSpeaking.entries)
          key: value.toJson(),
      },
  };

  void setSentenceSpeaking(String key, ReviewState state) {
    sentenceSpeaking[key] = state;
    changed();
  }

  /// New sentences still allowed into sentence shadowing today: the daily
  /// new-card limit, counted on its own.
  int newSentenceAllowanceToday([DateTime? now]) {
    final introduced = introducedToday(
      sentenceSpeaking.values,
      now ?? DateTime.now(),
    );
    return (settings.newPerDay - introduced).clamp(0, settings.newPerDay);
  }

  ReviewState grammarState(String ruleId) =>
      grammar[ruleId] ?? const ReviewState();

  void gradeGrammar(String ruleId, Grade grade) {
    grammar[ruleId] = grammarState(ruleId).answer(grade, DateTime.now());
    changed();
  }

  /// The commonplace book that verb forms are added to, made the first
  /// time one is.
  Manga verbFormBook() {
    final existing = mangas.where((m) => m.id == kVerbFormBookId);
    if (existing.isNotEmpty) return existing.first;
    final m = Manga(
      id: kVerbFormBookId,
      title: 'Verb forms',
      commonplace: true,
    );
    upsertManga(m);
    return m;
  }

  /// Notifies now and saves shortly after. Dragging a bubble or paging
  /// through a chapter changes state many times a second; one write after
  /// it settles is enough.
  void changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), save);
  }

  Future<void> save() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await storage.write(jsonEncode(toJson()));
  }

  Manga? mangaById(String id) => mangas.where((m) => m.id == id).firstOrNull;

  /// Most recently opened first, then most recently added.
  List<Manga> get recent => [...mangas]
    ..sort((a, b) {
      final ao = a.lastOpened ?? a.added;
      final bo = b.lastOpened ?? b.added;
      return bo.compareTo(ao);
    });

  DiaryEntry newDiaryEntry() {
    final e = DiaryEntry(id: newId(), written: DateTime.now());
    diary.add(e);
    changed();
    return e;
  }

  void deleteDiaryEntry(DiaryEntry e) {
    diary.removeWhere((d) => d.id == e.id);
    changed();
  }

  /// The commonplace book that words looked up in the diary are saved to,
  /// made the first time one is.
  Manga diaryWordBook() {
    final existing = mangas.where((m) => m.commonplace && m.id == kDiaryBookId);
    if (existing.isNotEmpty) return existing.first;
    final m = Manga(id: kDiaryBookId, title: 'Diary words', commonplace: true);
    upsertManga(m);
    return m;
  }

  /// What can be read: everything but commonplace books, most recent
  /// first.
  List<Manga> get shelf => recent.where((m) => !m.commonplace).toList();

  /// Makes an empty commonplace book called [title].
  Manga addCommonplaceBook(String title) {
    final m = Manga(id: newId(), title: title, commonplace: true);
    upsertManga(m);
    return m;
  }

  /// The commonplace book for JLPT [level], filled with [entries]. Made
  /// the first time; importing again adds what's missing, so nothing already
  /// studied is reset.
  ///
  /// It also drops what was never on the list: until 1.0.44 a pack held every
  /// word spelled like a listed one (ペン as the P.E.N. club, tk-03b0). Only
  /// words of this level that were never studied, focused or met on a page go.
  Manga addJlptPack(String level, List<Entry> entries) {
    final id = 'jlpt-$level';
    final existing = mangas.where((m) => m.id == id);
    final book = existing.isNotEmpty
        ? existing.first
        : Manga(id: id, title: 'JLPT $level', commonplace: true);
    if (existing.isEmpty) mangas.add(book);
    final listed = {for (final e in entries) Word.idFor(id, e): e};
    words.removeWhere(
      (w) =>
          w.mangaId == id &&
          w.entry.jlpt == level &&
          !listed.containsKey(w.id) &&
          !w.focus &&
          w.context.isEmpty &&
          w.review.isNew &&
          w.kanjiReview.isNew &&
          w.speaking.isNew,
    );
    // The same spelling can hold another word's meaning: put it right, and
    // keep how far it's been learned.
    for (final (i, w) in words.indexed) {
      final e = listed[w.id];
      if (e != null && w.mangaId == id) words[i] = w.withEntry(e);
    }
    final have = {for (final w in words) w.id};
    final start = DateTime.now();
    for (final (i, e) in entries.indexed) {
      final wid = Word.idFor(id, e);
      if (!have.add(wid)) continue;
      // A microsecond apart, so "the order they were saved" — which the
      // focus set moves through — is the pack's order.
      words.add(
        Word(
          id: wid,
          mangaId: id,
          entry: e,
          added: start.add(Duration(microseconds: i)),
        ),
      );
    }
    changed();
    return book;
  }

  void upsertManga(Manga m) {
    final i = mangas.indexWhere((x) => x.id == m.id);
    if (i < 0) {
      mangas.add(m);
    } else {
      mangas[i] = m;
    }
    changed();
  }

  Future<void> deleteManga(Manga m) async {
    mangas.removeWhere((x) => x.id == m.id);
    words.removeWhere((w) => w.mangaId == m.id);
    changed();
    final dir = Directory(resolve('manga/${m.id}'));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  void markRead(Manga m, int chapterIndex, int page) {
    m.lastChapter = chapterIndex;
    m.lastPage = page;
    m.lastOpened = DateTime.now();
    final c = m.chapters[chapterIndex];
    if (page > c.readUpTo) c.readUpTo = page;
    changed();
  }

  List<Bubble> bubblesOn(Manga m, String chapterId, int page) => m.bubbles
      .where((b) => b.chapterId == chapterId && b.page == page)
      .toList();

  int bubbleCount(Manga m, String chapterId) =>
      m.bubbles.where((b) => b.chapterId == chapterId).length;

  /// Reading-order number of [b] on its page, 1-based, for "Bubble #03".
  int bubbleNumber(Manga m, Bubble b) =>
      bubblesOn(m, b.chapterId, b.page).indexWhere((x) => x.id == b.id) + 1;

  void addBubble(Manga m, Bubble b) {
    m.bubbles.add(b);
    changed();
  }

  void removeBubble(Manga m, Bubble b) {
    m.bubbles.removeWhere((x) => x.id == b.id);
    changed();
  }

  /// A deck's words: one book's, every word (null), or the focus set
  /// ([kFocusDeck]).
  List<Word> wordsFor(String? mangaId) => switch (mangaId) {
    null => words,
    kFocusDeck => words.where((w) => w.focus).toList(),
    _ => words.where((w) => w.mangaId == mangaId).toList(),
  };

  int get focusCount => words.where((w) => w.focus).length;

  /// Puts exactly [ids] in the focus set.
  void setFocus(Set<String> ids) {
    for (final w in words) {
      w.focus = ids.contains(w.id);
    }
    changed();
  }

  /// Sets [w] to [status] by hand — "I know this one already". Both flash
  /// cards follow; speaking keeps its own record. A known word leaves the
  /// focus set: there's nothing to drill.
  void setStatus(Word w, WordStatus status, [DateTime? now]) {
    final state = stateFor(status, now ?? DateTime.now());
    w.review = state;
    if (w.entry.hasKanji) w.kanjiReview = state;
    if (status == WordStatus.known) w.focus = false;
    changed();
  }

  /// [e] as already saved, from any book — the same dictionary word
  /// (spelling and reading) — or null.
  Word? savedWord(Entry e) => words
      .where((w) => w.entry.word == e.word && w.entry.reading == e.reading)
      .firstOrNull;

  /// Adds [ids] to the focus set, keeping what's in it.
  void addFocus(Iterable<String> ids) {
    final add = ids.toSet();
    for (final w in words) {
      if (add.contains(w.id)) w.focus = true;
    }
    changed();
  }

  void toggleFocus(Word w) {
    w.focus = !w.focus;
    changed();
  }

  /// Moves the focus set on to the next [count] unlearned words — from
  /// [mangaId]'s words, or every book's — in the order they were saved
  /// (core/focus.dart).
  void focusNext({String? mangaId, int count = 20}) {
    final candidates = [
      for (final w in wordsFor(mangaId))
        if (!w.review.learned) w.id,
    ];
    final current = {
      for (final w in words)
        if (w.focus) w.id,
    };
    setFocus(nextBatch(candidates, current, count).toSet());
  }

  bool isSaved(String mangaId, Entry e) =>
      words.any((w) => w.id == Word.idFor(mangaId, e));

  /// Saves [e] as a word from [mangaId]. Returns false if it was already
  /// saved (and leaves the existing card's progress alone).
  bool saveWord(
    String mangaId,
    Entry e, {
    String context = '',
    String? bubbleId,
    String surface = '',
    String form = '',
  }) {
    final id = Word.idFor(mangaId, e);
    if (words.any((w) => w.id == id)) return false;
    // Only a sentence the word is actually in. Looking a word up while a
    // different bubble is selected would otherwise file that bubble as the
    // word's example.
    final inSentence = findInSentence(e, context, surface: surface) != null;
    words.add(
      Word(
        id: id,
        mangaId: mangaId,
        entry: e,
        context: inSentence ? context : '',
        bubbleId: inSentence ? bubbleId : null,
        surface: surface == e.word ? '' : surface,
        form: surface == e.word ? '' : form,
      ),
    );
    changed();
    return true;
  }

  /// Moves the words [ids] into book [mangaId], keeping their progress:
  /// all three schedules, focus, the sentence they were found in. A word
  /// the book already has is merged into it, keeping the further-along
  /// schedule of each kind. Returns how many moved and how many merged.
  (int, int) moveWords(Iterable<String> ids, String mangaId) {
    var moved = 0;
    var merged = 0;
    for (final id in ids.toList()) {
      final i = words.indexWhere((w) => w.id == id);
      if (i < 0 || words[i].mangaId == mangaId) continue;
      final w = words[i];
      final newId = Word.idFor(mangaId, w.entry);
      final there = words.indexWhere((x) => x.id == newId);
      if (there >= 0) {
        final t = words[there];
        words[there] = Word(
          id: t.id,
          mangaId: mangaId,
          entry: t.entry,
          context: t.context.isNotEmpty ? t.context : w.context,
          bubbleId: t.bubbleId,
          surface: t.surface.isNotEmpty ? t.surface : w.surface,
          form: t.form.isNotEmpty ? t.form : w.form,
          focus: t.focus || w.focus,
          review: _further(t.review, w.review),
          kanjiReview: _further(t.kanjiReview, w.kanjiReview),
          speaking: _further(t.speaking, w.speaking),
          added: t.added.isBefore(w.added) ? t.added : w.added,
        );
        words.removeAt(i);
        merged++;
      } else {
        words[i] = Word(
          id: newId,
          mangaId: mangaId,
          entry: w.entry,
          context: w.context,
          // A bubble belongs to its manga; the sentence goes along, the
          // link to the page doesn't.
          bubbleId: null,
          surface: w.surface,
          form: w.form,
          focus: w.focus,
          review: w.review,
          kanjiReview: w.kanjiReview,
          speaking: w.speaking,
          added: w.added,
        );
        moved++;
      }
    }
    changed();
    return (moved, merged);
  }

  /// Of two schedules for the same word, the one further along.
  static ReviewState _further(ReviewState a, ReviewState b) {
    if (a.isNew) return b;
    if (b.isNew) return a;
    if (a.intervalDays != b.intervalDays) {
      return a.intervalDays > b.intervalDays ? a : b;
    }
    return a.reps >= b.reps ? a : b;
  }

  void removeWord(String id) {
    words.removeWhere((w) => w.id == id);
    changed();
  }

  /// Writes a card's new schedule (an answer, or an undo).
  void setReview(String wordId, ReviewState state) {
    final w = words.where((w) => w.id == wordId).firstOrNull;
    if (w == null) return;
    w.review = state;
    changed();
  }

  /// Writes a card's new schedule for [skill].
  void setCard(CardSkill skill, String wordId, ReviewState state) {
    if (skill == CardSkill.listening) return setReview(wordId, state);
    final w = words.where((w) => w.id == wordId).firstOrNull;
    if (w == null) return;
    w.kanjiReview = state;
    changed();
  }

  /// The words in [mangaId]'s deck that have a [skill] card.
  List<Word> cardsFor(String? mangaId, CardSkill skill) => [
    for (final w in wordsFor(mangaId))
      if (w.hasCard(skill)) w,
  ];

  /// New [skill] cards still allowed today. Each skill gets the full
  /// daily limit: they're separate decks, and halving the limit would
  /// make the split a slowdown.
  int newCardAllowanceToday(CardSkill skill, [DateTime? now]) {
    if (skill == CardSkill.listening) return newAllowanceToday(now);
    final introduced = introducedToday(
      words.map((w) => w.kanjiReview),
      now ?? DateTime.now(),
    );
    return (settings.newPerDay - introduced).clamp(0, settings.newPerDay);
  }

  DueCounts cardsDueToday(String? mangaId, CardSkill skill, [DateTime? now]) =>
      countDue(
        cardsFor(mangaId, skill).map((w) => w.card(skill)),
        now ?? DateTime.now(),
        newPerDay: newCardAllowanceToday(skill, now),
      );

  int cardsLearned(String? mangaId, CardSkill skill) =>
      cardsFor(mangaId, skill).where((w) => w.card(skill).learned).length;

  void addMockResult(MockResult r) {
    mockResults.add(r);
    changed();
  }

  /// The commonplace book the words missed on mock tests go into, so they
  /// come up as reading cards.
  Manga mockMissesBook() {
    const id = 'mock-misses';
    final existing = mangaById(id);
    if (existing != null) return existing;
    final m = Manga(id: id, title: 'Mock test misses', commonplace: true);
    mangas.add(m);
    changed();
    return m;
  }

  /// Adds [entries] to [book], skipping any already in it. Returns how
  /// many were new.
  int addEntriesTo(Manga book, Iterable<Entry> entries) {
    final have = {for (final w in words) w.id};
    var added = 0;
    for (final e in entries) {
      final wid = Word.idFor(book.id, e);
      if (!have.add(wid)) continue;
      words.add(Word(id: wid, mangaId: book.id, entry: e));
      added++;
    }
    if (added > 0) changed();
    return added;
  }

  /// Writes a word's shadowing schedule (an answer, or an undo).
  void setSpeaking(String wordId, ReviewState state) {
    final w = words.where((w) => w.id == wordId).firstOrNull;
    if (w == null) return;
    w.speaking = state;
    changed();
  }

  /// New words still allowed into shadowing today — the same daily limit
  /// as flash cards, counted separately.
  int newSpeakingAllowanceToday([DateTime? now]) {
    final introduced = introducedToday(
      words.map((w) => w.speaking),
      now ?? DateTime.now(),
    );
    return (settings.newPerDay - introduced).clamp(0, settings.newPerDay);
  }

  DueCounts speakingDueToday(String? mangaId, [DateTime? now]) => countDue(
    wordsFor(mangaId).map((w) => w.speaking),
    now ?? DateTime.now(),
    newPerDay: newSpeakingAllowanceToday(now),
  );

  int learnedCount(String? mangaId) =>
      wordsFor(mangaId).where((w) => w.review.learned).length;

  /// New cards still allowed today. The daily limit is across every deck,
  /// as it's one person's daily effort, not one book's.
  int newAllowanceToday([DateTime? now]) {
    final introduced = introducedToday(
      words.map((w) => w.review),
      now ?? DateTime.now(),
    );
    return (settings.newPerDay - introduced).clamp(0, settings.newPerDay);
  }

  DueCounts dueToday(String? mangaId, [DateTime? now]) => countDue(
    wordsFor(mangaId).map((w) => w.review),
    now ?? DateTime.now(),
    newPerDay: newAllowanceToday(now),
  );

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
