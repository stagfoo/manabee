import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manabee/models.dart';
import 'package:manabee/services/packs.dart';
import 'package:manabee/services/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('manabee-pack-'));
  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'the example pack installs as a collection, notes and credits',
    () async {
      final lib = Library(FileStorage(dir.path));
      final m = await ImmersionPack.example.install(lib);

      expect(m.id, ImmersionPack.example.id);
      expect(lib.mangaById(m.id), same(m));
      expect(m.chapters.single.pages, hasLength(4));
      for (final p in m.chapters.single.pages) {
        final f = File(lib.resolve(p));
        expect(f.existsSync(), isTrue, reason: p);
        expect(f.lengthSync(), greaterThan(20000), reason: p);
      }
      // every page has notes, each inside its photo, with both languages
      for (var i = 0; i < 4; i++) {
        expect(m.bubbles.where((b) => b.page == i), isNotEmpty, reason: '$i');
      }
      for (final b in m.bubbles) {
        final r = b.region!;
        expect(
          r.left >= 0 && r.top >= 0 && r.right <= 1 && r.bottom <= 1,
          isTrue,
        );
        expect(r.contains(b.position), isTrue);
        expect(b.source, isNotEmpty);
        expect(b.translation, isNotEmpty);
      }
      expect(m.bubbles.map((b) => b.id).toSet(), hasLength(m.bubbles.length));
      // the photos' authors, and their licence, are credited
      expect(m.credits.join('\n'), contains('CC0'));
      expect(m.credits.where((c) => c.contains(' by ')), hasLength(4));
    },
  );

  test('adding it again keeps one copy; credits survive a save', () async {
    final lib = Library(FileStorage(dir.path));
    await ImmersionPack.example.install(lib);
    await ImmersionPack.example.install(lib);
    expect(
      lib.mangas.where((m) => m.id == ImmersionPack.example.id),
      hasLength(1),
    );
    final m = lib.mangaById(ImmersionPack.example.id)!;
    final back = Manga.fromJson(
      jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
    );
    expect(back.credits, m.credits);
    expect(back.bubbles, hasLength(m.bubbles.length));
  });

  test('pack.json names the same id as the code', () async {
    final j = jsonDecode(
      await rootBundle.loadString('assets/packs/getting_around/pack.json'),
    ) as Map<String, dynamic>;
    expect(j['id'], ImmersionPack.example.id);
  });
}
