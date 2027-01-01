/// The pieces every screen shares: the grid ground, the manabee header,
/// covers, pills, progress bars, buttons, and the four-column word row.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../models.dart';
import '../services/dictionary.dart';
import '../services/store.dart';
import '../theme.dart';
import 'critter.dart';

/// The library and dictionary, reachable from any widget below the app.
class AppScope extends InheritedNotifier<Library> {
  const AppScope({
    super.key,
    required Library library,
    required this.dictionary,
    required super.child,
  }) : super(notifier: library);

  final Dictionary dictionary;

  static AppScope _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  /// Rebuilds the caller whenever the library changes.
  static Library library(BuildContext context) => _of(context).notifier!;

  /// Without subscribing — for event handlers.
  static Library read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static Dictionary dictionaryOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.dictionary;
}

class GridPainter extends CustomPainter {
  const GridPainter({this.spacing = 16});

  final double spacing;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = C.grid
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(GridPainter old) => old.spacing != spacing;
}

/// An opaque screen on the grid ground. Opaque, not transparent over a
/// shared grid: route transitions would otherwise show both screens at once.
class GridScaffold extends StatelessWidget {
  const GridScaffold({
    super.key,
    required this.body,
    this.header = true,
    this.floatingActionButton,
    this.onBack,
  });

  final Widget body;
  final bool header;
  final Widget? floatingActionButton;

  /// Shows a back arrow in the header when set.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      floatingActionButton: floatingActionButton,
      body: CustomPaint(
        painter: const GridPainter(),
        // The bottom too: with three-button navigation the last button on a
        // full-screen page would sit under the system's. Inside the shell
        // the tab bar already takes that space, so nothing moves there.
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (header) ManabeeHeader(onBack: onBack),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class ManabeeHeader extends StatelessWidget {
  const ManabeeHeader({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded, color: C.text),
            )
          else
            const SizedBox(width: 8),
          // The pinned 3D critter, cut from the launcher icon's render
          // (stagfoo-design tool/shelf-icons.mjs, BG=none).
          Image.asset(
            'assets/critter/header.png',
            height: 36,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 8),
          Text('manabee', style: T.headlineMd.copyWith(fontSize: 22)),
          const Spacer(),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.of(
              context,
              rootNavigator: true,
            ).pushNamed('/settings'),
            icon: const Icon(Icons.settings_outlined, color: C.text, size: 28),
          ),
        ],
      ),
    );
  }
}

/// A page or cover image from the library, by relative path.
class LibraryImage extends StatelessWidget {
  const LibraryImage(
    this.relativePath, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.cacheWidth,
  });

  final String? relativePath;
  final BoxFit fit;
  final Alignment alignment;

  /// Decode width in physical pixels; set for thumbnails so a grid of
  /// covers doesn't hold a dozen full-resolution pages in memory.
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final rel = relativePath;
    if (rel == null) return const _MissingImage();
    final lib = AppScope.read(context);
    return Image.file(
      File(lib.resolve(rel)),
      fit: fit,
      alignment: alignment,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const _MissingImage(),
    );
  }
}

class _MissingImage extends StatelessWidget {
  const _MissingImage();

  @override
  Widget build(BuildContext context) => Container(
    color: C.elevated,
    alignment: Alignment.center,
    child: const Icon(Icons.image_not_supported_outlined, color: C.inactive),
  );
}

class Cover extends StatelessWidget {
  const Cover(this.manga, {super.key, this.radius = 16, this.badge});

  final Manga manga;
  final double radius;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (manga.commonplace)
            NotebookCover(title: manga.title)
          else
            LibraryImage(manga.coverOrFirstPage, cacheWidth: 600),
          if (badge != null) Positioned(right: 8, bottom: 8, child: badge!),
        ],
      ),
    );
  }
}

/// The lime "50 💬" pill.
class CountPill extends StatelessWidget {
  const CountPill(this.count, {super.key, this.light = false});

  final int count;

  /// White instead of lime, as on the Bubbles title row.
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: light ? Colors.white : C.lime,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$count', style: T.pill.copyWith(color: C.onLime)),
          const SizedBox(width: 6),
          const Icon(
            Icons.chat_bubble_outline_rounded,
            size: 16,
            color: C.onLime,
          ),
        ],
      ),
    );
  }
}

/// The two-stage bar: lime for done, white for the rest.
class ProgressBar extends StatelessWidget {
  const ProgressBar(
    this.value, {
    super.key,
    this.color = C.lime,
    this.rest = Colors.white,
  });

  final double value;
  final Color color;
  final Color rest;

