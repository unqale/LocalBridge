import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/kit/span_progress.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';

bool _rev3FontsLoaded = false;

Future<void> _loadRev3Fonts() async {
  if (_rev3FontsLoaded) return;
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
  _rev3FontsLoaded = true;
}

DropService _makeService({
  bool populated = true,
  ThemeMode themeMode = ThemeMode.dark,
  bool amoled = false,
}) {
  final cfg = Settings()
    ..deviceName = 'Studio-Desk'
    ..deskId = 'SPAN4200'
    ..language = AppLang.english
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
  svc.myIps
    ..clear()
    ..add('192.168.1.24');

  if (populated) {
    final d1 = Device('MacBook-Pro', '192.168.1.40', 'macos',
        port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 4);
    final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
        port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 11);
    final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
        port: 53317, deskId: 'LNX77100', latencyMs: 18);
    svc.devices[svc.addressOf(d1)] = d1;
    svc.devices[svc.addressOf(d2)] = d2;
    svc.devices[svc.addressOf(d3)] = d3;
    cfg.trusted.add('id:MAC42910|MacBook-Pro');

    final now = DateTime(2026, 6, 15, 14, 30);
    svc.history.addAll([
      HistoryItem('SilverBridge_Keynote_v310.pdf', 48200000, true, 'MacBook-Pro', now, null,
          status: 'completed'),
      HistoryItem('studio_capture_4k_master.mp4', 1240000000, false, 'Pixel-9-Pro',
          now.subtract(const Duration(hours: 2)), null,
          status: 'completed'),
      HistoryItem('release_archive_bundle.zip', 84500000, true, 'Studio-Linux',
          now.subtract(const Duration(days: 1)), null,
          status: 'failed', errorDetail: 'Peer closed connection'),
    ]);

    svc.share = ShareSession.native(
      token: 'rev30123456789abcdef0123456789ab',
      items: [
        QrShareItem(
            id: 'q1',
            name: 'brand_kit_v310.pdf',
            relativePath: 'brand_kit_v310.pdf',
            size: 12400000),
        QrShareItem(
            id: 'q2',
            name: 'hero_render_4k.png',
            relativePath: 'hero_render_4k.png',
            size: 8420000),
      ],
      mode: QrShareMode.private,
      pin: '739152',
      requireApproval: true,
    );
  }
  return svc;
}

Widget _wrapRev3(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  bool amoled = false,
  double textScale = 1.0,
  Color seed = kLbDefaultAccent,
}) {
  final b = mode == ThemeMode.light ? Brightness.light : Brightness.dark;
  final tokens = LbTokens.from(brightness: b, seedAccent: seed, isAmoled: amoled);
  final palette = EditorialPalette.fromSettings(brightness: b, accent: seed, amoled: amoled);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildLbThemeData(tokens),
    builder: (context, child) {
      final mq = MediaQuery.of(context);
      return MediaQuery(
        data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      );
    },
    home: EditorialTheme(
      palette: palette,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: child,
      ),
    ),
  );
}

