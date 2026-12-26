/// Where one critter is relative to another, worked out from where they
/// stand: the engine under "Where is Ari-kun?" (tk-6dc5).
///
/// Nothing here is scripted per round. A round places the critters, and the
/// right answer, the two wrong ones and the sentence all come from
/// [relationOf] reading that layout back. The layout generator aims at a
/// relation, but what is asked is whatever the positions actually say, and a
/// layout that says nothing clear is thrown away and placed again.
///
/// Pure Dart, no Flutter: the stage draws a [Scene], this decides what it
/// means.
library;

import 'dart:math';

/// A spot on the stage. [x] runs left (-1) to right (1); [z] runs from the
/// front of the stage (0) to the back (1); [y] is height off the ground, in
/// critter heights (1 = standing on a critter's head).
class Spot {
  const Spot(this.x, this.z, [this.y = 0]);

  final double x;
  final double z;
  final double y;

  Spot lerp(Spot to, double t) =>
      Spot(_l(x, to.x, t), _l(z, to.z, t), _l(y, to.y, t));

  static double _l(double a, double b, double t) => a + (b - a) * t;

  @override
  String toString() =>
      'Spot(${x.toStringAsFixed(2)}, ${z.toStringAsFixed(2)}, '
      '${y.toStringAsFixed(2)})';
}

/// The relation words, v1. Later: 隣, 中, 下, 右, 左.
enum Relation {
  front('前', 'まえ', 'in front of'),
  behind('後ろ', 'うしろ', 'behind'),
  onTop('上', 'うえ', 'on top of'),
  near('近く', 'ちかく', 'near'),
  far('遠く', 'とおく', 'far from');

  const Relation(this.word, this.reading, this.english);

  final String word;
  final String reading;
  final String english;
}

/// Someone on the stage. People take います; things (later) take あります.
class Critter {
  const Critter(this.id, this.name, this.reading, this.english);

  final String id;
  final String name;
  final String reading;
  final String english;
}

const ari = Critter('ari', 'アリくん', 'ありくん', 'Ari-kun');
const maki = Critter('maki', 'マキちゃん', 'まきちゃん', 'Maki-chan');

// The bands each relation needs, with gaps between them so no layout can
// read as two things at once. Units are the stage's: a critter is about
// 0.35 wide in x.
const _overlapX = 0.36; // closer than this in x, one hides part of the other
const _depthGap =
    0.25; // this much further back (or forward) is behind (or in front)
const _sideBySideZ = 0.12; // near means level with, not in front or behind
const _nearMin = 0.42, _nearMax = 0.65; // apart, but close
const _farMin = 1.1; // across the stage
const _depthWeight = 0.8; // depth counts a little less than side to side

/// Where [subject] stands relative to [reference]: the relation the picture
/// shows, or null when it shows nothing clear-cut.
Relation? relationOf(Spot subject, Spot reference) {
  final dx = (subject.x - reference.x).abs();
  final dz = subject.z - reference.z;
  if (subject.y > 0.5) {
    return dx < 0.15 && dz.abs() < 0.1 && reference.y == 0
        ? Relation.onTop
        : null;
  }
  if (subject.y > 0.02 || reference.y > 0.02) return null;
  if (dx < _overlapX && dz <= -_depthGap) return Relation.front;
  if (dx < _overlapX && dz >= _depthGap) return Relation.behind;
  if (dz.abs() < _sideBySideZ && dx >= _nearMin && dx <= _nearMax) {
    return Relation.near;
  }
  final dist = sqrt(dx * dx + pow(dz * _depthWeight, 2));
  if (dist >= _farMin) return Relation.far;
  return null;
}

/// One question: who stands where, what's asked, and the three choices.
class Round {
  Round({
    required this.spots,
    required this.subject,
    required this.reference,
    required this.choices,
  }) : answer = relationOf(spots[subject.id]!, spots[reference.id]!)!;

  final Map<String, Spot> spots;
  final Critter subject;
  final Critter reference;

  /// What the layout shows: read back from [spots], never stored apart.
  final Relation answer;
  final List<Relation> choices;

  String get question => '${subject.name}はどこですか？';
  String get prompt => '${subject.name}は${reference.name}の…？';

  /// The full sentence for an answer: アリくんはマキちゃんの後ろにいます。
  /// 遠く takes から (from), not の: マキちゃんから遠くにいます.
  String sentence([Relation? r]) =>
      sentenceFor(subject, reference, r ?? answer);
  String reading([Relation? r]) => readingFor(subject, reference, r ?? answer);
  String english([Relation? r]) => englishFor(subject, reference, r ?? answer);
}

