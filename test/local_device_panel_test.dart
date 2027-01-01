import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:localbridge/main.dart';
import 'package:localbridge/services/local_device_monitor.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';
import 'package:localbridge/ui/shell/local_device_panel.dart';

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

LocalDeviceMonitor _makeFakeMonitor({
  LocalDeviceFormFactor formFactor = LocalDeviceFormFactor.desktop,
  double cpu = 24.0,
  double ram = 61.0,
  int usedGb = 19,
  int totalGb = 32,
}) {
  const gb = 1024 * 1024 * 1024;
  final isLaptop = formFactor == LocalDeviceFormFactor.laptop;
  return LocalDeviceMonitor(
    pollInterval: const Duration(seconds: 30),
    allowInTests: true,
    specsLoader: () async => LocalDeviceSpecs(
      cpuName: isLaptop
          ? 'Intel Core Ultra 7 155H'
          : 'AMD Ryzen 9 7950X 16-Core Processor',
      logicalCores: isLaptop ? 22 : 32,
      gpuName: isLaptop
          ? 'Intel Arc Graphics'
          : 'NVIDIA GeForce RTX 4080 SUPER',
      totalRamBytes: totalGb * gb,
      osName: 'Windows 11 Pro 24H2 (Build 26100)',
      architecture: 'x86_64 (64-bit)',
      formFactor: formFactor,
      loaded: true,
    ),
    telemetryLoader: () async => LocalDeviceTelemetry(
      cpuPercent: cpu,
      ramPercent: ram,
      usedRamBytes: usedGb * gb,
      totalRamBytes: totalGb * gb,
    ),
  );
}

DropService _buildService({
  required AppLang lang,
  required ThemeMode themeMode,
  bool amoled = false,
  String alias = 'Windows-464',
}) {
  final cfg = Settings()
    ..deviceName = alias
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
    ..add('192.168.11.9');
  return svc;
}

