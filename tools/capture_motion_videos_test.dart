import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/theme/editorial_theme.dart';
import 'package:localbridge/ui/dialogs/lb_dialogs.dart';
import 'package:localbridge/ui/foundation/lb_clock.dart';
import 'package:localbridge/ui/foundation/lb_glyphs.dart';
import 'package:localbridge/ui/foundation/lb_icons.dart';
import 'package:localbridge/ui/foundation/lb_tokens.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:localbridge/ui/kit/span_progress.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';

const int kVidW = 960;
const int kVidH = 580;
const int kFps = 60;
const Duration kFrameDt = Duration(microseconds: 16667);
const String kFfmpeg = r'C:\ffmpeg\bin\ffmpeg.EXE';

bool _fontsReady = false;

Future<void> _loadFonts() async {
  if (_fontsReady) return;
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
  _fontsReady = true;
}

class _VideoRecorder {
  final String name;
  final int width;
  final int height;
  final int fps;
  Process? _proc;
  int framesWritten = 0;

  _VideoRecorder(this.name, {this.width = kVidW, this.height = kVidH, this.fps = kFps});

  Future<void> start() async {
    Directory('motion_videos').createSync(recursive: true);
    final mp4Path = 'motion_videos/$name.mp4';
    _proc = await Process.start(kFfmpeg, [
      '-y',
      '-loglevel',
      'error',
      '-f',
      'rawvideo',
      '-pix_fmt',
      'rgba',
      '-s',
      '${width}x$height',
      '-r',
      '$fps',
      '-i',
      '-',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      '-crf',
      '18',
      '-preset',
      'fast',
      '-movflags',
      '+faststart',
      mp4Path,
    ]);
  }

  Future<void> captureFrame(WidgetTester tester, GlobalKey boundaryKey) async {
    await tester.runAsync(() async {
      final ro = boundaryKey.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final img = await ro.toImage(pixelRatio: 1.0);
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      final bytes = bd!.buffer.asUint8List();
      _proc!.stdin.add(bytes);
      framesWritten++;
    });
  }

  Future<void> finish() async {
    final mp4Path = 'motion_videos/$name.mp4';
    final gifPath = 'motion_videos/$name.gif';
    await _proc!.stdin.flush();
    await _proc!.stdin.close();
    final code = await _proc!.exitCode;
    if (code != 0) {
      final err = await _proc!.stderr.transform(const SystemEncoding().decoder).join();
      throw StateError('ffmpeg MP4 failed for $name (code $code): $err');
    }

    // Generate crisp palette-optimized GIF at 30fps (720px wide) alongside 60fps MP4
    final gifRes = await Process.run(kFfmpeg, [
      '-y',
      '-loglevel',
      'error',
      '-i',
      mp4Path,
      '-vf',
      'fps=30,scale=720:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128:stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3',
      gifPath,
    ]);
    if (gifRes.exitCode != 0) {
      throw StateError('ffmpeg GIF failed for $name: ${gifRes.stderr}');
    }
    final mp4Kb = (File(mp4Path).lengthSync() / 1024).toStringAsFixed(1);
    final gifKb = (File(gifPath).lengthSync() / 1024).toStringAsFixed(1);
    debugPrint('RECORDED [$name]: $framesWritten frames @ ${fps}fps -> $mp4Path ($mp4Kb KB), $gifPath ($gifKb KB)');
  }
}

Widget _appShell(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  bool amoled = false,
  Color seed = kLbDefaultAccent,
}) {
  final b = mode == ThemeMode.light ? Brightness.light : Brightness.dark;
  final tokens = LbTokens.fromAccent(seed, b, isAmoled: amoled);
  final ep = EditorialPalette.fromSettings(
    brightness: b,
    accent: seed,
    amoled: amoled,
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildLbThemeData(tokens),
    themeAnimationDuration: const Duration(milliseconds: 320),
    themeAnimationCurve: LbMotion.ease,
    builder: (ctx, w) => EditorialTheme(palette: ep, child: w!),
    home: Scaffold(
      backgroundColor: tokens.canvas,
      body: LbAuroraBackdrop(child: child),
    ),
  );
}

