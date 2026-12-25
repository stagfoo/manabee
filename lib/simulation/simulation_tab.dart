/// The Simulation tab: "Where is Ari-kun?", a spatial-language mini-game
/// with two 3D critters (tk-6dc5).
///
/// Everything for it lives in lib/simulation/. The shell registers it as
/// one tab (lib/screens/shell.dart); taking that line out removes it and
/// touches nothing else.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../services/speech.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'relations.dart';
import 'stage.dart';

class SimulationTab extends StatefulWidget {
  const SimulationTab({super.key, this.seed});

  /// Fixes the run of rounds, for tests.
  final int? seed;

  @override
  State<SimulationTab> createState() => SimulationTabState();
}

class SimulationTabState extends State<SimulationTab>
    with SingleTickerProviderStateMixin {
  late final RoundMaker _maker = RoundMaker(widget.seed);
  final _coverage = Coverage();
  late Round _round;

  /// The round on screen, for tests.
  @visibleForTesting
  Round get round => _round;
  Relation? _picked;

  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  )..addListener(() => setState(() {}));
  late Map<String, Spot> _from;

  @override
  void initState() {
    super.initState();
    _round = _maker.make(_maker.next());
    _from = _round.spots;
    _move.value = 1;
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  /// Where everyone is right now: on the way from the last layout to this
  /// one. The one asked about hops as it goes.
  Map<String, Spot> get _now {
    final t = Curves.easeInOut.transform(_move.value);
    return {
      for (final e in _round.spots.entries)
        e.key: () {
          final from = _from[e.key] ?? e.value;
          final s = from.lerp(e.value, t);
          if (e.key != _round.subject.id) return s;
          final climb = (from.y - e.value.y).abs() > 0.5;
          return Spot(s.x, s.z, s.y + sin(pi * t) * (climb ? 0.35 : 0.12));
        }(),
    };
  }

  void _pick(Relation r) {
    if (_picked != null) return;
    setState(() {
      _picked = r;
      _coverage.record(_round.answer, correct: r == _round.answer);
    });
    Speech.instance.say(_round.sentence());
  }

  void _next() {
    setState(() {
      _from = _now;
      _round = _maker.make(
        _maker.next(last: _round.answer, got: _coverage.got),
      );
      _picked = null;
    });
    _move.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    final right = picked == _round.answer;
    return GridScaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text('Where is Ari-kun?', style: T.headlineLg),
          const SizedBox(height: 4),
          Text(
            'Ari-kun moves. Say where he is from Maki-chan.',
            style: T.bodyMd.copyWith(color: C.textDim),
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 1,
            child: SimStage(
              key: const ValueKey('stage'),
              spots: _now,
              happy: picked != null && right && _move.isCompleted
                  ? {ari.id, maki.id}
                  : const {},
            ),
          ),
          const SizedBox(height: 12),
          Text(_round.question, style: T.headlineMd, textAlign: TextAlign.center),
          Text(
            _round.prompt,
            style: T.bodyLg.copyWith(color: C.textDim),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final r in _round.choices) ...[
                if (r != _round.choices.first) const SizedBox(width: 10),
                Expanded(
                  child: _Choice(
                    relation: r,
                    state: picked == null
                        ? _ChoiceState.open
                        : r == _round.answer
                        ? _ChoiceState.right
                        : r == picked
                        ? _ChoiceState.wrong
                        : _ChoiceState.idle,
                    onTap: _move.isAnimating ? null : () => _pick(r),
                  ),
                ),
              ],
            ],
          ),
          if (picked != null) ...[
            const SizedBox(height: 16),
            _Feedback(round: _round, right: right),
            const SizedBox(height: 14),
            LimeButton(
              label: 'Next',
              icon: Icons.arrow_forward_rounded,
              onPressed: _next,
            ),
          ],
          const SizedBox(height: 22),
          _CoverageRow(coverage: _coverage),
        ],
      ),
    );
  }
}

enum _ChoiceState { open, idle, right, wrong }

class _Choice extends StatelessWidget {
  const _Choice({required this.relation, required this.state, this.onTap});

  final Relation relation;
  final _ChoiceState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (state) {
      _ChoiceState.right => (C.mint, C.onLime, C.mint),
      _ChoiceState.wrong => (C.surface, C.danger, C.danger),
      _ChoiceState.idle => (C.surface, C.inactive, C.border),
      _ChoiceState.open => (C.surface, C.text, C.ghostBorder),
    };
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: border, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: state == _ChoiceState.open ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Text(
                relation.reading,
                style: T.pill.copyWith(color: fg.withValues(alpha: 0.7), fontSize: 12),
              ),
              Text(
                relation.word,
                style: T.headlineMd.copyWith(color: fg, fontSize: 24),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback({required this.round, required this.right});

  final Round round;
  final bool right;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: right ? C.mint : C.ghostBorder, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  right ? 'Yes!' : 'It\'s ${round.answer.word} (${round.answer.reading}).',
                  style: T.pill.copyWith(color: right ? C.mint : C.textDim),
                ),
                const SizedBox(height: 6),
                Text(
                  round.reading(),
                  style: T.bodyMd.copyWith(color: C.textDim, fontSize: 12),
                ),
                Text(round.sentence(), style: T.headlineMd.copyWith(fontSize: 19)),
                const SizedBox(height: 2),
                Text(round.english(), style: T.bodyMd.copyWith(color: C.textDim)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Say it',
            onPressed: () => Speech.instance.say(round.sentence()),
            icon: const Icon(Icons.volume_up_rounded, color: C.text),
          ),
        ],
      ),
    );
  }
}

/// Which relations you've got right at least once. Coverage, not a streak:
/// a wrong answer takes nothing away.
class _CoverageRow extends StatelessWidget {
  const _CoverageRow({required this.coverage});

  final Coverage coverage;

  @override
  Widget build(BuildContext context) {
    final got = coverage.got;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${got.length} of ${Relation.values.length} places got right',
          style: T.pill.copyWith(color: C.textDim),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in Relation.values)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: got.contains(r) ? C.mint : C.surface,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: got.contains(r)
                        ? C.mint
                        : (coverage.seen[r] ?? 0) > 0
                        ? C.ghostBorder
                        : C.border,
                  ),
                ),
                child: Text(
                  '${r.word} ${r.english}',
                  style: T.pill.copyWith(
                    color: got.contains(r) ? C.onLime : C.textDim,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
