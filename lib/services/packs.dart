/// Immersion packs bundled with the app (tk-5c22). For now one, free: the
/// body. Photos of old statues (the Great Buddha at Kamakura, a pair of temple
/// gate guardians) and a shiatsu sign, with their parts already noted: the
/// Japanese, its reading and what it means. Easy words on purpose; the
/// practical ones (money, time, travel) are for paid packs. It installs as an
/// ordinary collection, so the reader, the dictionary and flash cards all work
/// on it, offline.
///
/// A pack is a folder under assets/packs/: its photos and a pack.json with
/// the title, the credits and each page's notes (regions normalised to the
/// photo). The photos are all CC0 from Wikimedia Commons, credited on the
/// pack's own page in the app anyway.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models.dart';
import 'store.dart';

class ImmersionPack {
  const ImmersionPack(this.folder, {required this.id});

  /// The pack's folder under assets/packs/.
  final String folder;

  /// The collection id it installs as (pack.json says the same), so the
  /// shelf can tell whether it's there without reading the file.
  final String id;

  static const example = ImmersionPack('body', id: 'example-body');

  String get _base => 'assets/packs/$folder';

  Future<Map<String, dynamic>> _manifest(AssetBundle bundle) async =>
      jsonDecode(await bundle.loadString('$_base/pack.json'))
          as Map<String, dynamic>;

  /// Copies the photos into the library's storage and adds the collection,
  /// notes and credits included. Adding it again puts back a fresh copy.
  Future<Manga> install(Library lib, {AssetBundle? bundle}) async {
    bundle ??= rootBundle;
    final j = await _manifest(bundle);
    if (j['id'] != id) throw StateError('$folder/pack.json is not $id');
    const chapterId = 'pack';
    final pages = <String>[];
    final bubbles = <Bubble>[];
    final list = j['pages'] as List;
    for (var i = 0; i < list.length; i++) {
      final page = list[i] as Map<String, dynamic>;
      final file = page['file'] as String;
      final ext = file.split('.').last;
      final rel =
          'manga/$id/$chapterId/${(i + 1).toString().padLeft(3, '0')}.$ext';
      final bytes = await bundle.load('$_base/$file');
      final out = File('${lib.storage.root}/$rel');
      await out.parent.create(recursive: true);
      await out.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      pages.add(rel);
      final notes = page['bubbles'] as List;
      for (var k = 0; k < notes.length; k++) {
        final b = notes[k] as Map<String, dynamic>;
        final r = [for (final v in b['region'] as List) (v as num).toDouble()];
        final region = Rect.fromLTRB(r[0], r[1], r[2], r[3]);
        bubbles.add(
          Bubble(
            id: '$id-$i-$k',
            chapterId: chapterId,
            page: i,
            position: region.center,
            region: region,
            source: b['source'] as String,
            translation: b['translation'] as String,
          ),
        );
      }
    }
    final manga = Manga(
      id: id,
      title: j['title'] as String,
      chapters: [
        Chapter(id: chapterId, title: j['chapter'] as String, pages: pages),
      ],
      bubbles: bubbles,
      credits: [for (final c in j['credits'] as List) c as String],
    );
    lib.upsertManga(manga);
    return manga;
  }
}
