import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manabee/core/srs.dart';
import 'package:manabee/main.dart';
import 'package:manabee/models.dart';
import 'package:manabee/screens/flashcards_screen.dart';
import 'package:manabee/services/jisho.dart';
import 'package:manabee/services/store.dart';
import 'package:manabee/widgets/confetti.dart';

Future<Library> pump(
  WidgetTester tester, [
  void Function(Library)? seed,
]) async {
  // A phone, not the default 800×600 landscape test window.
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final lib = Library(MemoryStorage());
  seed?.call(lib);
  await tester.pumpWidget(ManabeeApp(library: lib, dictionary: Jisho()));
  await tester.pump();
  return lib;
}

Entry wakai() => const Entry(
  word: '若い',
  reading: 'わかい',
  senses: [
    Sense(glosses: ['young', 'youthful'], partsOfSpeech: ['I-adjective']),
  ],
  common: true,
  jlpt: 'N5',
);

void main() {
  testWidgets('empty library offers an import', (tester) async {
    await pump(tester);
    expect(find.text('Your shelf is empty'), findsOneWidget);
    expect(find.text('Import your own'), findsOneWidget);
    // and the example immersion pack (tk-5c22)
    expect(find.byKey(const ValueKey('add-example-pack')), findsOneWidget);
  });

  testWidgets('dock switches tabs', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.inventory_2_outlined));
    await tester.pumpAndSettle();
    expect(find.text('No flash cards yet.'), findsWidgets);
    expect(find.text('Listening'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded).last);
    await tester.pumpAndSettle();
    // An empty Words tab offers a commonplace book to start.
    expect(find.text('Commonplace book'), findsOneWidget);
  });

  testWidgets('a manga shows on the shelf with its progress', (tester) async {
    await pump(tester, (lib) {
      lib.mangas.add(
        Manga(
          id: 'm',
          title: 'Mushishi',
          chapters: [
            Chapter(
              id: 'c',
              title: '01# Chapter',
              pages: ['x/1.jpg', 'x/2.jpg'],
              readUpTo: 1,
            ),
          ],
        ),
      );
    });
    expect(find.text('Mushishi'), findsOneWidget);
    expect(find.text('Chapter 1 of 1 Completed'), findsOneWidget);
  });

  testWidgets('study tab shows today\'s counts and opens a session', (
    tester,
  ) async {
    final lib = await pump(tester, (lib) => lib.saveWord('m', wakai()));
    await tester.tap(find.byIcon(Icons.inventory_2_outlined));
    await tester.pumpAndSettle();
    // Two decks: by ear and by kanji, each with its own Study button.
    expect(find.text('Listening cards'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Reading cards'),
      find.byType(ListView).first,
      const Offset(0, -200),
    );
    expect(find.text('Study 1'), findsNWidgets(2));
    await tester.ensureVisible(find.text('Study 1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study 1').last);
    await tester.pumpAndSettle();
    // The reading deck: the kanji on the card.
    expect(find.text('若い'), findsOneWidget);
    Navigator.of(tester.element(find.text('Show answer'))).pop();
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Listening cards'),
      find.byType(ListView).first,
      const Offset(0, 200),
    );
    await tester.tap(find.text('Study 1').first);
    await tester.pumpAndSettle();
    expect(find.text('Show answer'), findsOneWidget);
    // Full screen, above the dock.
    expect(find.byIcon(Icons.inventory_2_outlined), findsNothing);
    await lib.save();
  });

  testWidgets('flash card: question, answer under a rule, grade, undo', (
    tester,
  ) async {
    final lib = await pump(tester, (lib) => lib.saveWord('m', wakai()));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const FlashcardsScreen()));
    await tester.pumpAndSettle();

    // A listening card: the word is said, not shown.
    expect(find.text('若い'), findsNothing);
    expect(find.text('What does it mean?'), findsOneWidget);
    expect(find.text('N5'), findsOneWidget);
    expect(find.text('wakai'), findsNothing);
    expect(find.text('young; youthful'), findsNothing);
    expect(find.text('0 / 1'), findsOneWidget);
    // The speaker sits beside Show answer, not up in the app bar.
    final say = tester.getCenter(find.byTooltip('Say it'));
    final show = tester.getCenter(find.text('Show answer'));
    expect((say.dy - show.dy).abs(), lessThan(4));
    expect(say.dx, greaterThan(show.dx));
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Say it'),
      ),
      findsNothing,
    );

    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    expect(find.text('若い'), findsOneWidget);
    expect(find.text('わかい'), findsOneWidget);
    expect(find.text('wakai'), findsOneWidget);
    expect(find.text('young; youthful'), findsOneWidget);
    // Each button carries the interval it would give a brand-new card.
    expect(find.text('Again'), findsOneWidget);
    expect(find.text('1m'), findsNWidgets(2)); // Again, Hard
    expect(find.text('10m'), findsOneWidget); // Good
    expect(find.text('4d'), findsOneWidget); // Easy

    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(lib.words.single.review.isLearning, isTrue);
    // Nothing else to study, so the learning card is shown again early.
    expect(find.text('Show answer'), findsOneWidget);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(lib.words.single.review.isNew, isTrue);

    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(lib.words.single.review.intervalDays, kEasyIntervalDays);
    expect(find.text('1 reviewed'), findsOneWidget);
    expect(find.byType(Confetti), findsOneWidget);
    expect(find.textContaining('Congratulations'), findsOneWidget);

    await lib.save();
  });

  testWidgets('reading card: kanji shown, sound held back, its own schedule', (
    tester,
  ) async {
    final lib = await pump(tester, (lib) => lib.saveWord('m', wakai()));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute(
        builder: (_) => const FlashcardsScreen(skill: CardSkill.reading),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('若い'), findsOneWidget);
    expect(find.text('わかい'), findsNothing);
    // Hearing it would give the reading away.
    expect(find.byTooltip('Say it'), findsNothing);

    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    expect(find.text('わかい'), findsOneWidget);
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    // Graded on the reading schedule; the listening card is untouched.
    expect(lib.words.single.kanjiReview.intervalDays, kEasyIntervalDays);
    expect(lib.words.single.review.isNew, isTrue);
    await lib.save();
  });

  testWidgets('a kana word has no reading card', (tester) async {
    final lib = await pump(
      tester,
      (lib) => lib.saveWord(
        'm',
        const Entry(
          word: 'すごい',
          reading: 'すごい',
          senses: [
            Sense(glosses: ['amazing']),
          ],
        ),
      ),
    );
    expect(lib.cardsFor(null, CardSkill.listening), hasLength(1));
    expect(lib.cardsFor(null, CardSkill.reading), isEmpty);
    await lib.save();
  });
}
