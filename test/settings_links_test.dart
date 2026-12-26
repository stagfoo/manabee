import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manabee/main.dart';
import 'package:manabee/services/jisho.dart';
import 'package:manabee/services/store.dart';

void main() {
  testWidgets('Settings links out to the app shelf (tk-9ca9)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ManabeeApp(library: Library(MemoryStorage()), dictionary: Jisho()),
    );
    await tester.pump();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed('/settings');
    await tester.pumpAndSettle();

    final shelf = find.text('More Stagfoo apps');
    await tester.scrollUntilVisible(shelf, 200);
    final row = find.ancestor(of: shelf, matching: find.byType(ListTile));
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.open_in_new_rounded),
      ),
      findsOneWidget,
    );
    // beside the manifesto, in the app's own links
    expect(find.text('The Stagfoo manifesto'), findsOneWidget);
  });
}
