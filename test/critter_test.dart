import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manabee/widgets/common.dart';
import 'package:manabee/widgets/critter.dart';
import 'package:manabee/widgets/critter_clips.dart';
import 'package:manabee/widgets/srs_widgets.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(body: child),
  ),
);

String _shown(WidgetTester tester) =>
    (tester.widget<Image>(find.byType(Image)).image as AssetImage).assetName;

void main() {
  test('every state has its move and its still in the app', () {
    for (final s in CritterState.values) {
      final clip = critterClips[s.name];
      expect(clip, isNotNull, reason: s.name);
      expect(File(clip!.asset).existsSync(), isTrue, reason: clip.asset);
      expect(File(clip.still).existsSync(), isTrue, reason: clip.still);
    }
  });

  testWidgets('an empty list shows the critter sitting', (tester) async {
    await tester.pumpWidget(_app(const EmptyState(title: 'No words yet')));
    expect(_shown(tester), 'assets/critter/empty.webp');
  });

  testWidgets('it holds still when animations are off', (tester) async {
    await tester.pumpWidget(
      _app(const EmptyState(title: 'No words yet'), still: true),
    );
    expect(_shown(tester), 'assets/critter/empty.png');
  });

  testWidgets('a finished deck shows it dancing', (tester) async {
    await tester.pumpWidget(
      _app(
        const DoneMessage(
          critter: CritterState.happy,
          title: '5 reviewed',
          body: '',
        ),
      ),
    );
    expect(_shown(tester), 'assets/critter/happy.webp');
  });

  testWidgets('a short wait shows nothing, a long one the critter', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const CritterLoading()));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(Critter), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_shown(tester), 'assets/critter/loading.webp');
    expect(find.text('Loading…'), findsOneWidget);
  });

  testWidgets('a short screen scrolls instead of overflowing', (tester) async {
    tester.view.physicalSize = const Size(320, 260);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        EmptyState(
          title: 'Your shelf is empty',
          body: 'Start with the free pack, or bring your own. ' * 3,
          action: LimeButton(label: 'Go', onPressed: () {}),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Go'));
    expect(find.text('Go').hitTestable(), findsOneWidget);
  });

  testWidgets('a full-screen page ends above the system buttons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: GridScaffold(
          header: false,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: LimeButton(label: 'Next', onPressed: () {}),
          ),
        ),
      ),
    );
    expect(
      tester.getRect(find.byType(LimeButton)).bottom,
      lessThanOrEqualTo(752),
    );
  });
}
