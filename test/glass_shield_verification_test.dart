import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/localization/extra_strings.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/ui/dialogs/lb_dialogs.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:localbridge/ui/kit/span_progress.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';

bool _gsFontsLoaded = false;

Future<void> _loadFonts() async {
  if (_gsFontsLoaded) return;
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
  _gsFontsLoaded = true;
}

DropService _makeDemoService({
  bool populated = true,
  ThemeMode themeMode = ThemeMode.dark,
  bool amoled = false,
  int accentIndex = 0,
  Color? customAccent,
}) {
  final cfg = Settings()
    ..deviceName = 'Studio-Desk'
    ..deskId = 'GLAS4200'
    ..language = AppLang.english
    ..themeMode = themeMode
    ..amoled = amoled
    ..accent = accentIndex
    ..customAccent = customAccent?.toARGB32()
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
        port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 3);
    final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
        port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 9);
    final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
        port: 53317, tlsPort: 53318, deskId: 'LNX77100', latencyMs: 16);
    svc.devices[svc.addressOf(d1)] = d1;
    svc.devices[svc.addressOf(d2)] = d2;
    svc.devices[svc.addressOf(d3)] = d3;
    cfg.trusted.add('id:MAC42910|MacBook-Pro');

    svc.activeTransfers.add(
      ActiveTransfer(
        id: 'tx-demo-1',
        fileName: '4K_Master_Release_v310.mov',
        peerName: 'MacBook-Pro',
        direction: TransferDirection.send,
        totalBytes: 1480000000,
        transferredBytes: 912000000,
        speedBytesPerSec: 68.4 * 1024 * 1024,
        encrypted: true,
        sha256Verified: true,
        fileIndex: 1,
        totalFiles: 3,
      ),
    );
    for (final v in const [48e6, 54e6, 62e6, 71e6, 66e6, 68.4e6]) {
      svc.throughput.recordTx(v.round());
      svc.throughput.tick();
    }

    final now = DateTime(2026, 12, 6, 10, 30);
    svc.history.addAll([
      HistoryItem('GlassShield_Keynote_v310.pdf', 48200000, true, 'MacBook-Pro',
          now, null,
          status: 'completed'),
      HistoryItem('studio_capture_4k_master.mp4', 1240000000, false,
          'Pixel-9-Pro', now.subtract(const Duration(hours: 2)), null,
          status: 'completed'),
      HistoryItem('release_archive_bundle.zip', 84500000, true, 'Studio-Linux',
          now.subtract(const Duration(days: 1)), null,
          status: 'failed', errorDetail: 'Peer closed connection'),
    ]);

    final share = ShareSession.native(
      token: 'gs0123456789abcdef0123456789abcd',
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
    share.receivers['rx-1'] = QrShareReceiver(
      sessionId: 'rx-1',
      ip: '192.168.1.55',
      deviceLabel: 'Android · Chrome',
      connectedAt: now,
      pinVerified: true,
      approvalState: ReceiverApprovalState.pending,
    );
    share.pendingApprovals.add(
      QrPendingApproval(
        id: 'apr-1',
        receiverSessionId: 'rx-1',
        receiverIp: '192.168.1.55',
        receiverDevice: 'Android · Chrome',
        summary: '2 files · 20.8 MB',
        createdAt: now,
      ),
    );
    svc.share = share;
  }
  return svc;
}

Widget _wrapGlass(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  bool amoled = false,
  double textScale = 1.0,
  Color seed = kLbDefaultAccent,
  bool liteMode = false,
}) {
  final b = mode == ThemeMode.light ? Brightness.light : Brightness.dark;
  final tokens = LbTokens.fromAccent(
    seed,
    b,
    isAmoled: amoled,
    liteMode: liteMode,
  );
  final palette = EditorialPalette.fromSettings(
    brightness: b,
    accent: seed,
    amoled: amoled,
    liteMode: liteMode,
  );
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
        body: LbAuroraBackdrop(child: child),
      ),
    ),
  );
}

Future<({Uint8List rgba, int width, int height})> _grabRgba(
  WidgetTester tester,
  GlobalKey key, {
  String? savePngPath,
}) async {
  late Uint8List rgba;
  int w = 0;
  int h = 0;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 1.0);
    w = img.width;
    h = img.height;
    final raw = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    rgba = Uint8List.fromList(raw.buffer.asUint8List());
    if (savePngPath != null) {
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      final f = File(savePngPath);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(png.buffer.asUint8List());
    }
    img.dispose();
  });
  return (rgba: rgba, width: w, height: h);
}

