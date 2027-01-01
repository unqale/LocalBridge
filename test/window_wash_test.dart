import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/theme/studio.dart';
import 'package:localbridge/ui/foundation/lb_tokens.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';
import 'package:localbridge/ui/shell/lb_status_bar.dart';

void noop() {}
String label(String _) => 'Test';

Widget shell() => Column(
  children: [
    const LbTitleBar(
      online: false,
      serverUp: false,
      peerCount: 0,
      localIp: '',
      port: 53317,
      activeSessions: 0,
      bytesPerSecDown: 0,
      bytesPerSecUp: 0,
      use24h: true,
      isDark: true,
      pinned: false,
      miniMode: false,
      maximized: true,
      sidebarCollapsed: false,
      tr: label,
      onStartDrag: noop,
      onToggleMaximize: noop,
      onMinimize: noop,
      onClose: noop,
      onTogglePin: noop,
      onToggleMini: noop,
      onToggleTheme: noop,
      onTogglePower: noop,
      onRescan: noop,
      onOpenGlobalConnect: noop,
    ),
    Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LbSidebar(
            activeTab: 0,
            onSelectTab: (_) {},
            deviceAlias: '',
            localIpPort: '',
            online: false,
            onTogglePower: noop,
            railMode: false,
            showStats: false,
            nearbyCount: 0,
            sentCount: 0,
            receivedCount: 0,
            unreadChats: 0,
            pendingQrApprovals: 0,
            tr: label,
            onOpenAbout: noop,
          ),
        ],
      ),
    ),
    const LbStatusBar(
      online: false,
      serverUp: false,
      ramText: '',
      downText: '',
      upText: '',
      port: 53317,
      version: '',
      liteMode: false,
      protectedMode: false,
      onToggleLiteMode: noop,
      onOpenSecuritySettings: noop,
      tr: label,
    ),
  ],
);

Future<ByteData> pixels(RenderRepaintBoundary boundary) async {
  final image = await boundary.toImage();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return bytes!;
}

void main() {
  testWidgets('All 24 window backgrounds continue behind desktop chrome', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    await tester.runAsync(StudioBackground.prepare);
    expect(StudioBackground.effectsReady, isTrue);
    const key = ValueKey('window');
    for (final v in Studio.values) {
      final t = v.apply(
        LbTokens.fromAccent(
          v.accent,
          v.light ? Brightness.light : Brightness.dark,
        ),
        90,
      );
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: buildLbThemeData(t),
          home: Scaffold(
            body: RepaintBoundary(
              key: key,
              child: LbAuroraBackdrop(
                studio: v,
                showAurora: false,
                child: shell(),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final window = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final wash = tester.renderObject<RenderRepaintBoundary>(
        find
            .descendant(
              of: find.byType(StudioBackground),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      expect(wash.size, window.size);
      await tester.runAsync(() async {
        final actual = await pixels(window);
        final expected = await pixels(wash);
        for (final (x, y) in [
          (480, 10),
          (730, 25),
          (3, 600),
          (155, 640),
          (720, 885),
          (1438, 540),
          (900, 450),
        ]) {
          final index = (1440 * y + x) * 4;
          expect(
            actual.getUint32(index),
            expected.getUint32(index),
            reason: '${v.label} at $x,$y',
          );
        }
      });
      expect(tester.takeException(), isNull, reason: v.label);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
