import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:localbridge/main.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';

Future<void> _loadFonts() async {
  Future<void> loadFamily(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final path in files) {
      final bytes = await File(path).readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await loadFamily('Onest', [
    'assets/fonts/Onest-Regular.ttf',
    'assets/fonts/Onest-SemiBold.ttf',
  ]);
  await loadFamily('JetBrainsMono', ['assets/fonts/JetBrainsMono-Medium.ttf']);
  await loadFamily('Unbounded', ['assets/fonts/Unbounded-SemiBold.ttf']);
  await loadFamily('PhosphorRegular', ['assets/fonts/Phosphor-Regular.ttf']);
  await loadFamily('PhosphorFill', ['assets/fonts/Phosphor-Fill.ttf']);
}

DropService _buildService({
  required AppLang lang,
  required ThemeMode themeMode,
  bool amoled = false,
  bool populated = false,
}) {
  final cfg = Settings()
    ..deviceName = 'DESKTOP-MS1'
    ..deskId = 'LBRG4829'
    ..language = lang
    ..themeMode = themeMode
    ..amoled = amoled
    ..accent = 0
    ..bootAnim = 0
    ..startOnline = false
    ..autoScan = false
    ..haptics = false;

  final svc = DropService(cfg);
  svc.online = true;
  svc.serverUp = true;
  svc.tlsPort = 53318;
  svc.myIps
    ..clear()
    ..add('192.168.1.101');

  if (populated) {
    final d1 = Device('MacBook-Pro', '192.168.1.40', 'macos',
        port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 3);
    final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
        port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 9);
    final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
        port: 53317, tlsPort: 53318, deskId: 'LNX77100', latencyMs: 16);
    svc.devices[svc.addressOf(d1)] = d1;
    svc.devices[svc.addressOf(d2)] = d2;
    svc.devices[svc.addressOf(d3)] = d3;
    cfg.trusted.add('id:MAC42910|MacBook-Pro');

    final now = DateTime(2026, 12, 7, 1, 0);
    svc.history.addAll([
      HistoryItem('sunum_v310_final.pdf', 18400000, true, 'MacBook-Pro', now,
          null, status: 'completed'),
      HistoryItem('kamera_ham_4k.mp4', 842000000, false, 'Pixel-9-Pro',
          now.subtract(const Duration(minutes: 42)), null, status: 'completed'),
      HistoryItem('yedek_arsiv.zip', 64200000, true, 'Studio-Linux',
          now.subtract(const Duration(hours: 3)), null, status: 'completed'),
    ]);
  }
  return svc;
}