Widget _buildShellWithPanel({
  required GlobalKey boundaryKey,
  required DropService svc,
  required LocalDeviceMonitor monitor,
  required Size size,
  required ThemeMode mode,
  bool amoled = false,
  bool railMode = false,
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

  return RepaintBoundary(
    key: boundaryKey,
    child: MaterialApp(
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LbSidebar(
                          activeTab: 0,
                          onSelectTab: (_) {},
                          deviceAlias: svc.alias,
                          localIpPort: '192.168.11.9:53317',
                          online: svc.online,
                          onTogglePower: () {},
                          railMode: railMode,
                          showStats: true,
                          nearbyCount: 0,
                          sentCount: 0,
                          receivedCount: 0,
                          unreadChats: 0,
                          pendingQrApprovals: 0,
                          tr: svc.cfg.tr,
                          onOpenAbout: () {},
                          deviceMonitor: monitor,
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
    LbClock.instance.setWindowVisible(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
    await _loadFonts();
  });

  tearDown(() {
    LbClock.instance.setWindowVisible(true);
    LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
  });

  group('Local Device Panel — Parsing & L10n', () {
    test('parseLocalEndpoint splits IP and Port cleanly without inventing data', () {
      expect(parseLocalEndpoint('192.168.11.9:53317'),
          (ip: '192.168.11.9', port: '53317'));
      expect(parseLocalEndpoint(':53317'), (ip: '', port: '53317'));
      expect(parseLocalEndpoint('192.168.11.9'), (ip: '192.168.11.9', port: ''));
      expect(parseLocalEndpoint('  '), (ip: '', port: ''));
    });

    test('All 13 Local Device Panel strings exist in all 6 languages', () {
      const keys = [
        'deviceSpecsTitle',
        'deviceFormDesktop',
        'deviceFormLaptop',
        'specProcessor',
        'specGraphics',
        'specMemory',
        'specOs',
        'specArch',
        'copyIpOnly',
        'copyPortOnly',
        'copyFullAddress',
        'copyAllSpecs',
        'specThreads',
      ];
      for (final lang in AppLang.values) {
        final cfg = Settings()..language = lang;
        for (final key in keys) {
          final val = cfg.tr(key);
          expect(val, isNotEmpty, reason: 'Empty $key in ${lang.name}');
          expect(val, isNot(equals(key)), reason: 'Key leak $key in ${lang.name}');
        }
      }
    });
  });

  group('LocalDeviceMonitor — Real Visibility-Aware Lifecycle', () {
    test('Halts polling immediately when hidden, paused, or detached; caches specs once', () async {
      var specsCalls = 0;
      var telemetryCalls = 0;

      final monitor = LocalDeviceMonitor(
        pollInterval: const Duration(milliseconds: 80),
        allowInTests: true,
        specsLoader: () async {
          specsCalls++;
          return const LocalDeviceSpecs(
            cpuName: 'AMD Ryzen 7 7800X3D',
            logicalCores: 16,
            gpuName: 'NVIDIA GeForce RTX 4070 Ti',
            totalRamBytes: 32 * 1024 * 1024 * 1024,
            osName: 'Windows 11 Pro 24H2',
            architecture: 'x86_64 (64-bit)',
            formFactor: LocalDeviceFormFactor.desktop,
            loaded: true,
          );
        },
        telemetryLoader: () async {
          telemetryCalls++;
          return const LocalDeviceTelemetry(
            cpuPercent: 18.5,
            ramPercent: 52.0,
            usedRamBytes: 16 * 1024 * 1024 * 1024,
            totalRamBytes: 32 * 1024 * 1024 * 1024,
          );
        },
      );

      expect(monitor.isPolling, isFalse);

      // Attach while visible -> loads specs once and begins polling
      monitor.attach();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(monitor.isPolling, isTrue);
      expect(specsCalls, 1);
      expect(telemetryCalls, greaterThanOrEqualTo(1));
      expect(monitor.specs.cpuName, 'AMD Ryzen 7 7800X3D');
      expect(monitor.telemetry.cpuPercent, 18.5);

      // Hide window -> polling stops immediately, no more telemetry samples
      LbClock.instance.setWindowVisible(false);
      expect(monitor.isPolling, isFalse);
      final countWhileHidden = telemetryCalls;
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(telemetryCalls, countWhileHidden);

      // Restore window -> resumes polling without re-fetching cached specs
      LbClock.instance.setWindowVisible(true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(monitor.isPolling, isTrue);
      expect(specsCalls, 1);

      // Pause app lifecycle -> stops polling immediately
      LbClock.instance.setAppLifecycle(AppLifecycleState.paused);
      expect(monitor.isPolling, isFalse);
      LbClock.instance.setAppLifecycle(AppLifecycleState.resumed);
      expect(monitor.isPolling, isTrue);

      // Detach (rail mode / unmount) -> stops polling cleanly
      monitor.detach();
      expect(monitor.isPolling, isFalse);
      expect(monitor.isAttached, isFalse);

      monitor.dispose();
    });
  });

  group('LocalDevicePanel — Interaction, Copy Granularity & No Specs Dialog', () {
    testWidgets('Separate IP, Port, and Full copy + no Specs modal + Rail detach', (tester) async {
      final copiedLog = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedLog.add(args['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final monitor = _makeFakeMonitor(
        formFactor: LocalDeviceFormFactor.desktop,
        cpu: 24,
        ram: 61,
      );
      addTearDown(monitor.dispose);

      var powerToggles = 0;
      var railMode = false;
      final cfg = Settings()..language = AppLang.turkish;
      final tokens = LbTokens.fromAccent(kLbDefaultAccent, Brightness.dark);

      late StateSetter hostSetState;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLbThemeData(tokens),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                hostSetState = setState;
                return SizedBox(
                  width: railMode ? 64 : 220,
                  child: LocalDevicePanel(
                    alias: 'Windows-464',
                    ipPort: '192.168.11.9:53317',
                    online: true,
                    railMode: railMode,
                    onTogglePower: () => powerToggles++,
                    tr: cfg.tr,
                    monitor: monitor,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Desktop illustration & telemetry visible
      expect(find.byKey(const ValueKey('local-device-art-desktop')), findsOneWidget);
      expect(find.text('Windows-464'), findsOneWidget);
      expect(find.text('24%'), findsOneWidget);
      expect(find.text('61%'), findsOneWidget);
      expect(monitor.isPolling, isTrue);

      // Copy IP only
      await tester.tap(find.byKey(const ValueKey('local-device-copy-ip')));
      await tester.pump();
      expect(copiedLog.last, '192.168.11.9');

      // Copy Port only
      await tester.tap(find.byKey(const ValueKey('local-device-copy-port')));
      await tester.pump();
      expect(copiedLog.last, '53317');

      // Copy Full Address
      await tester.tap(find.byKey(const ValueKey('local-device-copy-full')));
      await tester.pump();
      expect(copiedLog.last, '192.168.11.9:53317');

      // Power pill toggle
      await tester.tap(find.byKey(const ValueKey('sidebar-power-btn')));
      await tester.pump();
      expect(powerToggles, 1);

      expect(find.byKey(const ValueKey('local-device-specs-btn')), findsNothing);
      expect(find.text(cfg.tr('deviceSpecsTitle')), findsNothing);

      // Switch to rail mode -> detaches monitor cleanly (stops polling!)
      hostSetState(() => railMode = true);
      await tester.pump();
      expect(monitor.isPolling, isFalse);

      // Let copy-reset timer expire cleanly before teardown
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Laptop form factor renders distinct laptop illustration', (tester) async {
      final monitor = _makeFakeMonitor(
        formFactor: LocalDeviceFormFactor.laptop,
        cpu: 14,
        ram: 44,
        usedGb: 14,
        totalGb: 32,
      );
      addTearDown(monitor.dispose);
      final cfg = Settings()..language = AppLang.english;
      final tokens = LbTokens.fromAccent(kLbDefaultAccent, Brightness.dark);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLbThemeData(tokens),
          home: Scaffold(
            body: SizedBox(
              width: 220,
              child: LocalDevicePanel(
                alias: 'ThinkPad-X1',
                ipPort: '192.168.11.24:53317',
                online: true,
                railMode: false,
                onTogglePower: () {},
                tr: cfg.tr,
                monitor: monitor,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const ValueKey('local-device-art-laptop')), findsOneWidget);
      expect(find.byKey(const ValueKey('local-device-art-desktop')), findsNothing);
      expect(find.textContaining('Laptop'), findsOneWidget);
      expect(find.text('14%'), findsOneWidget);
      expect(find.text('44%'), findsOneWidget);
    });
  });

  group('LocalDevicePanel — Multi-Theme & Multi-Viewport Visual Audit', () {
    Future<void> runShellScenario(
      WidgetTester tester, {
      required Size size,
      required ThemeMode mode,
      required LocalDeviceFormFactor formFactor,
      required String captureName,
      bool amoled = false,
      bool railMode = false,
      double textScale = 1.0,
      String alias = 'Windows-464',
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final monitor = _makeFakeMonitor(
        formFactor: formFactor,
        cpu: formFactor == LocalDeviceFormFactor.laptop ? 16 : 27,
        ram: formFactor == LocalDeviceFormFactor.laptop ? 48 : 62,
      );
      addTearDown(monitor.dispose);

      final svc = _buildService(
        lang: AppLang.turkish,
        themeMode: mode,
        amoled: amoled,
        alias: alias,
      );
      final key = GlobalKey();

      await tester.pumpWidget(
        _buildShellWithPanel(
          boundaryKey: key,
          svc: svc,
          monitor: monitor,
          size: size,
          mode: mode,
          amoled: amoled,
          railMode: railMode,
          textScale: textScale,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(tester.takeException(), isNull);
      await _maybeCapture(tester, key, captureName);
    }

    testWidgets('Dark Desktop Workstation 1400x900', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1400, 900),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.desktop,
        captureName: '01_dark_desktop_1400x900.png',
      );
    });

    testWidgets('Dark Laptop 1400x900', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1400, 900),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.laptop,
        alias: 'MacBook-Pro',
        captureName: '02_dark_laptop_1400x900.png',
      );
    });

    testWidgets('Light Desktop Workstation 1400x900', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1400, 900),
        mode: ThemeMode.light,
        formFactor: LocalDeviceFormFactor.desktop,
        captureName: '03_light_desktop_1400x900.png',
      );
    });

    testWidgets('AMOLED Desktop Workstation 1400x900', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1400, 900),
        mode: ThemeMode.dark,
        amoled: true,
        formFactor: LocalDeviceFormFactor.desktop,
        captureName: '04_amoled_desktop_1400x900.png',
      );
    });

    testWidgets('Compact Window 1024x640 + 1.3x TextScale (Zero Overflow)', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1024, 640),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.desktop,
        textScale: 1.3,
        captureName: '05_compact_1024x640_130scale.png',
      );
    });

    testWidgets('Rail Mode 800x600 (Zero Overflow)', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(800, 600),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.desktop,
        railMode: true,
        captureName: '06_rail_800x600.png',
      );
    });

    testWidgets('Standard Laptop 1280x800 keeps all nav items visible above fold', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1280, 800),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.laptop,
        alias: 'Laptop-MS1',
        captureName: '08_laptop_1280x800_all_nav_visible.png',
      );
      expect(find.byKey(const ValueKey('sidebar-nav-7')).hitTestable(), findsOneWidget);
    });

    testWidgets('Device panel hidden 1400x900', (tester) async {
      await runShellScenario(
        tester,
        size: const Size(1400, 900),
        mode: ThemeMode.dark,
        formFactor: LocalDeviceFormFactor.desktop,
        captureName: '07_device_panel_dark_1400x900.png',
      );
    });
  });
}