/// Computes circular mean hue (0..360) of chromatic pixels (sat >= 0.22, val >= 0.14)
/// and mean relative luminance across the entire image.
({double? dominantHue, double meanLuminance, int chromaticPixels})
    _analyzeImageColor(Uint8List rgba) {
  double sumSin = 0;
  double sumCos = 0;
  double sumLum = 0;
  int chromaCount = 0;
  final totalPx = rgba.length ~/ 4;

  // Stride by 2 pixels for fast accurate sampling
  int lumCount = 0;
  for (var i = 0; i < totalPx; i += 2) {
    final o = i * 4;
    final r = rgba[o] / 255.0;
    final g = rgba[o + 1] / 255.0;
    final b = rgba[o + 2] / 255.0;
    sumLum += 0.2126 * r + 0.7152 * g + 0.0722 * b;
    lumCount++;

    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final delta = maxC - minC;
    if (maxC < 0.16 || delta < 0.095) continue;
    final sat = delta / maxC;
    if (sat < 0.25) continue;

    double hue;
    if (maxC == r) {
      hue = 60.0 * (((g - b) / delta) % 6.0);
    } else if (maxC == g) {
      hue = 60.0 * (((b - r) / delta) + 2.0);
    } else {
      hue = 60.0 * (((r - g) / delta) + 4.0);
    }
    if (hue < 0) hue += 360.0;
    final weight = sat * sat * maxC;
    final rad = hue * math.pi / 180.0;
    sumSin += math.sin(rad) * weight;
    sumCos += math.cos(rad) * weight;
    chromaCount++;
  }

  final domHue = chromaCount > 0
      ? ((math.atan2(sumSin, sumCos) * 180.0 / math.pi) + 360.0) % 360.0
      : null;
  return (
    dominantHue: domHue,
    meanLuminance: lumCount > 0 ? sumLum / lumCount : 0.0,
    chromaticPixels: chromaCount,
  );
}

double _hueDeltaDeg(double a, double b) {
  final d = (a - b).abs() % 360.0;
  return d > 180.0 ? 360.0 - d : d;
}