Future<void> _captureBoundary(
  WidgetTester tester,
  GlobalKey key,
  String outPath,
) async {
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 1.0);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
    final f = File(outPath);
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await _loadRev3Fonts();
    Directory('screenshots_rev3').createSync(recursive: true);
  });

  group('Rev3 Multi-Viewport & Text-Scale Overflow Matrix', () {
    for (final width in const [360.0, 390.0, 720.0, 1000.0, 1400.0]) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('Home, Devices, Transfers, QR, History @ ${width.round()}px scale=$scale',
            (tester) async {
          final errors = <FlutterErrorDetails>[];
          final prevOnError = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details);

          tester.view.physicalSize = Size(width, width < 600 ? 844 : 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            FlutterError.onError = prevOnError;
            LbClock.instance.dispose();
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final svc = _makeService(populated: true);
          final staging = FileStagingController();
          addTearDown(() {
            staging.dispose();
            svc.dispose();
          });

          final pages = <Widget>[
            HomeDashboardPage(
              svc: svc,
              unreadChats: 1,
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
            DevicesStudioPage(
              svc: svc,
              onSend: (_) {},
              onShare: () {},
              onChat: (_) {},
              onConnect: (_) {},
            ),
            SharingHubPage(
              svc: svc,
              staging: staging,
              onStageAndSend: () {},
              onAddFiles: () {},
              onAddFolder: () {},
              onSendToDevice: (_) {},
              onOpenQrShare: () {},
              onQuickLinkShare: () {},
            ),
            GlobalTransferPage(
              svc: svc,
              staging: staging,
              onSend: (_) {},
              onShare: () {},
              onOpenGlobalConnect: () {},
              onOpenQrShare: () {},
            ),
            QrSharePage(svc: svc),
            HistoryPage(svc: svc),
          ];

          try {
            for (final page in pages) {
              await tester.pumpWidget(_wrapRev3(page, textScale: scale));
              await tester.pump(const Duration(milliseconds: 120));
            }
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            FlutterError.onError = prevOnError;
            LbClock.instance.dispose();
          }

          final overflowErrors = errors
              .where((e) => e.exceptionAsString().toLowerCase().contains('overflowed'))
              .toList();
          expect(
            overflowErrors,
            isEmpty,
            reason:
                'Overflow at ${width.round()}px scale=$scale: ${overflowErrors.map((e) => e.exceptionAsString()).join('\n')}',
          );
        });
      }
    }
  });

  group('Rev3 Visual Review Screenshots & Motion Contact Sheets', () {
    testWidgets('Capture full desktop (Dark/Light/AMOLED) & mobile 390px screens', (tester) async {
      Future<void> snapScreen(
        String name,
        Widget body, {
        Size size = const Size(1400, 860),
        ThemeMode mode = ThemeMode.dark,
        bool amoled = false,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        final key = GlobalKey();
        await tester.pumpWidget(
          _wrapRev3(
            RepaintBoundary(key: key, child: body),
            mode: mode,
            amoled: amoled,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 300));
        await _captureBoundary(tester, key, 'screenshots_rev3/$name');
      }

      addTearDown(() {
        LbClock.instance.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final svc = _makeService(populated: true);
      final staging = FileStagingController();
      addTearDown(() {
        staging.dispose();
        svc.dispose();
      });

      Widget framedShell(int tab, Widget page, {bool mobile = false}) {
        if (mobile) {
          return Column(
            children: [
              Expanded(child: LbSurveyBackdrop(child: page)),
              LbMobileDeckBar(
                activeTab: tab,
                onSelectTab: (_) {},
                onSendTap: () {},
                onOpenShareSheet: () {},
                onOpenMoreSheet: () {},
                unreadChats: 1,
                pendingApprovals: 0,
                tr: svc.cfg.tr,
              ),
            ],
          );
        }
        return Column(
          children: [
            LbTitleBar(
              online: true,
              serverUp: true,
              peerCount: 3,
              localIp: '192.168.1.24',
              port: 53317,
              activeSessions: 1,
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
                    activeTab: tab,
                    onSelectTab: (_) {},
                    deviceAlias: svc.alias,
                    localIpPort: '192.168.1.24:53317',
                    online: true,
                    onTogglePower: () {},
                    railMode: false,
                    showStats: true,
                    nearbyCount: 3,
                    sentCount: 2,
                    receivedCount: 1,
                    unreadChats: 1,
                    pendingQrApprovals: 0,
                    tr: svc.cfg.tr,
                    onOpenAbout: () {},
                  ),
                  Expanded(child: LbSurveyBackdrop(child: page)),
                ],
              ),
            ),
          ],
        );
      }

      final home = HomeDashboardPage(
        svc: svc,
        unreadChats: 1,
        onSendFiles: () {},
        onSendToDevice: (_) {},
        onOpenQrShare: () {},
        onCreateLink: () {},
        onAddDevice: () {},
        onOpenChat: (_) {},
        onOpenHistory: () {},
        onOpenSettings: () {},
        onOpenDevices: () {},
      );
      final devices = DevicesStudioPage(
        svc: svc,
        onSend: (_) {},
        onShare: () {},
        onChat: (_) {},
        onConnect: (_) {},
      );
      final transfers = GlobalTransferPage(
        svc: svc,
        staging: staging,
        onSend: (_) {},
        onShare: () {},
        onOpenGlobalConnect: () {},
        onOpenQrShare: () {},
      );

      await snapScreen('01_home_dark_1400.png', framedShell(0, home));
      await snapScreen('02_home_light_1400.png', framedShell(0, home), mode: ThemeMode.light);
      await snapScreen('03_home_amoled_1400.png', framedShell(0, home), amoled: true);
      await snapScreen('04_home_mobile_390.png', framedShell(0, home, mobile: true),
          size: const Size(390, 844));
      await snapScreen('05_devices_dark_1400.png', framedShell(1, devices));
      await snapScreen('06_transfers_dark_1400.png', framedShell(5, transfers));
      await snapScreen('07_qr_dark_1400.png', framedShell(3, QrSharePage(svc: svc)));
      await snapScreen('08_settings_dark_1400.png',
          framedShell(8, SettingsPage(settings: svc.cfg, svc: svc)));
    });

    testWidgets('Capture Motion Contact Sheet (M1, M3, M5, M9)', (tester) async {
      tester.view.physicalSize = const Size(1240, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        LbClock.instance.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      final tokens = LbTokens.from(brightness: Brightness.dark, seedAccent: kLbDefaultAccent);

      await tester.pumpWidget(
        _wrapRev3(
          RepaintBoundary(
            key: key,
            child: Container(
              color: tokens.canvas,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('LOCALBRIDGE REVIZYON 3 — MOTION CONTACT SHEET (t = 0.0 / 0.25 / 0.50 / 0.75 / 1.0)',
                      style: tokens.labelCaps.copyWith(color: tokens.accent)),
                  const SizedBox(height: 16),
                  // M1 Bridge Construction strip
                  LbPlate(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('M1 · GLASS SHIELD STARTUP HERO (LbStartupHero)', style: tokens.labelCaps),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            for (final p in const [0.15, 0.35, 0.55, 0.78, 1.0])
                              Column(
                                children: [
                                  SizedBox(
                                    width: 140,
                                    height: 140,
                                    child: ClipRect(
                                      child: LbStartupHero(
                                        value: p,
                                        initProgress: p,
                                        subtitle: p < 0.5 ? 'Binding :53317' : 'Ready',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('t=${p.toStringAsFixed(2)}', style: tokens.monoS),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // M5 Multi-Span Viaduct Progress states
                  LbPlate(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('M5 · MULTI-SPAN VIADUCT PROGRESS (Active · Interrupted · Completed)',
                            style: tokens.labelCaps),
                        const SizedBox(height: 12),
                        const SpanProgress(
                            progress: 0.64, size: SpanProgressSize.large, state: SpanProgressState.active),
                        const SizedBox(height: 12),
                        const SpanProgress(
                          progress: 0.42,
                          size: SpanProgressSize.large,
                          state: SpanProgressState.interrupted,
                          verifiedMarker: '1.12 GB verified',
                        ),
                        const SizedBox(height: 12),
                        const SpanProgress(
                            progress: 1.0,
                            size: SpanProgressSize.large,
                            state: SpanProgressState.completed),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // M3 Brushed Metal Buttons + M11 Mandal Switch + M12 Copy + M10 Rolling Counter
                  LbPlate(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('M3 / M10 / M11 / M12 · BRUSHED METAL CONTROLS & MANDAL SWITCH',
                            style: tokens.labelCaps),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 14,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            LbButton(
                                label: 'Send Files',
                                icon: PhosphorIconsRegular.paperPlaneTilt,
                                onTap: () {}),
                            LbButton(
                                label: 'QR Share',
                                icon: PhosphorIconsRegular.qrCode,
                                variant: LbButtonVariant.secondary,
                                onTap: () {}),
                            LbButton(
                                label: 'Scan',
                                icon: PhosphorIconsRegular.arrowClockwise,
                                variant: LbButtonVariant.ghost,
                                onTap: () {}),
                            LbButton(
                                label: 'Disconnect',
                                variant: LbButtonVariant.danger,
                                onTap: () {}),
                            LbSwitch(value: true, onChanged: (_) {}),
                            LbSwitch(value: false, onChanged: (_) {}),
                            const LbCopyButton(textToCopy: 'SPAN-4200'),
                            const LbReadout(label: 'THROUGHPUT', value: '142.8 MB/s', rolling: true),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await _captureBoundary(tester, key, 'screenshots_rev3/motion_contact_sheet.png');
    });
  });
}
