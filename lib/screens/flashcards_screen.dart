/// Flash cards, laid out like jlptbenkyo's review screen and run like
/// Anki.
///
/// Two decks of them, one per skill, each with its own schedule. A
/// listening card says the word and shows nothing: do you know what it
/// means? A reading card shows the kanji and says nothing: can you read
/// it? Knowing a word by ear and reading its kanji come apart all the
/// time, and one card for both left no honest grade for either.
///
/// The question shows as little as possible: the word, big, under its JLPT
/// level. Show answer keeps the question on screen and adds the answer
/// under a rule, as Anki does — the reading, the meanings, and the bubble
/// the word was found in. Four buttons grade it, each labelled with when
/// the card comes back. The session itself (what's due, learning steps,
/// the daily ration of new cards) is core/srs.dart's StudySession.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/srs.dart';
import '../models.dart';
import '../services/speech.dart';
import '../services/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/confetti.dart';
import '../widgets/critter.dart';
import '../widgets/srs_widgets.dart';

class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({
    super.key,
    this.mangaId,
    this.skill = CardSkill.listening,
  });

  final String? mangaId;
  final CardSkill skill;

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen> {
  late StudySession _session;
  bool _revealed = false;
  int _answered = 0;

  /// The card on screen, held until it's graded. The session's idea of
  /// "current" changes as learning cards fall due — asked afresh on every
  /// repaint, a card could be swapped out from under you as you tapped
  /// Show answer.
  String? _shown;

  /// Repaints while waiting on a learning step, so the card appears when
  /// it's due without a tap.
  Timer? _tick;

  /// The listening card last said aloud, so each is said once on arrival
  /// rather than on every repaint.
  String? _saidFor;

  /// Why a listening card couldn't be said — no Japanese voice — shown on
  /// the card rather than as a snackbar over the buttons on every card.
  String? _voiceProblem;

  CardSkill get _skill => widget.skill;

  @override
  void initState() {
    super.initState();
    final lib = AppScope.read(context);
    _session = StudySession(
      {
        for (final w in lib.cardsFor(widget.mangaId, _skill))
          w.id: w.card(_skill),
      },
      DateTime.now(),
      newLimit: lib.newCardAllowanceToday(_skill),
    );
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _grade(String id, Grade grade) {
    final state = _session.answer(id, grade, DateTime.now());
    AppScope.read(context).setCard(_skill, id, state);
    HapticFeedback.selectionClick();
    setState(() {
      _revealed = false;
      _answered++;
      _shown = null;
    });
  }

  void _undo() {
    final undone = _session.undo();
    if (undone == null) return;
    AppScope.read(context).setCard(_skill, undone.$1, undone.$2);
    _saidFor = null;
    setState(() {
      _revealed = true;
      if (_answered > 0) _answered--;
      _shown = undone.$1;
    });
  }

  void _moreNew() {
    final added = _session.addNew(
      AppScope.read(context).cardsFor(widget.mangaId, _skill).map((w) => w.id),
      10,
    );
    setState(() {});
    if (added == 0) toast(context, 'No new cards left in this deck.');
  }

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.library(context);
    final byId = {
      for (final w in lib.cardsFor(widget.mangaId, _skill)) w.id: w,
    };
    final now = DateTime.now();
    final id = _shown ??= _session.current(now);
    final word = id == null ? null : byId[id];
    final remaining =
        _session.newCount + _session.learningCount + _session.reviewCount;
    final total = _answered + remaining;
    // A listening card is its sound: say it as it arrives.
    if (_skill == CardSkill.listening &&
        word != null &&
        !_revealed &&
        _saidFor != word.id) {
      _saidFor = word.id;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final e = word.entry;
        final problem = await Speech.instance.say(
          e.reading.isEmpty ? e.word : e.reading,
        );
        if (mounted && problem != _voiceProblem) {
          setState(() => _voiceProblem = problem);
        }
      });
    }

    return Scaffold(
      backgroundColor: C.ground,
      appBar: AppBar(
        backgroundColor: C.ground,
        foregroundColor: C.text,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          word == null
              ? switch (_skill) {
                  CardSkill.listening => 'Listening cards',
                  CardSkill.reading => 'Reading cards',
                }
              : '$_answered / $total',
          style: T.headlineMd,
        ),
        actions: [
          IconButton(
            tooltip: 'Undo',
            onPressed: _session.canUndo ? _undo : null,
            icon: const Icon(Icons.undo_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 1 : _answered / total,
            minHeight: 4,
            backgroundColor: C.track,
            color: C.lime,
          ),
        ),
      ),
      body: word == null
          ? _done(lib, now)
          : Column(
              children: [
                Expanded(
                  child: _Face(
                    key: ValueKey('${word.id}:$_revealed'),
                    word: word,
                    skill: _skill,
                    revealed: _revealed,
                    voiceProblem: _voiceProblem,
                    mangaTitle: lib.mangaById(word.mangaId)?.title,
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SrsCounts(
                          newCards: _session.newCount,
                          learning: _session.learningCount,
                          review: _session.reviewCount,
                          current: word.card(_skill),
                        ),
                        const SizedBox(height: 12),
                        _revealed
                            ? GradeRow(
                                previews: previewAll(word.card(_skill), now),
                                now: now,
                                onGrade: (g) => _grade(word.id, g),
                              )
                            // Audio beside the thumb rather than up in the
                            // top bar: hearing the word is part of answering.
                            : Row(
                                children: [
                                  Expanded(
                                    child: BigButton(
                                      label: 'Show answer',
                                      onPressed: () =>
                                          setState(() => _revealed = true),
                                    ),
                                  ),
                                  // On a reading card the sound is the
                                  // answer, so it waits for Show answer.
                                  if (_skill == CardSkill.listening) ...[
                                    const SizedBox(width: 8),
                                    _SayButton(entry: word.entry),
                                  ],
                                ],
                              ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _done(Library lib, DateTime now) {
    final nextLearning = _session.nextLearningDue;
    if (nextLearning != null) {
      return DoneMessage(
        title: 'Learning cards coming up',
        body:
            'The next is due in ${formatInterval(nextLearning.difference(now))}. '
            'Stay here and it appears on its own.',
      );
    }
    final deck = lib.cardsFor(widget.mangaId, _skill);
    final newLeft = deck.where((w) => w.card(_skill).isNew).length;
    DateTime? nextDue;
    for (final w in deck) {
      final d = w.card(_skill).due;
      if (d != null &&
          d.isAfter(now) &&
          (nextDue == null || d.isBefore(nextDue))) {
        nextDue = d;
      }
    }
    final message = DoneMessage(
      critter: _answered > 0 ? CritterState.happy : CritterState.empty,
      title: deck.isEmpty
          ? _skill == CardSkill.reading
                ? 'No kanji words in this deck'
                : 'No cards yet'
          : _answered > 0
          ? '$_answered reviewed'
          : 'Nothing due right now',
      body: [
        if (deck.isNotEmpty)
          'Congratulations! You have finished this deck for now.',
        if (nextDue != null)
          'Next review in ${formatInterval(nextDue.difference(now))}.',
      ].join(' '),
      actions: [
        if (newLeft > 0) ...[
          OutlinedButton.icon(
            onPressed: _moreNew,
            icon: const Icon(Icons.add_rounded),
            label: Text('Study 10 more new cards ($newLeft left)'),
          ),
          const SizedBox(height: 12),
        ],
        BigButton(label: 'Back', onPressed: () => Navigator.maybePop(context)),
      ],
    );
    // Finishing a day's cards is the habit worth celebrating — not opening
    // the screen with nothing due.
    if (_answered == 0) return message;
    return Stack(
      children: [
        message,
        const Positioned.fill(child: Confetti()),
      ],
    );
  }
}

Future<void> _say(BuildContext context, Entry e) async {
  final problem = await Speech.instance.say(
    e.reading.isEmpty ? e.word : e.reading,
  );
  if (problem != null && context.mounted) toast(context, problem);
}

/// One card. The question part never moves when the answer appears — only
/// the part below the rule is added — so your eye stays on the word.
class _Face extends StatelessWidget {
  const _Face({
    super.key,
    required this.word,
    required this.skill,
    required this.revealed,
    this.voiceProblem,
    this.mangaTitle,
  });

  final Word word;
  final CardSkill skill;
  final bool revealed;
  final String? voiceProblem;
  final String? mangaTitle;

  @override
  Widget build(BuildContext context) {
    final e = word.entry;
    final hidden = skill == CardSkill.listening && !revealed;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 16),
        Center(child: _LevelChip(e.jlpt)),
        const SizedBox(height: 16),
        if (hidden)
          // Nothing written: the question is the sound.
          Center(
            child: Column(
              children: [
                const SizedBox(height: 24),
                IconButton.filledTonal(
                  tooltip: 'Hear it again',
                  iconSize: 56,
                  style: IconButton.styleFrom(
                    padding: const EdgeInsets.all(28),
                  ),
                  icon: const Icon(Icons.hearing_rounded),
                  onPressed: () => _say(context, e),
                ),
                const SizedBox(height: 16),
                Text(
                  'What does it mean?',
                  style: T.bodyLg.copyWith(color: C.textDim),
                ),
                if (voiceProblem != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    voiceProblem!,
                    textAlign: TextAlign.center,
                    style: T.bodyMd.copyWith(color: C.danger),
                  ),
                ],
              ],
            ),
          )
        else
          Center(
            child: Text(e.word, style: Jp.word, textAlign: TextAlign.center),
          ),
        if (revealed) ...[
          const SizedBox(height: 12),
          const Divider(color: C.border, thickness: 1, height: 24),
          // The reading is only worth showing when it differs from the
          // written form; a kana word already is its reading.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (e.hasKanji) Text(e.reading, style: Jp.reading),
              IconButton(
                tooltip: 'Say it',
                icon: const Icon(Icons.volume_up_outlined, color: C.textDim),
                onPressed: () => _say(context, e),
              ),
            ],
          ),
          Center(
            child: Text(
              e.romaji,
              style: T.monoBold.copyWith(color: C.textDim, fontSize: 14),
            ),
          ),
          if (word.surface.isNotEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'On the page: '),
                    TextSpan(
                      text: word.surface,
                      style: const TextStyle(color: C.lime),
                    ),
                    if (word.form.isNotEmpty)
                      TextSpan(text: '  ·  ${word.form}'),
                  ],
                ),
                textAlign: TextAlign.center,
                style: T.monoBold.copyWith(color: C.textDim, fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Center(
            child: Text(
              e.shortMeaning,
              textAlign: TextAlign.center,
              style: T.headlineMd.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (e.senses.isNotEmpty &&
              e.senses.first.partsOfSpeech.isNotEmpty) ...[
            const SizedBox(height: 6),
            Center(
              child: Text(
                e.senses.first.partsOfSpeech.join(', '),
                textAlign: TextAlign.center,
                style: T.bodyMd.copyWith(color: C.textDim, fontSize: 12),
              ),
            ),
          ],
          if (e.common || e.wanikani != null) ...[
            const SizedBox(height: 8),
            Center(
              child: Wrap(
                spacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (e.common) const _Tag('common'),
                  if (e.wanikani != null) _Tag('WaniKani ${e.wanikani}'),
                ],
              ),
            ),
          ],
          if (e.senses.length > 1 ||
              (e.senses.isNotEmpty && e.senses.first.glosses.length > 2)) ...[
            const SizedBox(height: 16),
            _Senses(e),
          ],
          // Only when the word is really in it: words saved before 1.0.6
          // could carry whichever bubble happened to be selected.
          if (findInSentence(e, word.context, surface: word.surface)
              case final match?) ...[
            const SizedBox(height: 12),
            _ContextCard(text: word.context, match: match, source: mangaTitle),
          ],
        ],
      ],
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip(this.level);

  final String? level;

  @override
  Widget build(BuildContext context) {
    final colour = jlptColour(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        level ?? 'not on a JLPT list',
        style: T.pill.copyWith(color: level == null ? C.textDim : colour),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    label: Text(label, style: T.bodyMd.copyWith(fontSize: 11)),
    visualDensity: VisualDensity.compact,
    backgroundColor: C.surface,
    side: const BorderSide(color: C.border),
  );
}

/// Every sense, numbered, for words with more than the one-line meaning.
class _Senses extends StatelessWidget {
  const _Senses(this.entry);

  final Entry entry;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: C.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < entry.senses.length && i < 6; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${i + 1}. ',
                        style: const TextStyle(color: C.textDim),
                      ),
                      TextSpan(text: entry.senses[i].glosses.join('; ')),
                      if (entry.senses[i].partsOfSpeech.isNotEmpty)
                        TextSpan(
                          text: '  ${entry.senses[i].partsOfSpeech.join(', ')}',
                          style: const TextStyle(
                            color: C.inactive,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                  style: T.bodyMd,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The bubble the word came from — what jlptbenkyo shows as an example
/// sentence, except this one is from your own book.
class _ContextCard extends StatelessWidget {
  const _ContextCard({required this.text, required this.match, this.source});

  final String text;

  /// Where the word sits in [text], highlighted.
  final (int, int) match;
  final String? source;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: C.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              source == null
                  ? 'FROM THE PAGE'
                  : 'FROM ${source!.toUpperCase()}',
              style: T.monoSm,
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: text.substring(0, match.$1)),
                    TextSpan(
                      text: text.substring(match.$1, match.$2),
                      style: const TextStyle(
                        color: C.lime,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(text: text.substring(match.$2)),
                  ],
                ),
                style: Jp.sentence,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Say the sentence',
                icon: const Icon(Icons.volume_up_outlined, color: C.textDim),
                onPressed: () async {
                  final problem = await Speech.instance.say(text);
                  if (problem != null && context.mounted) {
                    toast(context, problem);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SayButton extends StatelessWidget {
  const _SayButton({required this.entry});

  final Entry entry;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 60,
    height: 60,
    child: IconButton.outlined(
      tooltip: 'Say it',
      style: IconButton.styleFrom(
        backgroundColor: C.surface,
        side: const BorderSide(color: C.ghostBorder, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: const Icon(Icons.volume_up_outlined, color: C.text),
      onPressed: () => _say(context, entry),
    ),
  );
}