double _pixelDiffPercent(Uint8List a, Uint8List b, {int tolerance = 3}) {
  if (a.length != b.length || a.isEmpty) return 100.0;
  int diffPx = 0;
  final totalPx = a.length ~/ 4;
  for (var i = 0; i < totalPx; i++) {
    final o = i * 4;
    if ((a[o] - b[o]).abs() > tolerance ||
        (a[o + 1] - b[o + 1]).abs() > tolerance ||
        (a[o + 2] - b[o + 2]).abs() > tolerance) {
      diffPx++;
    }
  }
  return (diffPx / totalPx) * 100.0;
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    Directory('screenshots_glass').createSync(recursive: true);
  });

  // -------------------------------------------------------------------------
  // §20 #9 — WCAG AA Contrast Audit (24 Swatches x 3 Themes, including over Glass)
  // -------------------------------------------------------------------------
  test('§5.1/§20 WCAG AA >= 4.5:1 across all 24 swatches x 3 themes including translucent glass', () {
    for (var i = 0; i < kLbAccents.length; i++) {
      final seed = kLbAccents[i];
      for (final cfg in const [
        (Brightness.dark, false, 'dark'),
        (Brightness.light, false, 'light'),
        (Brightness.dark, true, 'amoled'),
      ]) {
        final t = LbTokens.fromAccent(seed, cfg.$1, isAmoled: cfg.$2);
        // 1. onAccent vs accent (buttons, active switches, checkboxes)
        final onAccentRatio = lbContrastRatio(t.onAccent, t.accent);
        expect(
          onAccentRatio,
          greaterThanOrEqualTo(4.5),
          reason: 'Swatch #$i (${kLbAccentNames[i]}) ${cfg.$3} onAccent contrast=$onAccentRatio',
        );

        // 2. Worst-case composited translucent glass background behind accent text/icons
        final glassBg = cfg.$1 == Brightness.light
            ? lbCompositeOver(t.glassBottom, t.canvas)
            : lbCompositeOver(
                t.glassTop,
                cfg.$2 ? t.canvas : lbCompositeOver(t.auroraPrimary, t.canvas),
              );
        final accentOnGlassRatio = lbContrastRatio(t.accent, glassBg);
        expect(
          accentOnGlassRatio,
          greaterThanOrEqualTo(4.5),
          reason:
              'Swatch #$i (${kLbAccentNames[i]}) ${cfg.$3} accent-on-glass contrast=$accentOnGlassRatio',
        );

        // 3. Body ink & muted ink on glass surface
        expect(lbContrastRatio(t.ink, glassBg), greaterThanOrEqualTo(7.0));
        expect(lbContrastRatio(t.inkMuted, glassBg), greaterThanOrEqualTo(4.5));
      }
    }
  });

  // -------------------------------------------------------------------------
  // §20 #9 — 6-Language L10n Coverage & Zero Raw Key Leaks
  // -------------------------------------------------------------------------
  test('§20 6-language L10n covers core keys with zero raw key leaks', () {
    final s = Settings();
    const requiredKeys = [
      'navHome',
      'navDevices',
      'navSharing',
      'navQrShare',
      'navTransferCenter',
      'navGlobalConnect',
      'navMessages',
      'navHistory',
      'navSettings',
      'accent0',
      'bootAnim',
      'bootOff',
      'bootQuick',
      'bootFull',
      'stageFileSingular',
      'stageFilePlural',
      'stageTargetDevice',
      'stageNoReceiverSelected',
      'themeCharcoalDark',
      'themeSlateLight',
      'themeAmoled',
      'themeSystem',
    ];
    for (final lang in AppLang.values) {
      s.language = lang;
      for (final k in requiredKeys) {
        final v = s.tr(k);
        expect(v, isNot(equals(k)), reason: 'Raw key leak for $k in ${lang.label}');
        expect(v.trim().isNotEmpty, isTrue);
      }
    }
    expect(kExtraLocalizedStrings.keys, containsAll(['de', 'es', 'fr']));
  });

  // -------------------------------------------------------------------------
  // §20 #5 — Focus Pause Test (0 frames when unfocused/minimized, resumes on focus)
  // -------------------------------------------------------------------------
  testWidgets('§7.1/§20 LbClock stops with 0 ticks on blur/minimize and resumes on focus',
      (tester) async {
    int ambientTicks = 0;
    int activeTicks = 0;
    void onAmbient() => ambientTicks++;
    void onActive() => activeTicks++;

    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    LbClock.instance.ambient.addListener(onAmbient);
    LbClock.instance.active.addListener(onActive);

    try {
      expect(LbClock.instance.isRunning, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(activeTicks, greaterThan(0));
      expect(ambientTicks, greaterThan(0));

      // Lose window focus -> 0 frames
      LbClock.instance.setWindowFocused(false);
      expect(LbClock.instance.isRunning, isFalse);
      final frozenActive = activeTicks;
      final frozenAmbient = ambientTicks;
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(activeTicks, equals(frozenActive));
      expect(ambientTicks, equals(frozenAmbient));

      // Regain focus -> resumes immediately
      LbClock.instance.setWindowFocused(true);
      expect(LbClock.instance.isRunning, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(activeTicks, greaterThan(frozenActive));

      // App lifecycle inactive/paused -> 0 frames
      LbClock.instance.setAppLifecycle(AppLifecycleState.paused);
      expect(LbClock.instance.isRunning, isFalse);
      final pausedActive = activeTicks;
      await tester.pump(const Duration(milliseconds: 300));
      expect(activeTicks, equals(pausedActive));
    } finally {
      LbClock.instance.ambient.removeListener(onAmbient);
      LbClock.instance.active.removeListener(onActive);
      LbClock.instance.setWindowFocused(true);
      LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
      LbClock.instance.dispose();
    }
  });

  // -------------------------------------------------------------------------
  // §20 #2 — 6-Accent x 3-Theme Hue (+/-25 deg) & Luminance Verification + Screenshots
  // -------------------------------------------------------------------------
  testWidgets('§20 6-Accent x 3-Theme hue (+/-25°) and Dark/Light/AMOLED luminance verification',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const accents = <({String id, Color color})>[
      (id: 'blue', color: Color(0xFF3370E0)),
      (id: 'purple', color: Color(0xFF8E4EC6)),
      (id: 'green', color: Color(0xFF1F9D68)),
      (id: 'orange', color: Color(0xFFD97724)),
      (id: 'red', color: Color(0xFFD43F52)),
      (id: 'pink', color: Color(0xFFC43E6B)),
    ];

    final themeLums = <String, double>{};

    // 1. Verify all 6 accents on a live composite shell (Sidebar + Home + Button + Progress)
    //    asserting dominant chromatic hue is within ±25° of the chosen accent hue!
    for (final acc in accents) {
      final targetHue = HSVColor.fromColor(acc.color).hue;
      for (final theme in const [
        (name: 'dark', mode: ThemeMode.dark, amoled: false),
        (name: 'light', mode: ThemeMode.light, amoled: false),
        (name: 'amoled', mode: ThemeMode.dark, amoled: true),
      ]) {
        final svc = _makeDemoService(
          populated: true,
          themeMode: theme.mode,
          amoled: theme.amoled,
          customAccent: acc.color,
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          _wrapGlass(
            RepaintBoundary(
              key: key,
              child: LbAuroraBackdrop(
                child: Column(
                  children: [
                    LbTitleBar(
                      online: true,
                      serverUp: true,
                      peerCount: 3,
                      localIp: '192.168.1.24',
                      port: 53317,
                      activeSessions: 1,
                      bytesPerSecDown: 0,
                      bytesPerSecUp: 68.4 * 1024 * 1024,
                      activeTransferProgress: 0.62,
                      activeTransferLabel: '4K_Master_Release_v310.mov · 62%',
                      use24h: true,
                      isDark: theme.mode != ThemeMode.light,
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
                            activeTab: 0,
                            onSelectTab: (_) {},
                            deviceAlias: 'Studio-Desk',
                            localIpPort: '192.168.1.24:53317',
                            online: true,
                            onTogglePower: () {},
                            railMode: false,
                            showStats: true,
                            nearbyCount: 3,
                            sentCount: 14,
                            receivedCount: 9,
                            unreadChats: 0,
                            pendingQrApprovals: 1,
                            tr: svc.cfg.tr,
                            onOpenAbout: () {},
                          ),
                          Expanded(
                            child: HomeDashboardPage(
                              svc: svc,
                              unreadChats: 0,
                              onSendFiles: () {},
                              onOpenQrShare: () {},
                              onCreateLink: () {},
                              onAddDevice: () {},
                              onOpenDevices: () {},
                              onOpenSettings: () {},
                              onOpenHistory: () {},
                              onOpenChat: (_) {},
                              onSendToDevice: (_) {},
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            mode: theme.mode,
            amoled: theme.amoled,
            seed: acc.color,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 100));

        final savePath = (theme.name == 'dark' || acc.id == 'blue')
            ? 'screenshots_glass/home_${acc.id}_${theme.name}_1400.png'
            : null;
        final shot = await _grabRgba(tester, key, savePngPath: savePath);
        final stats = _analyzeImageColor(shot.rgba);

        expect(stats.dominantHue, isNotNull,
            reason: 'No chromatic accent pixels found for ${acc.id}/${theme.name}');
        final delta = _hueDeltaDeg(stats.dominantHue!, targetHue);
        debugPrint(
          'ACCENT CHECK [${acc.id}/${theme.name}]: target=${targetHue.toStringAsFixed(1)}° '
          'measured=${stats.dominantHue!.toStringAsFixed(1)}° delta=${delta.toStringAsFixed(1)}° '
          'lum=${stats.meanLuminance.toStringAsFixed(3)}',
        );
        expect(
          delta,
          lessThanOrEqualTo(25.0),
          reason:
              'Accent ${acc.id} (${theme.name}) drifted too far from target hue ($targetHue° vs ${stats.dominantHue}°)',
        );
        if (acc.id == 'blue') {
          themeLums[theme.name] = stats.meanLuminance;
        }
        svc.dispose();
      }
    }

    // Luminance separation across Dark / Light / AMOLED
    expect(themeLums['light']! - themeLums['dark']!, greaterThan(0.55));
    expect(themeLums['dark']! - themeLums['amoled']!, greaterThan(0.04));
    expect(themeLums['amoled']!, lessThan(0.10));

    // Also capture Devices, Transfers, QR Share, Settings(Appearance), and 390px Mobile screenshots!
    final svc = _makeDemoService(populated: true);
    addTearDown(svc.dispose);

    Future<void> captureScreen(
      String name,
      Widget page, {
      Size size = const Size(1400, 900),
      ThemeMode mode = ThemeMode.dark,
      bool amoled = false,
      Color seed = kLbDefaultAccent,
    }) async {
      tester.view.physicalSize = size;
      final key = GlobalKey();
      await tester.pumpWidget(
        _wrapGlass(
          RepaintBoundary(key: key, child: LbAuroraBackdrop(child: page)),
          mode: mode,
          amoled: amoled,
          seed: seed,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await _grabRgba(tester, key, savePngPath: 'screenshots_glass/$name.png');
    }

    await captureScreen(
      'devices_dark_1400',
      DevicesStudioPage(
        svc: svc,
        onSend: (_) {},
        onShare: () {},
        onChat: (_) {},
        onConnect: (_) {},
      ),
    );
    await captureScreen(
      'devices_light_1400',
      DevicesStudioPage(
        svc: svc,
        onSend: (_) {},
        onShare: () {},
        onChat: (_) {},
        onConnect: (_) {},
      ),
      mode: ThemeMode.light,
    );
    await captureScreen(
      'transfers_dark_1400',
      GlobalTransferPage(svc: svc, onSend: (_) {}, onShare: () {}),
    );
    await captureScreen(
      'qr_dark_1400',
      QrSharePage(svc: svc),
    );
    await captureScreen(
      'sharing_dark_1400',
      SharingHubPage(
        svc: svc,
        onStageAndSend: () {},
        onSendToDevice: (_) {},
        onOpenQrShare: () {},
        onQuickLinkShare: () {},
      ),
    );
    await captureScreen(
      'settings_appearance_dark_1400',
      SettingsPage(settings: svc.cfg, svc: svc),
    );
    // Capture real Settings -> Appearance tab (cat 1) with circular glass-orb swatches
    {
      tester.view.physicalSize = const Size(1400, 900);
      final appKey = GlobalKey();
      await tester.pumpWidget(
        _wrapGlass(
          RepaintBoundary(
            key: appKey,
            child: LbAuroraBackdrop(
              child: SettingsPage(settings: svc.cfg, svc: svc),
            ),
          ),
          mode: ThemeMode.dark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      final appTab = find.byKey(const ValueKey('settings-cat-1'));
      if (appTab.evaluate().isNotEmpty) {
        await tester.tap(appTab.first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }
      await _grabRgba(
        tester,
        appKey,
        savePngPath: 'screenshots_glass/appearance_dark_1400.png',
      );
    }
    await captureScreen(
      'home_dark_390',
      HomeDashboardPage(
        svc: svc,
        unreadChats: 0,
        onSendFiles: () {},
        onOpenQrShare: () {},
        onCreateLink: () {},
        onAddDevice: () {},
        onOpenDevices: () {},
        onOpenSettings: () {},
        onOpenHistory: () {},
        onOpenChat: (_) {},
        onSendToDevice: (_) {},
      ),
      size: const Size(390, 844),
    );
    await captureScreen(
      'home_light_390',
      HomeDashboardPage(
        svc: svc,
        unreadChats: 0,
        onSendFiles: () {},
        onOpenQrShare: () {},
        onCreateLink: () {},
        onAddDevice: () {},
        onOpenDevices: () {},
        onOpenSettings: () {},
        onOpenHistory: () {},
        onOpenChat: (_) {},
        onSendToDevice: (_) {},
      ),
      size: const Size(390, 844),
      mode: ThemeMode.light,
    );
    await captureScreen(
      'home_amoled_390',
      HomeDashboardPage(
        svc: svc,
        unreadChats: 0,
        onSendFiles: () {},
        onOpenQrShare: () {},
        onCreateLink: () {},
        onAddDevice: () {},
        onOpenDevices: () {},
        onOpenSettings: () {},
        onOpenHistory: () {},
        onOpenChat: (_) {},
        onSendToDevice: (_) {},
      ),
      size: const Size(390, 844),
      mode: ThemeMode.dark,
      amoled: true,
    );
  });

  // -------------------------------------------------------------------------
  // §20 #3 — Motion Pixel-Diff Verification (t = 0 / 150 / 300 / 600ms > 0)
  // -------------------------------------------------------------------------
  testWidgets('§20 Motion pixel-diff test verifies EVERY motion primitive produces visible change',
      (tester) async {
    tester.view.physicalSize = const Size(900, 620);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final results = <String, double>{};

    Future<double> measureDiff(
      String name,
      GlobalKey key,
      Future<void> Function() step, {
      int tolerance = 3,
    }) async {
      final f0 = await _grabRgba(tester, key);
      await step();
      final f1 = await _grabRgba(tester, key);
      final diff = _pixelDiffPercent(f0.rgba, f1.rgba, tolerance: tolerance);
      results[name] = diff;
      debugPrint('MOTION DIFF [$name]: ${diff.toStringAsFixed(3)}% pixels changed');
      expect(diff, greaterThan(0.0), reason: 'Motion primitive "$name" showed 0% pixel change!');
      return diff;
    }

    // 1. Startup Hero (t=0.10 -> t=0.45 -> t=0.80)
    final startupKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(RepaintBoundary(
      key: startupKey,
      child: const LbStartupHero(value: 0.10, initProgress: 0.25, subtitle: 'Starting bridge'),
    )));
    await tester.pump();
    await measureDiff('startup_hero', startupKey, () async {
      await tester.pumpWidget(_wrapGlass(RepaintBoundary(
        key: startupKey,
        child: const LbStartupHero(value: 0.45, initProgress: 0.72, subtitle: 'Binding :53317'),
      )));
      await tester.pump();
    });

    // 2. Page Transition (tab 0 -> tab 1 at t=90ms)
    final pageKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(RepaintBoundary(
      key: pageKey,
      child: const LbPageTransition(
        tabIndex: 0,
        previousTabIndex: 0,
        child: Center(child: Text('Page A')),
      ),
    )));
    await tester.pump();
    await measureDiff('page_transition', pageKey, () async {
      await tester.pumpWidget(_wrapGlass(RepaintBoundary(
        key: pageKey,
        child: const LbPageTransition(
          tabIndex: 1,
          previousTabIndex: 0,
          child: Center(child: Text('Page B')),
        ),
      )));
      await tester.pump(const Duration(milliseconds: 90));
    });

    // 3. Sidebar elastic active indicator
    final sideKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(RepaintBoundary(
      key: sideKey,
      child: Row(
        children: [
          LbSidebar(
            activeTab: 0,
            onSelectTab: (_) {},
            deviceAlias: 'Desk',
            localIpPort: ':53317',
            online: true,
            onTogglePower: () {},
            railMode: false,
            showStats: true,
            nearbyCount: 2,
            sentCount: 5,
            receivedCount: 3,
            unreadChats: 0,
            pendingQrApprovals: 0,
            tr: (k) => k,
            onOpenAbout: () {},
          ),
        ],
      ),
    )));
    await tester.pump();
    await measureDiff('sidebar_indicator', sideKey, () async {
      await tester.pumpWidget(_wrapGlass(RepaintBoundary(
        key: sideKey,
        child: Row(
          children: [
            LbSidebar(
              activeTab: 3,
              onSelectTab: (_) {},
              deviceAlias: 'Desk',
              localIpPort: ':53317',
              online: true,
              onTogglePower: () {},
              railMode: false,
              showStats: true,
              nearbyCount: 3,
              sentCount: 6,
              receivedCount: 3,
              unreadChats: 0,
              pendingQrApprovals: 0,
              tr: (k) => k,
              onOpenAbout: () {},
            ),
          ],
        ),
      )));
      await tester.pump(const Duration(milliseconds: 120));
    });

    // 4. Button hover sheen & pointer spotlight & press scale + Send icon shift
    final btnKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: btnKey,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LbButton(
            label: 'Send Files',
            icon: PhosphorIconsRegular.paperPlaneTilt,
            onTap: () {},
          ),
        ),
      ),
    )));
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final btnCenter = tester.getCenter(find.byType(LbButton));
    await measureDiff('button_hover_sheen', btnKey, () async {
      await mouse.moveTo(btnCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
    });
    await measureDiff('button_press_spring', btnKey, () async {
      final g = await tester.startGesture(btnCenter);
      await tester.pump(const Duration(milliseconds: 70));
      await g.up();
      await tester.pump(const Duration(milliseconds: 16));
    });

    // 5. Icon micro-animations (Rescan spin + Copy -> Check)
    final iconKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: iconKey,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LbIconButton(icon: PhosphorIconsRegular.arrowsClockwise, spinning: true, onTap: () {}),
            const SizedBox(width: 12),
            const LbCopyButton(textToCopy: 'ABC12345'),
          ],
        ),
      ),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await measureDiff('icon_micro_anims', iconKey, () async {
      await tester.tap(find.byType(LbCopyButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
    });

    // 6. Radar sweep + flowing transfer dots
    final radarKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: radarKey,
        child: SizedBox(
          width: 560,
          height: 300,
          child: RadarView(
            online: true,
            scanning: true,
            peers: const [
              SpanDialPeer(
                id: 'p1',
                alias: 'MacBook-Pro',
                ip: '192.168.1.40',
                platform: 'macos',
                latencyMs: 4,
                hasTls: true,
                transferProgress: 0.55,
              ),
            ],
          ),
        ),
      ),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await measureDiff('radar_sweep_and_flow', radarKey, () async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    });

    // 7. Checkbox tactile tick transition (replaces removed aurora drift)
    final checkKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: checkKey,
        child: LbCheckbox(value: false, label: 'Verify', onChanged: (_) {}),
      ),
    )));
    await tester.pump();
    await measureDiff('checkbox_tick', checkKey, () async {
      await tester.pumpWidget(_wrapGlass(Center(
        child: RepaintBoundary(
          key: checkKey,
          child: LbCheckbox(value: true, label: 'Verify', onChanged: (_) {}),
        ),
      )));
      await tester.pump(const Duration(milliseconds: 90));
    });

    // 8. LbProgress active highlight band
    final progKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: progKey,
        child: const SizedBox(
          width: 420,
          child: LbProgress(
            progress: 0.65,
            size: LbProgressSize.large,
            state: LbProgressState.active,
          ),
        ),
      ),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await measureDiff('progress_gliding_band', progKey, () async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    });

    // 9. Mandal LbSwitch squash & L->R fill
    final swKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: swKey,
        child: LbSwitch(value: false, onChanged: (_) {}),
      ),
    )));
    await tester.pump();
    await measureDiff('mandal_switch', swKey, () async {
      await tester.pumpWidget(_wrapGlass(Center(
        child: RepaintBoundary(
          key: swKey,
          child: LbSwitch(value: true, onChanged: (_) {}),
        ),
      )));
      await tester.pump(const Duration(milliseconds: 60));
    });

    // 10. Rolling Counter
    final rollKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: rollKey,
        child: const LbRollingCounter(text: '48.2 MB/s'),
      ),
    )));
    await tester.pump();
    await measureDiff('rolling_counter', rollKey, () async {
      await tester.pumpWidget(_wrapGlass(Center(
        child: RepaintBoundary(
          key: rollKey,
          child: const LbRollingCounter(text: '64.9 MB/s'),
        ),
      )));
      await tester.pump(const Duration(milliseconds: 80));
    });

    // 11. Toast Banner timer & entry
    final toastKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(Center(
      child: RepaintBoundary(
        key: toastKey,
        child: const LbToastBanner(
          message: 'Transfer verified with SHA-256',
          kind: LbToastKind.success,
          progress: 0.95,
        ),
      ),
    )));
    await tester.pump();
    await measureDiff('toast_banner', toastKey, () async {
      await tester.pumpWidget(_wrapGlass(Center(
        child: RepaintBoundary(
          key: toastKey,
          child: const LbToastBanner(
            message: 'Transfer verified with SHA-256',
            kind: LbToastKind.success,
            progress: 0.35,
          ),
        ),
      )));
      await tester.pump();
    });

    // 12. Dialog slide+fade entrance (RepaintBoundary wraps MaterialApp so Overlay route is captured)
    final dlgKey = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: dlgKey,
      child: _wrapGlass(
        Builder(
          builder: (ctx) => Center(
            child: LbButton(
              label: 'Open',
              onTap: () => showLbHandshakeDialog(
                context: ctx,
                localAlias: 'Studio-Desk',
                peerAlias: 'MacBook-Pro',
                peerIp: '192.168.1.40',
                peerShortId: 'MAC42910',
                encrypted: true,
                subtitle: 'Wants to send 2 files',
                tr: (k) => k,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await measureDiff('dialog_handshake_entrance', dlgKey, () async {
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
    });

    // 13. Theme Wave radial ClipPath
    final waveKey = GlobalKey();
    await tester.pumpWidget(_wrapGlass(RepaintBoundary(
      key: waveKey,
      child: const Stack(
        fit: StackFit.expand,
        children: [
          Center(child: Text('Wave Host')),
          LbThemeWaveOverlay(
            triggerId: 0,
            origin: Offset(820, 20),
            waveColor: Color(0xFFEAEEF5),
            accentColor: kLbDefaultAccent,
          ),
        ],
      ),
    )));
    await tester.pump();
    await measureDiff('theme_wave_radial', waveKey, () async {
      await tester.pumpWidget(_wrapGlass(RepaintBoundary(
        key: waveKey,
        child: const Stack(
          fit: StackFit.expand,
          children: [
            Center(child: Text('Wave Host')),
            LbThemeWaveOverlay(
              triggerId: 1,
              origin: Offset(820, 20),
              waveColor: Color(0xFFEAEEF5),
              accentColor: kLbDefaultAccent,
            ),
          ],
        ),
      )));
      await tester.pump(const Duration(milliseconds: 150));
    });

    expect(results.length, equals(14));
  });

  // -------------------------------------------------------------------------
  // §20 #6 — Complete Overflow Matrix: Settings 10 Tabs & 3 Dialogs x Viewports x Scale
  // -------------------------------------------------------------------------
  testWidgets('§20 Zero overflows on Settings 10 tabs and 3 dialogs across 360..1400 x 1.0/1.3 x 3 themes',
      (tester) async {
    final errors = <(String, FlutterErrorDetails)>[];
    String currentContext = 'init';
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (d) => errors.add((currentContext, d));

    final svcPop = _makeDemoService(populated: true);
    final svcEmpty = _makeDemoService(populated: false);

    try {
      for (final width in const [360.0, 390.0, 720.0, 1000.0, 1400.0]) {
        for (final scale in const [1.0, 1.3]) {
          for (final th in const [
            (ThemeMode.dark, false),
            (ThemeMode.light, false),
            (ThemeMode.dark, true),
          ]) {
            tester.view.physicalSize = Size(width, width < 600 ? 844 : 900);
            tester.view.devicePixelRatio = 1.0;

            // 1. All core pages (Empty + Populated)
            for (final statePair in [('empty', svcEmpty), ('pop', svcPop)]) {
              final svc = statePair.$2;
              final pages = <(String, Widget)>[
                (
                  'Home',
                  HomeDashboardPage(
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
                  )
                ),
                (
                  'Devices',
                  DevicesStudioPage(
                    svc: svc,
                    onSend: (_) {},
                    onShare: () {},
                    onChat: (_) {},
                    onConnect: (_) {},
                  )
                ),
                (
                  'Sharing',
                  SharingHubPage(
                    svc: svc,
                    onStageAndSend: () {},
                    onSendToDevice: (_) {},
                    onOpenQrShare: () {},
                    onQuickLinkShare: () {},
                  )
                ),
                ('QrShare', QrSharePage(svc: svc)),
                (
                  'Transfers',
                  GlobalTransferPage(svc: svc, onSend: (_) {}, onShare: () {})
                ),
                (
                  'GlobalConnect',
                  GlobalConnectPage(
                    svc: svc,
                    onSend: (_) {},
                    onOpenChat: (_) {},
                    onConnect: (_) {},
                  )
                ),
                (
                  'BridgeChat',
                  BridgeChatPage(
                    svc: svc,
                    address:
                        svc.devices.isNotEmpty ? svc.devices.keys.first : null,
                    onTargetChanged: (_) {},
                    onSendFiles: (_) {},
                  )
                ),
                ('History', HistoryPage(svc: svc)),
              ];
              for (final entry in pages) {
                currentContext =
                    '${entry.$1}/${statePair.$1}/w=${width.toInt()}/s=$scale/${th.$2 ? "amoled" : th.$1.name}';
                await tester.pumpWidget(_wrapGlass(
                  LbAuroraBackdrop(child: entry.$2),
                  mode: th.$1,
                  amoled: th.$2,
                  textScale: scale,
                ));
                await tester.pump(const Duration(milliseconds: 40));
              }
            }

            // 2. Real SettingsPage switching across ALL 10 categories!
            currentContext =
                'Settings/init/w=${width.toInt()}/s=$scale/${th.$2 ? "amoled" : th.$1.name}';
            await tester.pumpWidget(_wrapGlass(
              LbAuroraBackdrop(
                child: SettingsPage(settings: svcPop.cfg, svc: svcPop),
              ),
              mode: th.$1,
              amoled: th.$2,
              textScale: scale,
            ));
            await tester.pump(const Duration(milliseconds: 40));
            for (var tab = 0; tab < 10; tab++) {
              currentContext =
                  'Settings/tab=$tab/w=${width.toInt()}/s=$scale/${th.$2 ? "amoled" : th.$1.name}';
              final tabFinder = find.byKey(ValueKey('settings-cat-$tab'));
              if (tabFinder.evaluate().isNotEmpty) {
                await tester.ensureVisible(tabFinder.first);
                await tester.tap(tabFinder.first, warnIfMissed: false);
                await tester.pump(const Duration(milliseconds: 30));
              }
            }

            // 3. Three core dialogs rendered cleanly at viewport & scale
            currentContext =
                'Dialogs/w=${width.toInt()}/s=$scale/${th.$2 ? "amoled" : th.$1.name}';
            for (final dialogWidget in [
              LbDialog(
                icon: PhosphorIconsFill.shieldCheck,
                title: 'MacBook-Pro',
                subtitle: 'Wants to send 2 files',
                actions: [
                  LbButton(label: 'Decline', variant: LbButtonVariant.ghost, onTap: () {}),
                  LbButton(label: 'Allow', onTap: () {}),
                ],
                child: const LbProgress(progress: 0.52, size: LbProgressSize.inline),
              ),
              LbDialog(
                icon: PhosphorIconsRegular.arrowCounterClockwise,
                title: 'Reset Defaults',
                subtitle: 'Will reset UI & network preferences',
                actions: [
                  LbButton(label: 'Cancel', variant: LbButtonVariant.ghost, onTap: () {}),
                  LbButton(label: 'Reset', variant: LbButtonVariant.danger, onTap: () {}),
                ],
                child: const Text('Saved files and history are untouched.'),
              ),
              LbDialog(
                icon: PhosphorIconsRegular.sparkle,
                leadingWidget: const LbAppLogo(size: 40),
                title: "What's New",
                actions: [LbButton(label: 'Close', onTap: () {})],
                child: const Text('v3.1.0 Glass Shield Glow Up'),
              ),
            ]) {
              await tester.pumpWidget(_wrapGlass(
                dialogWidget,
                mode: th.$1,
                amoled: th.$2,
                textScale: scale,
              ));
              await tester.pump(const Duration(milliseconds: 80));
            }
          }
        }
      }
      expect(tester.takeException(), isNull);
    } finally {
      FlutterError.onError = prevOnError;
      svcPop.dispose();
      svcEmpty.dispose();
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }

    final overflows = <String>{};
    for (final item in errors) {
      final msg = item.$2.exceptionAsString();
      if (msg.contains('overflowed')) {
        final full = item.$2.toString();
        final fileLoc = full
            .split('\n')
            .where((l) => l.contains('file:///'))
            .take(2)
            .map((l) => l.trim())
            .join(' | ');
        final line = msg.split('\n').firstWhere(
              (l) => l.contains('overflowed'),
              orElse: () => msg,
            );
        overflows.add('[${item.$1}] $line :: $fileLoc');
      }
    }
    expect(overflows, isEmpty, reason: 'Overflows found:\n${overflows.join('\n')}');
  });
}
