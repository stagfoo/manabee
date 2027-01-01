/// Manabee's mascot, moving, on the screens where there is nothing else to
/// see: empty lists, finished decks, problems and long waits (tk-03b0).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'critter_clips.dart';

/// What the critter is doing.
enum CritterState {
  /// Sitting: nothing here yet.
  empty,

  /// Dancing: finished something.
  happy,

  /// Fallen over: it didn't work.
  error,

  /// Jumping jacks: still working.
  loading,
}

/// The pinned 3D critter playing [state]'s move.
///
/// The pictures are the design page's own critter, rendered frame by frame by
/// tool/state_critters.mjs. [size] is the standing critter's height; the room
/// the move needs hangs over the edges. With animations off it holds still.
class Critter extends StatelessWidget {
  const Critter(this.state, {super.key, this.size = 110});

  final CritterState state;
  final double size;

  @override
  Widget build(BuildContext context) {
    final clip = critterClips[state.name]!;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final k = size / clip.rest.height;
    return ExcludeSemantics(
      child: SizedBox(
        width: clip.rest.width * k,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: -clip.rest.left * k,
              top: -clip.rest.top * k,
              width: clip.width * k,
              height: clip.height * k,
              child: Image.asset(
                still ? clip.still : clip.asset,
                fit: BoxFit.fill,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A wait. Nothing shows for the first second, so a quick load doesn't flash
/// the critter; after that it does its exercises over [label].
class CritterLoading extends StatefulWidget {
  const CritterLoading({
    super.key,
    this.label = 'Loading…',
    this.delay = const Duration(seconds: 1),
  });

  final String label;
  final Duration delay;

  @override
  State<CritterLoading> createState() => _CritterLoadingState();
}

class _CritterLoadingState extends State<CritterLoading> {
  Timer? _timer;
  late bool _show = widget.delay == Duration.zero;

  @override
  void initState() {
    super.initState();
    if (!_show) {
      _timer = Timer(widget.delay, () {
        if (mounted) setState(() => _show = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Critter(CritterState.loading),
          const SizedBox(height: 16),
          Text(
            widget.label,
            textAlign: TextAlign.center,
            style: T.bodyMd,
          ),
        ],
      ),
    );
  }
}