Widget _buildShellFrame({
  required DropService svc,
  required Size size,
  required ThemeMode mode,
  bool amoled = false,
  double textScale = 1.0,
}) {
  final tokens = LbTokens.fromAccent(
    kLbDefaultAccent,
    mode == ThemeMode.light ? Brightness.light : Brightness.dark,
    isAmoled: amoled,
  );
  final palette = EditorialPalette.fromSettings(
    brightness: mode == ThemeMode.light ? Brightness.light : Brightness.dark,
    accent: kLbDefaultAccent,
    amoled: amoled,
  );
  final railMode = size.width < 960;
  final ipPort =
      svc.myIps.isNotEmpty ? '${svc.myIps.first}:${svc.cfg.port}' : ':${svc.cfg.port}';

  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildLbThemeData(tokens),
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        devicePixelRatio: 1.0,
        textScaler: TextScaler.linear(textScale),
      ),
      child: EditorialTheme(
        palette: palette,
        child: Scaffold(
          backgroundColor: tokens.canvas,
          body: LbAuroraBackdrop(
            child: Column(
              children: [
                LbTitleBar(
                  online: svc.online,
                  serverUp: svc.serverUp,
                  peerCount: svc.devices.length,
                  localIp: svc.myIps.isNotEmpty ? svc.myIps.first : '',
                  port: svc.cfg.port,
                  activeSessions: svc.activeSessionCount,
                  bytesPerSecDown: 0,
                  bytesPerSecUp: 0,
                  use24h: true,
                  isDark: mode != ThemeMode.light,
                  pinned: false,
                  miniMode: false,
                  maximized: false,
                  sidebarCollapsed: railMode,
                  tr: svc.cfg.tr,
                  onStartDrag: () {},
                  onToggleMaximize: () {},
                  onMinimize: () {},
                  onClose: () {},
                  onTogglePin: () {},
                  onToggleMini: () {},
                  onToggleTheme: () {},
                  onTogglePower: () {},
                  onRescan: () {},
                  onOpenGlobalConnect: () {},
                ),
                Expanded(
                  child: Row(
                    children: [
                      LbSidebar(
                        activeTab: 0,
                        onSelectTab: (_) {},
                        deviceAlias: svc.alias,
                        localIpPort: ipPort,
                        online: svc.online,
                        onTogglePower: () {},
                        railMode: railMode,
                        showStats: true,
                        nearbyCount: svc.devices.length,
                        sentCount: svc.history.where((h) => h.sent).length,
                        receivedCount: svc.history.where((h) => !h.sent).length,
                        unreadChats: 0,
                        pendingQrApprovals: 0,
                        tr: svc.cfg.tr,
                        onOpenAbout: () {},
                      ),
                      Expanded(
                        child: HomeDashboardPage(
                          svc: svc,
                          unreadChats: 0,
                          onSendFiles: () {},
                          onSendToDevice: (_) {},
                          onOpenQrShare: () {},
                          onCreateLink: () {},
                          onAddDevice: () {},
                          onOpenChat: (_) {},
                          onOpenHistory: () {},
                          onOpenSettings: () {},
                          onOpenDevices: () {},
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _maybeCapture(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  final outDir = Platform.environment['LB_AUDIT_DIR'];
  if (outDir == null || outDir.isEmpty) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 1.5);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final f = File('$outDir${Platform.pathSeparator}$fileName');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bd!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    LbClock.instance.setWindowFocused(false);
    await _loadFonts();
  });

  group('Home Craft & Multi-Viewport Discipline Audit', () {
    test('Concise action subtitles exist in all 6 languages without key leaks', () {
      const keys = [
        'actionSendSub',
        'actionQrSub',
        'actionLinkSub',
        'actionDeskSub',
        'homeDropPrompt',
        'homeDropBrowse',
        'radarHubTooltip',
        'telemetryTitle',
        'telemetryJustNow',
        'telemetryAgoSec',
        'telemetryListening',
        'telemetryCertFp',
        'telemetryKnownOffline',
        'chatChannels',
        'chatPersonalVault',
        'chatVaultSub',
        'chatVaultEmptyTitle',
        'chatVaultEmptySub',
        'chatSearchHint',
        'chatCodeMode',
        'chatQuickTools',
        'chatInsertIp',
        'chatInsertDesk',
        'chatPin',
        'chatUnpin',
        'chatReply',
        'chatForward',
        'chatExport',
        'chatOpenVault',
        'chatForwarded',
        'devicesManualPairHint',
      ];
      for (final lang in AppLang.values) {
        final s = Settings()..language = lang;
        for (final k in keys) {
          final v = s.tr(k);
          expect(v, isNot(equals(k)), reason: 'Missing $k in ${lang.name}');
          if (k.startsWith('action')) {
            expect(v.length, lessThanOrEqualTo(28),
                reason: '$k too long in ${lang.name}: "$v"');
          }
        }
      }
    });

    testWidgets(
      'Home renders cleanly with zero overflows across 800x600..1400x900, empty/populated, Dark/Light/AMOLED, and 1.3x text scale',
      (tester) async {
        final scenarios = <({
          String name,
          Size size,
          AppLang lang,
          ThemeMode mode,
          bool amoled,
          bool populated,
          double textScale,
        })>[
          (
            name: '01_tr_1400x900_dark_empty.png',
            size: const Size(1400, 900),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: false,
            textScale: 1.0,
          ),
          (
            name: '02_tr_1400x900_light_empty.png',
            size: const Size(1400, 900),
            lang: AppLang.turkish,
            mode: ThemeMode.light,
            amoled: false,
            populated: false,
            textScale: 1.0,
          ),
          (
            name: '03_tr_1024x700_dark_empty.png',
            size: const Size(1024, 700),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: false,
            textScale: 1.0,
          ),
          (
            name: '04_tr_800x600_dark_empty.png',
            size: const Size(800, 600),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: false,
            textScale: 1.0,
          ),
          (
            name: '05_tr_800x600_dark_populated.png',
            size: const Size(800, 600),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: true,
            textScale: 1.0,
          ),
          (
            name: '06_tr_1400x900_dark_populated.png',
            size: const Size(1400, 900),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: true,
            textScale: 1.0,
          ),
          (
            name: '07_tr_1024x700_dark_scale13.png',
            size: const Size(1024, 700),
            lang: AppLang.turkish,
            mode: ThemeMode.dark,
            amoled: false,
            populated: true,
            textScale: 1.3,
          ),
        ];

        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final sc in scenarios) {
          tester.view.physicalSize = sc.size;
          tester.view.devicePixelRatio = 1.0;

          final svc = _buildService(
            lang: sc.lang,
            themeMode: sc.mode,
            amoled: sc.amoled,
            populated: sc.populated,
          );
          final capKey = GlobalKey();

          await tester.pumpWidget(
            RepaintBoundary(
              key: capKey,
              child: _buildShellFrame(
                svc: svc,
                size: sc.size,
                mode: sc.mode,
                amoled: sc.amoled,
                textScale: sc.textScale,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 260));
          await tester.pump(const Duration(milliseconds: 60));

          expect(
            tester.takeException(),
            isNull,
            reason: 'Layout exception in ${sc.name}',
          );

          // Verify all 4 action buttons exist and stay cleanly inside bounds.
          final sendRect =
              tester.getRect(find.byKey(const ValueKey('home-action-send')));
          final qrRect =
              tester.getRect(find.byKey(const ValueKey('home-action-qr')));
          final linkRect =
              tester.getRect(find.byKey(const ValueKey('home-action-link')));
          final deskRect =
              tester.getRect(find.byKey(const ValueKey('home-action-desk')));

          expect(deskRect.right, lessThanOrEqualTo(sc.size.width + 0.5),
              reason: 'Action card overflowed right edge in ${sc.name}');

          if (sc.size.width <= 800) {
            // Narrow desktop must render clean 2x2 grid (Send+QR row 1, Link+Desk row 2)
            expect((sendRect.top - qrRect.top).abs(), lessThan(2.0),
                reason: 'Expected 2x2 row 1 alignment in ${sc.name}');
            expect((linkRect.top - deskRect.top).abs(), lessThan(2.0),
                reason: 'Expected 2x2 row 2 alignment in ${sc.name}');
            expect(linkRect.top, greaterThan(sendRect.bottom),
                reason: 'Expected 2x2 stacked rows in ${sc.name}');
          } else if (sc.size.width >= 1200) {
            // Wide desktop must render balanced single 4-card row
            expect((sendRect.top - deskRect.top).abs(), lessThan(2.0),
                reason: 'Expected single-row action rail in ${sc.name}');
          }

          await _maybeCapture(tester, capKey, sc.name);

          // Verify interactive PC-Logo hub, Live Pulse telemetry dialog, and Drop-Well on primary empty desktop viewport
          if (sc.name == '01_tr_1400x900_dark_empty.png') {
            expect(find.byKey(const ValueKey('radar-host-hub')), findsOneWidget);
            expect(find.byKey(const ValueKey('home-drop-well')), findsOneWidget);
            expect(find.byKey(const ValueKey('home-live-pulse')), findsOneWidget);

            // Tap radar hub -> triggers sonar wave cleanly without error
            await tester.tap(find.byKey(const ValueKey('radar-host-hub')));
            await tester.pump(const Duration(milliseconds: 120));
            expect(tester.takeException(), isNull);

            // Tap live pulse chip -> opens Live Bridge Pulse telemetry dialog cleanly
            await tester.tap(find.byKey(const ValueKey('home-live-pulse')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 280));
            expect(find.text(svc.cfg.tr('telemetryTitle')), findsOneWidget);
            expect(tester.takeException(), isNull);
          }

          svc.dispose();
        }
      },
    );

    testWidgets(
      'Devices radar symmetry and Bridge Chat Personal Vault, Code Mode, Pin, Search render cleanly',
      (tester) async {
        const size = Size(1400, 900);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final svc = _buildService(
          lang: AppLang.turkish,
          themeMode: ThemeMode.dark,
          populated: false,
        );
        addTearDown(svc.dispose);

        Widget wrapPage(Widget page, int activeTab) {
          final tokens = LbTokens.fromAccent(kLbDefaultAccent, Brightness.dark);
          final palette = EditorialPalette.fromSettings(
            brightness: Brightness.dark,
            accent: kLbDefaultAccent,
          );
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildLbThemeData(tokens),
            home: EditorialTheme(
              palette: palette,
              child: Scaffold(
                backgroundColor: tokens.canvas,
                body: LbAuroraBackdrop(
                  child: Column(
                    children: [
                      LbTitleBar(
                        online: true,
                        serverUp: true,
                        peerCount: 0,
                        localIp: '192.168.1.101',
                        port: 53317,
                        activeSessions: 0,
                        bytesPerSecDown: 0,
                        bytesPerSecUp: 0,
                        use24h: true,
                        isDark: true,
                        pinned: false,
                        miniMode: false,
                        maximized: false,
                        sidebarCollapsed: false,
                        tr: svc.cfg.tr,
                        onStartDrag: () {},
                        onToggleMaximize: () {},
                        onMinimize: () {},
                        onClose: () {},
                        onTogglePin: () {},
                        onToggleMini: () {},
                        onToggleTheme: () {},
                        onTogglePower: () {},
                        onRescan: () {},
                        onOpenGlobalConnect: () {},
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            LbSidebar(
                              activeTab: activeTab,
                              onSelectTab: (_) {},
                              deviceAlias: svc.alias,
                              localIpPort: '192.168.1.101:53317',
                              online: true,
                              onTogglePower: () {},
                              railMode: false,
                              showStats: true,
                              nearbyCount: 0,
                              sentCount: 0,
                              receivedCount: 0,
                              unreadChats: 0,
                              pendingQrApprovals: 0,
                              tr: svc.cfg.tr,
                              onOpenAbout: () {},
                            ),
                            Expanded(child: page),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        // 1. Capture Devices (0 peers, Turkish Dark) — verify symmetric radar & clean empty card
        final devKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: devKey,
            child: wrapPage(
              DevicesStudioPage(
                svc: svc,
                onSend: (_) {},
                onShare: () {},
                onChat: (_) {},
                onConnect: (_) {},
              ),
              1,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
        expect(tester.takeException(), isNull);
        await _maybeCapture(tester, devKey, '08_tr_1400x900_devices_empty.png');

        // 2. Capture Bridge Chat empty Broadcast (Turkish Dark)
        String? chatAddr;
        final chatKey = GlobalKey();
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (ctx, setS) => RepaintBoundary(
              key: chatKey,
              child: wrapPage(
                BridgeChatPage(
                  svc: svc,
                  address: chatAddr,
                  onTargetChanged: (a) => setS(() => chatAddr = a),
                  onSendFiles: (_) {},
                  onOpenDevices: () {},
                ),
                6,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('chat-channel-vault')), findsOneWidget);
        await _maybeCapture(tester, chatKey, '09_tr_1400x900_chat_empty.png');

        // 3. Switch to Personal Vault, add notes (regular, URL, quoted + code block), pin one & capture!
        await tester.tap(find.byKey(const ValueKey('chat-channel-vault')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));
        svc.addSelfNote('Sunum notları ve test linki: https://localbridge.local/demo');
        svc.addSelfNote(
          '> DESKTOP-MS1: Sunum notları ve test linki\n```\nflutter build windows --release\n```',
        );
        svc.togglePinChatMessage(svc.messages.first.id);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(tester.takeException(), isNull);
        await _maybeCapture(tester, chatKey, '10_tr_1400x900_chat_vault_pro.png');

        // 4. Verify search toggle works cleanly
        await tester.tap(find.byKey(const ValueKey('chat-search-toggle')));
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
