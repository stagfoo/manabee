/// The live 3D scene the Simulation tab plays in (tk-155c): a three.js page
/// bundled into the app (assets/simulation/scene.html, built by
/// tool/build_sim_scene.mjs) in a WebView. Ari-kun and Maki-chan are live 3D
/// critters there, walking, hopping and cheering on a little stage.
///
/// Dart decides where everyone stands (relations.dart); the scene only shows
/// it. [SimSceneController.place] sends the spots, and the scene says
/// "moved" once everyone has got there.
///
/// Everything about the WebView stays in this file, so the rest of the tab
/// never sees it.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme.dart';
import 'relations.dart';

/// Talks to the scene. Calls made before it has loaded wait for it.
class SimSceneController {
  // The scene's WebView once [SimScene] has made it; null there when there's
  // no WebView at all (tests).
  final _attached = Completer<WebViewController?>();
  final _ready = Completer<void>();
  final _moved = StreamController<void>.broadcast();

  /// Fires each time everyone has finished moving.
  Stream<void> get moved => _moved.stream;

  bool get isReady => _ready.isCompleted;

  /// Puts everyone at [spots]: walking there, or straight there if [instant].
  Future<void> place(Map<String, Spot> spots, {bool instant = false}) async {
    final json = jsonEncode({
      for (final e in spots.entries)
        e.key: {'x': e.value.x, 'z': e.value.z, 'y': e.value.y},
    });
    await _run('sim.place($json, $instant)');
  }

  /// Everyone in [ids] cheers for a moment (a right answer).
  Future<void> cheer(Iterable<String> ids) =>
      _run('sim.cheer(${jsonEncode(ids.toList())})');

  /// Stops drawing while the tab or the app isn't on screen.
  Future<void> setActive(bool on) => _run('sim.setActive($on)');

  void _attach(WebViewController? web) {
    if (!_attached.isCompleted) _attached.complete(web);
  }

  Future<void> _run(String js) async {
    final web = await _attached.future;
    if (web == null) {
      // No WebView (tests): nothing to draw, everyone is there at once.
      if (js.startsWith('sim.place')) _moved.add(null);
      return;
    }
    await _ready.future;
    await web.runJavaScript(js);
  }

  void _message(String raw) {
    final Map<String, Object?> m;
    try {
      m = jsonDecode(raw) as Map<String, Object?>;
    } catch (_) {
      return;
    }
    switch (m['type']) {
      case 'ready':
        if (!_ready.isCompleted) _ready.complete();
      case 'moved':
        _moved.add(null);
      case 'error':
        debugPrint('sim scene: ${m['message']}');
    }
  }

  void dispose() => _moved.close();
}

class SimScene extends StatefulWidget {
  const SimScene({super.key, required this.controller});

  final SimSceneController controller;

  @override
  State<SimScene> createState() => _SimSceneState();
}

class _SimSceneState extends State<SimScene> {
  WebViewController? _web;
  bool _ready = false;
  String? _failed;

  @override
  void initState() {
    super.initState();
    // Tests have no WebView: the tab then plays without a picture.
    if (WebViewPlatform.instance == null) {
      _ready = true;
      widget.controller._attach(null);
      return;
    }
    final c = widget.controller;
    final web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF9FD7FF))
      ..addJavaScriptChannel(
        'SimBridge',
        onMessageReceived: (m) {
          c._message(m.message);
          if (!_ready && c.isReady && mounted) setState(() => _ready = true);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          // The scene is one bundled page; it never goes anywhere else.
          onNavigationRequest: (r) => r.url.startsWith('file:')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? true) {
              if (mounted) setState(() => _failed = e.description);
            }
          },
        ),
      )
      ..loadFlutterAsset('assets/simulation/scene.html');
    c._attach(web);
    _web = web;
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (web != null) WebViewWidget(controller: web),
          // Never blank while the 3D starts: Ari-kun waits with you.
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _ready ? 0 : 1,
              duration: const Duration(milliseconds: 350),
              child: _Loading(failed: _failed),
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({this.failed});

  final String? failed;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: C.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/simulation/ari_idle.webp', height: 120),
            const SizedBox(height: 12),
            Text(
              failed == null
                  ? 'Setting up the stage…'
                  : 'The 3D scene didn\'t start.',
              style: T.pill.copyWith(color: C.textDim),
            ),
            if (failed != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  failed!,
                  style: T.bodyMd.copyWith(color: C.inactive),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