String sentenceFor(Critter s, Critter ref, Relation r) => r == Relation.far
    ? '${s.name}は${ref.name}から${r.word}にいます。'
    : '${s.name}は${ref.name}の${r.word}にいます。';

String readingFor(Critter s, Critter ref, Relation r) => r == Relation.far
    ? '${s.reading}は${ref.reading}から${r.reading}にいます。'
    : '${s.reading}は${ref.reading}の${r.reading}にいます。';

String englishFor(Critter s, Critter ref, Relation r) =>
    '${s.english} is ${r.english} ${ref.english}.';

/// Places critters for rounds. Seeded, so tests can replay a run.
class RoundMaker {
  RoundMaker([int? seed]) : _rng = Random(seed);

  final Random _rng;

  double _in(double lo, double hi) => lo + _rng.nextDouble() * (hi - lo);
  double _sign() => _rng.nextBool() ? 1 : -1;

  /// A round whose layout shows [target]. Layouts that come out ambiguous
  /// are placed again; the answer is read from the layout either way.
  ///
  /// [stay] keeps the reference where it already stands when that layout
  /// can work, so between rounds it's Ari-kun who moves.
  Round make(
    Relation target, {
    Critter subject = ari,
    Critter reference = maki,
    Spot? stay,
  }) {
    for (var tries = 0; tries < 300; tries++) {
      var (s, r) = _place(target);
      if (stay != null && tries < 150) {
        // the same layout, slid so the reference is where it was
        final dx = stay.x - r.x, dz = stay.z - r.z;
        s = Spot(s.x + dx, s.z + dz, s.y);
        r = stay;
      }
      if (!_onStage(s) || !_onStage(r)) continue;
      if (relationOf(s, r) != target) continue;
      final others = Relation.values.where((x) => x != target).toList()
        ..shuffle(_rng);
      final choices = [target, others[0], others[1]]..shuffle(_rng);
      return Round(
        spots: {subject.id: s, reference.id: r},
        subject: subject,
        reference: reference,
        choices: choices,
      );
    }
    throw StateError('could not place $target');
  }

  /// Picks what to ask next: never the same twice running, and the ones not
  /// yet got right come up more often.
  Relation next({Relation? last, Set<Relation> got = const {}}) {
    final pool = <Relation>[
      for (final r in Relation.values)
        if (r != last) ...[r, if (!got.contains(r)) r, if (!got.contains(r)) r],
    ];
    return pool[_rng.nextInt(pool.length)];
  }

  bool _onStage(Spot s) => s.x >= -0.95 && s.x <= 0.95 && s.z >= 0 && s.z <= 1;

  (Spot, Spot) _place(Relation target) {
    switch (target) {
      case Relation.front:
        // Maki towards the back, Ari well forward and a little to one side,
        // so Ari is bigger and covers part of Maki.
        final m = Spot(_in(-0.4, 0.4), _in(0.5, 0.85));
        return (Spot(m.x + _sign() * _in(0.1, 0.22), m.z - _in(0.35, 0.5)), m);
      case Relation.behind:
        // Maki forward, Ari further back and off-centre, so he is smaller,
        // half hidden by Maki, and still peeks out.
        final m = Spot(_in(-0.35, 0.35), _in(0.05, 0.4));
        return (Spot(m.x + _sign() * _in(0.24, 0.32), m.z + _in(0.4, 0.5)), m);
      case Relation.onTop:
        // Further back, so both stacked still fit on the stage.
        final m = Spot(_in(-0.4, 0.4), _in(0.5, 0.8));
        return (Spot(m.x, m.z, 1), m);
      case Relation.near:
        final m = Spot(_in(-0.3, 0.3), _in(0.2, 0.7));
        return (
          Spot(m.x + _sign() * _in(0.46, 0.6), m.z + _in(-0.06, 0.06)),
          m,
        );
      case Relation.far:
        // Opposite ends of the stage.
        final side = _sign();
        final m = Spot(side * _in(0.55, 0.85), _in(0.1, 0.9));
        return (Spot(-side * _in(0.5, 0.85), _in(0.1, 0.9)), m);
    }
  }
}

/// What's been covered, by relation: shown as coverage, not a streak.
class Coverage {
  final Map<Relation, int> seen = {};
  final Map<Relation, int> right = {};

  void record(Relation answer, {required bool correct}) {
    seen[answer] = (seen[answer] ?? 0) + 1;
    if (correct) right[answer] = (right[answer] ?? 0) + 1;
  }

  Set<Relation> get got => {...right.keys};
}
