import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manabee/simulation/relations.dart';
import 'package:manabee/simulation/simulation_tab.dart';
import 'package:manabee/simulation/stage.dart';

import 'app_test.dart' show pump;

void main() {
  group('relationOf reads the layout', () {
    test('each relation from positions', () {
      const m = Spot(0, 0.5);
      expect(relationOf(const Spot(0.1, 0.1), m), Relation.front);
      expect(relationOf(const Spot(0.2, 0.9), m), Relation.behind);
      expect(relationOf(const Spot(0, 0.5, 1), m), Relation.onTop);
      expect(relationOf(const Spot(0.5, 0.52), m), Relation.near);
      expect(relationOf(const Spot(-0.9, 0.1), const Spot(0.8, 0.8)), Relation.far);
    });

    test('in-between layouts say nothing rather than guess', () {
      const m = Spot(0, 0.5);
      expect(relationOf(const Spot(0.1, 0.62), m), isNull); // barely behind
      expect(relationOf(const Spot(0.8, 0.5), m), isNull); // neither near nor far
      expect(relationOf(const Spot(0.3, 0.5, 1), m), isNull); // floating, not on
    });

    test('every generated round reads back as what it shows', () {
      final maker = RoundMaker(7);
      for (var i = 0; i < 500; i++) {
        final target = Relation.values[i % Relation.values.length];
        final round = maker.make(target);
        final s = round.spots[ari.id]!, r = round.spots[maki.id]!;
        expect(relationOf(s, r), round.answer);
        expect(round.answer, target);
        expect(round.choices, contains(round.answer));
        expect(round.choices.toSet().length, 3);
        for (final p in [s, r]) {
          expect(p.x, inInclusiveRange(-0.95, 0.95));
          expect(p.z, inInclusiveRange(0, 1));
        }
      }
    });

    test('behind is smaller and overlapped; in front is bigger', () {
      final geo = StageGeometry(const Size(360, 360));
      final maker = RoundMaker(3);
      for (var i = 0; i < 100; i++) {
        final b = maker.make(Relation.behind);
        final ar = geo.rectFor('ari', b.spots['ari']!);
        final mr = geo.rectFor('maki', b.spots['maki']!);
        expect(ar.height, lessThan(mr.height * 0.9));
        expect(ar.overlaps(mr), isTrue);
        // ...and still shows: not wholly hidden behind Maki-chan.
        expect(mr.contains(ar.topLeft) && mr.contains(ar.topRight), isFalse);

        final f = maker.make(Relation.front);
        final af = geo.rectFor('ari', f.spots['ari']!);
        final mf = geo.rectFor('maki', f.spots['maki']!);
        expect(af.height, greaterThan(mf.height * 1.1));
        expect(af.overlaps(mf), isTrue);
      }
    });

    test('on top stays on the stage', () {
      final geo = StageGeometry(const Size(360, 360));
      final maker = RoundMaker(5);
      for (var i = 0; i < 100; i++) {
        final t = maker.make(Relation.onTop);
        expect(geo.rectFor('ari', t.spots['ari']!).top, greaterThanOrEqualTo(0));
      }
    });
  });

  test('sentences', () {
    String s(Relation r) => sentenceFor(ari, maki, r);
    expect(s(Relation.behind), 'アリくんはマキちゃんの後ろにいます。');
    expect(s(Relation.onTop), 'アリくんはマキちゃんの上にいます。');
    expect(s(Relation.far), 'アリくんはマキちゃんから遠くにいます。');
    expect(readingFor(ari, maki, Relation.front), 'ありくんはまきちゃんのまえにいます。');
    expect(englishFor(ari, maki, Relation.near), 'Ari-kun is near Maki-chan.');
  });

  test('coverage counts what was got right, wrong answers take nothing', () {
    final c = Coverage()
      ..record(Relation.front, correct: true)
      ..record(Relation.front, correct: false)
      ..record(Relation.far, correct: false);
    expect(c.got, {Relation.front});
    expect(c.seen[Relation.far], 1);
  });

  testWidgets('the Simulation tab plays a round', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.view_in_ar_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Where is Ari-kun?'), findsOneWidget);
    expect(find.text('アリくんはどこですか？'), findsOneWidget);

    final round = tester
        .state<SimulationTabState>(find.byType(SimulationTab))
        .round;
    await tester.tap(find.text(round.answer.word).first);
    await tester.pump();
    expect(find.text('Yes!'), findsOneWidget);
    expect(find.text(round.sentence()), findsOneWidget);
    await tester.scrollUntilVisible(find.text('1 of 5 places got right'), 200);
    expect(find.text('1 of 5 places got right'), findsOneWidget);

    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Yes!'), findsNothing);
  });
}