  @override
  Widget build(BuildContext context) {
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 4.0;
        final doneW = (box.maxWidth - gap) * v;
        return SizedBox(
          height: 4,
          child: Row(
            children: [
              if (v > 0)
                Container(
                  width: doneW,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              if (v > 0 && v < 1) const SizedBox(width: gap),
              if (v < 1)
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: rest,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class LimeButton extends StatelessWidget {
  const LimeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: C.lime,
        foregroundColor: C.onLime,
        disabledBackgroundColor: C.lime.withValues(alpha: 0.4),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: T.pill.copyWith(fontSize: 15),
      ),
      child: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: C.onLime,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
  }
}

class GhostButton extends StatelessWidget {
  const GhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: C.surface,
        foregroundColor: C.text,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: C.ghostBorder, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: T.pill.copyWith(fontSize: 15),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

/// ENGLISH | ROMAJI | FURIGANA | KANJI, as four connected blocks.
class WordRow extends StatelessWidget {
  const WordRow(
    this.entry, {
    super.key,
    this.color = C.lime,
    this.onTap,
    this.trailing,
  });

  final Entry entry;
  final Color color;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Dark text on the light colours (lime, mint), white on violet.
    final onColor = color == C.lime || color == C.mint ? C.onLime : C.text;
    final labelColor = onColor.withValues(alpha: 0.55);
    Widget cell(
      String label,
      String value, {
      bool jp = false,
      String below = '',
    }) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
          border: const Border(
            bottom: BorderSide(color: Color(0x4D000000), width: 2),
          ),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: T.monoSm.copyWith(color: labelColor, fontSize: 9),
            ),
            const SizedBox(height: 8),
            Text(
              value.isEmpty ? '-' : value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style:
                  (jp
                          ? T.jp.copyWith(fontSize: 17)
                          : T.monoBold.copyWith(fontSize: 13))
                      .copyWith(
                        color: onColor,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
            ),
            if (below.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  below,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 8,
                    letterSpacing: 1,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cell(
                'ENGLISH',
                entry.senses.isEmpty ? '' : entry.senses.first.glosses.first,
                // How often it's said, so the everyday word stands out
                // among a search's results.
                below:
                    '${'●' * entry.spokenDots}${'○' * (5 - entry.spokenDots)}',
              ),
              cell('ROMAJI', entry.romaji),
              cell('FURIGANA', entry.reading, jp: true),
              cell('KANJI', entry.hasKanji ? entry.word : '', jp: true),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// A centred message with the critter: empty lists, finished games, problems.
/// Scrolls when the screen is too short for it.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.critter = CritterState.empty,
    required this.title,
    this.body,
    this.action,
  });

  final CritterState critter;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Critter(critter),
            const SizedBox(height: 16),
            Text(title, style: T.headlineMd, textAlign: TextAlign.center),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body!,
                style: T.bodyMd.copyWith(color: C.textDim),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A text-entry dialog. Returns null on cancel.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  String action = 'Save',
  int maxLines = 1,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: maxLines,
        minLines: 1,
        style: T.jp,
        decoration: InputDecoration(
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: C.ghostBorder, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: C.lime, width: 1.5),
          ),
        ),
        onSubmitted: maxLines == 1 ? (v) => Navigator.pop(context, v) : null,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: C.textDim)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(action),
        ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String body, {
  String action = 'Delete',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel', style: TextStyle(color: C.textDim)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action, style: const TextStyle(color: C.danger)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// A commonplace book's cover: a notebook with its name on it, since there
/// are no pages to show.
class NotebookCover extends StatelessWidget {
  const NotebookCover({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8B63FF), C.violet, Color(0xFF5A35D6)],
        ),
      ),
      child: Stack(
        children: [
          // The binding.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 14,
            child: Container(color: const Color(0x33000000)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 22, 14, 56),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('📒', style: TextStyle(fontSize: 32)),
                const SizedBox(height: 10),
                Text(
                  'COMMONPLACE',
                  style: T.monoSm.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: T.headlineMd.copyWith(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks which book to put words in: any book but [exclude], or a new
/// commonplace book. Returns its id, or null if cancelled.
Future<String?> pickBook(BuildContext context, {String? exclude}) async {
  final lib = AppScope.read(context);
  const newBook = '\u0000new';
  final books = [
    for (final m in lib.recent)
      if (m.id != exclude) m,
  ];
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheet).size.height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                'Move to',
                style: T.headlineMd.copyWith(fontSize: 20),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded, color: C.lime),
              title: const Text('New word list…'),
              onTap: () => Navigator.pop(sheet, newBook),
            ),
            for (final m in books)
              ListTile(
                leading: Text(
                  m.commonplace ? '📒' : '📖',
                  style: const TextStyle(fontSize: 20),
                ),
                title: Text(m.title),
                subtitle: Text(
                  '${lib.wordsFor(m.id).length} words',
                  style: T.bodyMd.copyWith(color: C.textDim, fontSize: 12),
                ),
                onTap: () => Navigator.pop(sheet, m.id),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice != newBook || !context.mounted) return choice;
  final title = await promptText(
    context,
    title: 'New word list',
    hint: 'Days of the week, food, words from a song…',
    action: 'Create',
  );
  if (title == null || !context.mounted) return null;
  return lib
      .addCommonplaceBook(title.trim().isEmpty ? 'Word list' : title.trim())
      .id;
}

/// How often a word is said, as five dots — ●●●●○ — with its label.
class SpokenDots extends StatelessWidget {
  const SpokenDots(this.entry, {super.key, this.label = true});

  final Entry entry;

  /// Whether to say it in words as well ("common in speech").
  final bool label;

  @override
  Widget build(BuildContext context) {
    final n = entry.spokenDots;
    final colour = n >= 4 ? C.mint : (n >= 2 ? C.lime : C.textDim);
    return Tooltip(
      message: 'How often it comes up in everyday sentences',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${'●' * n}${'○' * (5 - n)}',
            style: TextStyle(color: colour, fontSize: 11, letterSpacing: 1),
          ),
          if (label) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                entry.spokenLabel,
                overflow: TextOverflow.ellipsis,
                style: T.monoSm.copyWith(color: colour, fontSize: 10),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