DropService _makeVideoService() {
  final cfg = Settings()
    ..deviceName = 'Studio-Desk'
    ..deskId = 'GLSS4200'
    ..language = AppLang.english
    ..themeMode = ThemeMode.dark
    ..amoled = false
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

  final d1 = Device('MacBook-Pro', '192.168.1.40', 'macos',
      port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 3);
  final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
      port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 9);
  final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
      port: 53317, deskId: 'LNX77100', latencyMs: 16);
  svc.devices[svc.addressOf(d1)] = d1;
  svc.devices[svc.addressOf(d2)] = d2;
  svc.devices[svc.addressOf(d3)] = d3;
  cfg.trusted.add('id:MAC42910|MacBook-Pro');
  return svc;
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    Directory('motion_videos').createSync(recursive: true);
  });

  // -------------------------------------------------------------------------
  // 1. Startup Screen (real logo, breathing halo, 28° sheen, squircle ring, rolling stage, fly-to-titlebar)
  // -------------------------------------------------------------------------
  testWidgets('Record 01_startup_screen (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('01_startup_screen');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    const totalFrames = 138; // 2.3s @ 60fps
    final stages = [
      (0.00, 0.15, 'Starting bridge'),
      (0.28, 0.52, 'Binding :53317'),
      (0.55, 0.84, 'Scanning network'),
      (0.76, 1.00, 'Ready'),
    ];

    for (var f = 0; f < totalFrames; f++) {
      final t = f / (totalFrames - 1);
      final inExit = t > 0.82;
      final exitT = inExit ? ((t - 0.82) / 0.18).clamp(0.0, 1.0) : 0.0;
      var stage = stages.first;
      for (final s in stages) {
        if (t >= s.$1) stage = s;
      }
      final ringProg = (t / 0.80).clamp(0.0, 1.0);
      final heroVal = (t / 0.78).clamp(0.0, 1.0);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: _appShell(
            Stack(
              fit: StackFit.expand,
              children: [
                // Background titlebar waiting for fly-to-titlebar landing
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LbTitleBar(
                    online: true,
                    serverUp: true,
                    peerCount: 3,
                    localIp: '192.168.1.24',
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
                    tr: (k) => k,
                  ),
                ),
                Positioned.fill(
                  child: LbStartupHero(
                    value: heroVal,
                    initProgress: ringProg,
                    subtitle: stage.$3,
                    exitProgress: exitT,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 2. Appearance Theme & Accent Switch (Live Preview + Radial Theme Wave + Swatches)
  // -------------------------------------------------------------------------
  testWidgets('Record 02_appearance_theme_accent (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('02_appearance_theme_accent');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    int selectedSwatch = 0; // Steel Blue
    ThemeMode mode = ThemeMode.dark;
    bool amoled = false;
    int waveTrigger = 0;
    Color waveColor = const Color(0xFFEAEEF5);

    Widget buildScene() {
      final seed = kLbAccents[selectedSwatch];
      final b = mode == ThemeMode.light ? Brightness.light : Brightness.dark;
      final tokens = LbTokens.fromAccent(seed, b, isAmoled: amoled);
      final ep = EditorialPalette.fromSettings(
        brightness: b,
        accent: seed,
        amoled: amoled,
      );
      return RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildLbThemeData(tokens),
          themeAnimationDuration: const Duration(milliseconds: 320),
          themeAnimationCurve: LbMotion.ease,
          builder: (ctx, w) => EditorialTheme(palette: ep, child: w!),
          home: Scaffold(
            backgroundColor: tokens.canvas,
            body: Stack(
              fit: StackFit.expand,
              children: [
                LbAuroraBackdrop(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: LbGlass(
                      padding: const EdgeInsets.all(22),
                      child: Builder(builder: (ctx) {
                        final t = LbTokens.of(ctx);
                        final dk = t.themePreviewPalette(LbThemeKind.dark);
                        final lt = t.themePreviewPalette(LbThemeKind.light);
                        final am = t.themePreviewPalette(LbThemeKind.amoled);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Appearance', style: t.title),
                            const SizedBox(height: 14),
                            const LbAppearanceLivePreview(),
                            const SizedBox(height: 16),
                            LbThemePreviewRow(options: [
                              LbThemePreviewOption(
                                label: 'Charcoal Dark',
                                selected: mode == ThemeMode.dark && !amoled,
                                canvas: dk.canvas,
                                sidebar: dk.sidebar,
                                plate: dk.plate,
                                accent: t.accent,
                                onTap: () {},
                              ),
                              LbThemePreviewOption(
                                label: 'Slate Light',
                                selected: mode == ThemeMode.light,
                                canvas: lt.canvas,
                                sidebar: lt.sidebar,
                                plate: lt.plate,
                                accent: t.accent,
                                onTap: () {},
                              ),
                              LbThemePreviewOption(
                                label: 'AMOLED',
                                selected: mode == ThemeMode.dark && amoled,
                                canvas: am.canvas,
                                sidebar: am.sidebar,
                                plate: am.plate,
                                accent: t.accent,
                                onTap: () {},
                              ),
                              LbThemePreviewOption(
                                label: 'System',
                                selected: false,
                                canvas: dk.canvas,
                                sidebar: dk.sidebar,
                                plate: dk.plate,
                                accent: t.accent,
                                splitSystem: true,
                                onTap: () {},
                              ),
                            ]),
                            const SizedBox(height: 16),
                            Text(
                              '${kLbAccentNames[selectedSwatch]} · ${lbColorToHex(seed)}',
                              style: t.monoS.copyWith(color: t.ink),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (var i = 0; i < 12; i++)
                                  LbAccentSwatchTile(
                                    color: kLbAccents[i],
                                    tooltip: kLbAccentNames[i],
                                    selected: i == selectedSwatch,
                                    onTap: () {},
                                  ),
                              ],
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
                LbThemeWaveOverlay(
                  triggerId: waveTrigger,
                  origin: const Offset(480, 290),
                  waveColor: waveColor,
                  accentColor: tokens.accent,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Choreography: Blue Dark -> Purple Dark -> Green Dark -> Light Wave -> AMOLED Wave -> Pink Dark
    final cues = <int, VoidCallback>{
      0: () {},
      22: () => selectedSwatch = 11, // Purple
      48: () => selectedSwatch = 7, // Green
      74: () {
        mode = ThemeMode.light;
        amoled = false;
        waveColor = const Color(0xFFEAEEF5);
        waveTrigger++;
      },
      104: () {
        mode = ThemeMode.dark;
        amoled = true;
        selectedSwatch = 10; // Pink
        waveColor = const Color(0xFF000000);
        waveTrigger++;
      },
      132: () {
        mode = ThemeMode.dark;
        amoled = false;
        selectedSwatch = 0; // Steel Blue
        waveColor = const Color(0xFF0B0F17);
        waveTrigger++;
      },
    };

    for (var f = 0; f < 162; f++) {
      if (cues.containsKey(f)) {
        cues[f]!();
        await tester.pumpWidget(buildScene());
      }
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 3. Page Transitions (Top Accent Light-Line + 12px Glide + Elastic Sidebar)
  // -------------------------------------------------------------------------
  testWidgets('Record 03_page_transitions (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    final svc = _makeVideoService();
    addTearDown(() {
      svc.dispose();
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('03_page_transitions');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    int tab = 0;
    int prevTab = 0;

    Widget pageFor(int idx) => switch (idx) {
          0 => HomeDashboardPage(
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
          1 => DevicesStudioPage(
              svc: svc,
              onSend: (_) {},
              onShare: () {},
              onChat: (_) {},
              onConnect: (_) {},
            ),
          3 => QrSharePage(svc: svc),
          _ => GlobalTransferPage(svc: svc, onSend: (_) {}, onShare: () {}),
        };

    Widget buildShell() => RepaintBoundary(
          key: key,
          child: _appShell(
            Column(
              children: [
                LbTitleBar(
                  online: true,
                  serverUp: true,
                  peerCount: 3,
                  localIp: '192.168.1.24',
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
                  tr: svc.cfg.tr,
                ),
                Expanded(
                  child: Row(
                    children: [
                      LbSidebar(
                        activeTab: tab,
                        onSelectTab: (_) {},
                        deviceAlias: 'Studio-Desk',
                        localIpPort: '192.168.1.24:53317',
                        online: true,
                        onTogglePower: () {},
                        railMode: false,
                        showStats: true,
                        nearbyCount: 3,
                        sentCount: 14 + tab,
                        receivedCount: 9,
                        unreadChats: 0,
                        pendingQrApprovals: 1,
                        tr: svc.cfg.tr,
                        onOpenAbout: () {},
                      ),
                      Expanded(
                        child: LbPageTransition(
                          tabIndex: tab,
                          previousTabIndex: prevTab,
                          child: KeyedSubtree(
                            key: ValueKey('page-$tab'),
                            child: pageFor(tab),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    final tabsAt = {0: 0, 32: 1, 68: 3, 102: 5};
    for (var f = 0; f < 138; f++) {
      if (tabsAt.containsKey(f)) {
        prevTab = tab;
        tab = tabsAt[f]!;
        await tester.pumpWidget(buildShell());
      }
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 4. Button Hover / Press / Icon Micro-Animations / Mandal Switch Tour
  // -------------------------------------------------------------------------
  testWidgets('Record 04_button_hover_press_tour (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('04_button_hover_press_tour');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    final primaryKey = GlobalKey();
    final secondaryKey = GlobalKey();
    final ghostKey = GlobalKey();
    final rescanKey = GlobalKey();
    final copyKey = GlobalKey();
    final switchKey = GlobalKey();
    bool swVal = false;

    Widget buildBoard() => RepaintBoundary(
          key: key,
          child: _appShell(
            Center(
              child: SizedBox(
                width: 680,
                child: LbGlass(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'GLASS SHIELD INTERACTION KIT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          LbButton(
                            key: primaryKey,
                            label: 'Send Files',
                            icon: PhosphorIconsRegular.paperPlaneTilt,
                            onTap: () {},
                          ),
                          LbButton(
                            key: secondaryKey,
                            label: 'QR Share',
                            icon: PhosphorIconsRegular.qrCode,
                            variant: LbButtonVariant.secondary,
                            onTap: () {},
                          ),
                          LbButton(
                            key: ghostKey,
                            label: 'Add Device',
                            icon: PhosphorIconsRegular.key,
                            variant: LbButtonVariant.ghost,
                            onTap: () {},
                          ),
                          LbIconButton(
                            key: rescanKey,
                            icon: PhosphorIconsRegular.arrowClockwise,
                            onTap: () {},
                          ),
                          LbCopyButton(
                            key: copyKey,
                            textToCopy: 'GLSS-4200',
                          ),
                          StatefulBuilder(
                            builder: (ctx, setS) => LbSwitch(
                              key: switchKey,
                              value: swVal,
                              onChanged: (v) => setS(() => swVal = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      LbInteractiveRow(
                        onTap: () {},
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: const Row(
                          children: [
                            LbDeviceTile(
                                platform: 'macos', online: true, size: 36),
                            SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('MacBook-Pro',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  Text('192.168.1.40:53317 · TLS 1.3 · 3 ms',
                                      style: TextStyle(fontSize: 12)),
                                ],
                              ),
                            ),
                            LbChip(label: 'VERIFIED', showLed: true, mono: true),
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

    await tester.pumpWidget(buildBoard());
    await tester.pump(kFrameDt);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(10, 10));
    addTearDown(mouse.removePointer);

    final pPos = tester.getCenter(find.byKey(primaryKey));
    final sPos = tester.getCenter(find.byKey(secondaryKey));
    final gPos = tester.getCenter(find.byKey(ghostKey));
    final rPos = tester.getCenter(find.byKey(rescanKey));
    final cPos = tester.getCenter(find.byKey(copyKey));
    final swPos = tester.getCenter(find.byKey(switchKey));
    final rowPos = tester.getCenter(find.byType(LbInteractiveRow));

    TestGesture? activePress;

    for (var f = 0; f < 144; f++) {
      if (f == 8) {
        await mouse.moveTo(pPos);
      } else if (f >= 12 && f <= 26) {
        final dx = -30.0 + (f - 12) * 4.5;
        await mouse.moveTo(pPos + Offset(dx, 0));
      } else if (f == 28) {
        activePress = await tester.startGesture(pPos);
      } else if (f == 34) {
        await activePress?.up();
        activePress = null;
      } else if (f == 46) {
        await mouse.moveTo(sPos);
      } else if (f == 64) {
        await mouse.moveTo(gPos);
      } else if (f == 80) {
        await mouse.moveTo(rPos);
      } else if (f == 96) {
        await mouse.moveTo(cPos);
        await tester.tapAt(cPos);
      } else if (f == 110) {
        await mouse.moveTo(swPos);
        await tester.tapAt(swPos);
      } else if (f >= 122 && f < 142) {
        final dx = -120.0 + (f - 122) * 12.0;
        await mouse.moveTo(rowPos + Offset(dx, 0));
      }
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 5. Radar Peer Discovery & Active Flowing Transfer Arcs
  // -------------------------------------------------------------------------
  testWidgets('Record 05_radar_peer_discovery (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('05_radar_peer_discovery');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    const p1 = SpanDialPeer(
      id: '192.168.1.40',
      alias: 'MacBook-Pro',
      ip: '192.168.1.40',
      platform: 'macos',
      latencyMs: 3,
      hasTls: true,
      trusted: true,
    );
    const p1Active = SpanDialPeer(
      id: '192.168.1.40',
      alias: 'MacBook-Pro',
      ip: '192.168.1.40',
      platform: 'macos',
      latencyMs: 3,
      hasTls: true,
      trusted: true,
      transferProgress: 0.62,
    );
    const p2 = SpanDialPeer(
      id: '192.168.1.55',
      alias: 'Pixel-9-Pro',
      ip: '192.168.1.55',
      platform: 'android',
      latencyMs: 9,
      hasTls: true,
    );
    const p3 = SpanDialPeer(
      id: '192.168.1.88',
      alias: 'Studio-Linux',
      ip: '192.168.1.88',
      platform: 'linux',
      latencyMs: 16,
      hasTls: true,
    );

    List<SpanDialPeer> peers = const [];
    bool scanning = true;

    Widget buildRadar() => RepaintBoundary(
          key: key,
          child: _appShell(
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: LbGlass(
                  cut: LbCutSize.lg,
                  padding: const EdgeInsets.all(20),
                  child: RadarView(
                    online: true,
                    scanning: scanning,
                    height: 440,
                    peers: peers,
                    listeningHint: 'Scanning local network on :53317…',
                  ),
                ),
              ),
            ),
          ),
        );

    for (var f = 0; f < 150; f++) {
      if (f == 0) {
        await tester.pumpWidget(buildRadar());
      } else if (f == 32) {
        peers = const [p1];
        await tester.pumpWidget(buildRadar());
      } else if (f == 62) {
        peers = const [p1, p2];
        await tester.pumpWidget(buildRadar());
      } else if (f == 88) {
        peers = const [p1, p2, p3];
        scanning = false;
        await tester.pumpWidget(buildRadar());
      } else if (f == 108) {
        peers = const [p1Active, p2, p3];
        await tester.pumpWidget(buildRadar());
      }
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 6. Active Transfer Progress (LbProgress + Unbounded Speed + Completion Flash)
  // -------------------------------------------------------------------------
  testWidgets('Record 06_transfer_progress (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('06_transfer_progress');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    const totalFrames = 144;

    for (var f = 0; f < totalFrames; f++) {
      final frac = (f / 108.0).clamp(0.0, 1.0);
      final done = frac >= 1.0;
      final prog = 0.16 + 0.84 * frac;
      final speed = done ? 0.0 : (58.4 + math.sin(f * 0.14) * 14.2);
      final sentMb = (1380 * prog).toStringAsFixed(1);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: _appShell(
            Center(
              child: SizedBox(
                width: 780,
                child: LbGlass(
                  cut: LbCutSize.lg,
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const LbFileTile(
                            fileName: '4K_Master_Release_v310.mov',
                            size: 46,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '4K_Master_Release_v310.mov',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  done
                                      ? 'MacBook-Pro · 1.38 GB · SHA-256 verified'
                                      : 'MacBook-Pro · $sentMb MB / 1.38 GB',
                                  style: const TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          LbSpeedReadout(
                            text: done ? '100% DONE' : '${speed.toStringAsFixed(1)} MB/s',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      LbProgress(
                        progress: prog,
                        size: LbProgressSize.large,
                        state: done
                            ? LbProgressState.completed
                            : LbProgressState.active,
                        verifiedMarker: done ? '1.38 GB verified' : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 7. Handshake Approval Dialog (Arc Flow + Countdown Ring + Green Shield Morph)
  // -------------------------------------------------------------------------
  testWidgets('Record 07_handshake_approval (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('07_handshake_approval');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: _appShell(
          Builder(
            builder: (ctx) => Center(
              child: LbButton(
                label: 'Incoming Request',
                onTap: () => showLbHandshakeDialog(
                  context: ctx,
                  localAlias: 'Studio-Desk',
                  peerAlias: 'MacBook-Pro',
                  peerIp: '192.168.1.40',
                  peerPlatform: 'macos',
                  peerShortId: 'MAC42910',
                  encrypted: true,
                  subtitle: 'Wants to send 2 files · 1.42 GB',
                  timeoutSeconds: 30,
                  tr: (k) => switch (k) {
                    'allow' => 'Allow',
                    'decline' => 'Decline',
                    'encrypted' => 'TLS 1.3',
                    _ => k,
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(kFrameDt);

    for (var f = 0; f < 132; f++) {
      if (f == 8) {
        await tester.tap(find.text('Incoming Request'));
      } else if (f == 92) {
        final allowBtn = find.textContaining('Allow');
        if (allowBtn.evaluate().isNotEmpty) {
          await tester.tap(allowBtn.first);
        }
      }
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });

  // -------------------------------------------------------------------------
  // 8. Toast Notification (Bottom Spring Entry + Duration Drain + 140ms Exit)
  // -------------------------------------------------------------------------
  testWidgets('Record 08_toast_notification (60fps)', (tester) async {
    tester.view.physicalSize = const Size(kVidW * 1.0, kVidH * 1.0);
    tester.view.devicePixelRatio = 1.0;
    LbClock.instance.setEffectsDisabled(false);
    LbClock.instance.setWindowFocused(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    addTearDown(() {
      LbClock.instance.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rec = _VideoRecorder('08_toast_notification');
    await tester.runAsync(rec.start);

    final key = GlobalKey();
    const totalFrames = 114; // 1.9s @ 60fps

    for (var f = 0; f < totalFrames; f++) {
      double slideY = 0;
      double alpha = 1.0;
      double prog = 1.0;
      if (f < 18) {
        // Spring entry from bottom
        final u = f / 18.0;
        final ease = 1.0 - math.pow(1.0 - u, 4).toDouble();
        slideY = (1.0 - ease) * 44.0;
        alpha = ease.clamp(0.0, 1.0);
      } else if (f < 96) {
        // Timer bar drains smoothly
        prog = (1.0 - (f - 18) / 78.0).clamp(0.0, 1.0);
      } else {
        // 140ms crisp exit
        final u = ((f - 96) / 14.0).clamp(0.0, 1.0);
        slideY = u * 24.0;
        alpha = (1.0 - u).clamp(0.0, 1.0);
        prog = 0.0;
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: _appShell(
            Stack(
              fit: StackFit.expand,
              children: [
                const Center(
                  child: LbEmptyState(
                    icon: PhosphorIconsFill.shieldCheck,
                    title: 'Transfer complete',
                    subtitle: '4K_Master_Release_v310.mov saved and verified with SHA-256.',
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 28,
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(0, slideY),
                      child: Opacity(
                        opacity: alpha,
                        child: LbToastBanner(
                          message: '4K_Master_Release_v310.mov verified with SHA-256',
                          kind: LbToastKind.success,
                          progress: prog,
                          actionLabel: 'Show',
                          onAction: () {},
                          onDismiss: () {},
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(kFrameDt);
      await rec.captureFrame(tester, key);
    }
    await tester.runAsync(rec.finish);
  });
}
