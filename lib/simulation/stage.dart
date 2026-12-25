/// The little stage the critters stand on: a floor in perspective, and each
/// critter drawn where its [Spot] puts it. Further back is higher up the
/// floor and smaller; nearer is drawn over further, so behind reads as
/// smaller and half hidden, in front as bigger and overlapping.
///
/// The critters are pictures rendered from the real 3D critter
/// (tool/render_sim_critters.mjs). This only places, scales and stacks
/// them, so a critter always moves as one piece.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'relations.dart';

/// The pictures for a critter: a breathing loop, and its first frame for
/// when animations are off.
String critterAsset(String id, {bool happy = false, bool still = false}) =>
    'assets/simulation/${id}_${happy ? 'happy' : 'idle'}.${still ? 'png' : 'webp'}';

/// Width over height of each rendered picture, so the layout knows a
/// critter's size before the image has loaded.
const critterAspect = {'ari': 198 / 343, 'maki': 262 / 334};

/// Turns stage spots into pixels for a stage of a given size.
class StageGeometry {
  StageGeometry(this.size);

  final Size size;

  double get _front => size.height * 0.95; // the floor's front edge
  double get _back => size.height * 0.5; // its back edge
  double get baseHeight => size.height * 0.46; // a critter at the front

  /// How big something at depth [z] is drawn: full size at the front.
  double scaleAt(double z) => 1 - 0.42 * z;

  double floorY(double z) => _front - z * (_front - _back);

  double xAt(double x, double z) =>
      size.width / 2 + x * size.width * 0.46 * scaleAt(z);

  double heightAt(double z) => baseHeight * scaleAt(z);

  /// The rectangle a critter's picture fills when standing at [s].
  Rect rectFor(String id, Spot s) {
    final h = heightAt(s.z);
    final w = h * (critterAspect[id] ?? 0.7);
    // Standing on someone sinks in a little, onto their head, not above it.
    final feet = floorY(s.z) - s.y * h * 0.88;
    return Rect.fromLTWH(xAt(s.x, s.z) - w / 2, feet - h, w, h);
  }
}

class SimStage extends StatelessWidget {
  const SimStage({
    super.key,
    required this.spots,
    this.happy = const {},
  });

  /// Where everyone stands, by critter id.
  final Map<String, Spot> spots;

  /// Who is cheering (a right answer).
  final Set<String> happy;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return LayoutBuilder(
      builder: (context, box) {
        final geo = StageGeometry(box.biggest);
        // Back to front; someone standing on someone else always on top.
        final order = spots.entries.toList()
          ..sort((a, b) {
            if ((a.value.y > 0.3) != (b.value.y > 0.3)) {
              return a.value.y > 0.3 ? 1 : -1;
            }
            return b.value.z.compareTo(a.value.z);
          });
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _FloorPainter(geo, spots)),
            ),
            for (final e in order)
              Positioned.fromRect(
                key: ValueKey(e.key),
                rect: geo.rectFor(e.key, e.value),
                child: Image.asset(
                  critterAsset(
                    e.key,
                    happy: happy.contains(e.key),
                    still: still,
                  ),
                  key: ValueKey('${e.key}-${happy.contains(e.key)}'),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _FloorPainter extends CustomPainter {
  _FloorPainter(this.geo, this.spots);

  final StageGeometry geo;
  final Map<String, Spot> spots;

  @override
  void paint(Canvas canvas, Size size) {
    final f = geo.floorY(0), b = geo.floorY(1);
    final floor = Path()
      ..moveTo(geo.xAt(-1.1, 1), b)
      ..lineTo(geo.xAt(1.1, 1), b)
      ..lineTo(geo.xAt(1.1, 0), f)
      ..lineTo(geo.xAt(-1.1, 0), f)
      ..close();
    canvas.drawPath(
      floor,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [C.surface.withValues(alpha: 0.6), C.elevated],
        ).createShader(Rect.fromLTRB(0, b, size.width, f)),
    );
    // A blueprint grid on the floor, in perspective, so depth reads.
    final line = Paint()
      ..color = C.lime.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (var i = 0; i <= 6; i++) {
      final z = i / 6;
      canvas.drawLine(
        Offset(geo.xAt(-1.1, z), geo.floorY(z)),
        Offset(geo.xAt(1.1, z), geo.floorY(z)),
        line,
      );
    }
    for (var i = -5; i <= 5; i++) {
      final x = i * 0.22;
      canvas.drawLine(
        Offset(geo.xAt(x, 0), f),
        Offset(geo.xAt(x, 1), b),
        line,
      );
    }
    // A shadow under each critter on the floor; none for one standing on
    // someone (the one beneath already has its own).
    for (final e in spots.entries) {
      if (e.value.y > 0.3) continue;
      final r = geo.rectFor(e.key, Spot(e.value.x, e.value.z));
      final w = r.width * 0.9, h = max(4.0, r.width * 0.18);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(r.center.dx, geo.floorY(e.value.z) - h * 0.15),
          width: w,
          height: h,
        ),
        Paint()..color = Colors.black.withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_FloorPainter old) => true;
}
