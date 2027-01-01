import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';

bool _fontsLoaded = false;

Future<void> _loadBundledSpanFonts() async {
  if (_fontsLoaded) return;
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
  _fontsLoaded = true;
}

DropService _buildSeededService({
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

  final d1 = Device('MacBook-Pro', '192.168.1.40', 'macos',
      port: 53317, tlsPort: 53318, deskId: 'MAC42910', latencyMs: 11);
  final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android',
      port: 53317, tlsPort: 53318, deskId: 'PIX99012', latencyMs: 24);
  final d3 = Device('Studio-Linux', '192.168.1.88', 'linux',
      port: 53317, deskId: 'LNX77100');
  svc.devices[svc.addressOf(d1)] = d1;
  svc.devices[svc.addressOf(d2)] = d2;
  svc.devices[svc.addressOf(d3)] = d3;
  cfg.trusted.add('id:MAC42910|MacBook-Pro');

  final now = DateTime(2026, 6, 15, 14, 30);
  svc.history.addAll([
    HistoryItem('design_system_v310.fig', 48200000, true, 'MacBook-Pro', now, null, status: 'completed'),
    HistoryItem('studio_capture_raw.mp4', 1240000000, false, 'Pixel-9-Pro', now.subtract(const Duration(hours: 2)), null, status: 'completed'),
    HistoryItem('release_archive.zip', 84500000, true, 'Studio-Linux', now.subtract(const Duration(days: 1)), null, status: 'failed', errorDetail: 'Peer closed connection'),
  ]);

  svc.share = ShareSession.native(
    token: 'span0123456789abcdef0123456789ab',
    items: [
      QrShareItem(id: 'q1', name: 'brand_kit_v310.pdf', relativePath: 'brand_kit_v310.pdf', size: 12400000),
      QrShareItem(id: 'q2', name: 'hero_render_4k.png', relativePath: 'hero_render_4k.png', size: 8420000),
    ],
    mode: QrShareMode.private,
    pin: '739152',
    requireApproval: true,
  );
  return svc;
}

Widget _wrapGolden(Widget child, {ThemeMode mode = ThemeMode.dark, bool amoled = false}) {
  final tokens = LbTokens.from(
    brightness: mode == ThemeMode.light ? Brightness.light : Brightness.dark,
    seedAccent: kLbDefaultAccent,
    isAmoled: amoled,
  );
  final palette = EditorialPalette.fromSettings(
    brightness: mode == ThemeMode.light ? Brightness.light : Brightness.dark,
    accent: kLbDefaultAccent,
    amoled: amoled,
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildLbThemeData(tokens),
    home: EditorialTheme(
      palette: palette,
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  setUpAll(_loadBundledSpanFonts);

  Future<void> verifyGolden(
    WidgetTester tester,
    Widget widget,
    String fileName, {
    Size size = const Size(1280, 820),
    ThemeMode mode = ThemeMode.dark,
    bool amoled = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapGolden(widget, mode: mode, amoled: amoled));
    await tester.pump(const Duration(milliseconds: 250));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$fileName'),
    );
  }

  group('Span Screen Goldens (§12)', () {
    testWidgets('Home Bridge Console (Dark)', (tester) async {
      final svc = _buildSeededService();
      addTearDown(svc.dispose);
      await verifyGolden(
        tester,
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
        'span_home_dark.png',
      );
    });

    testWidgets('Devices Observatory (Dark)', (tester) async {
      final svc = _buildSeededService();
      addTearDown(svc.dispose);
      await verifyGolden(
        tester,
        DevicesStudioPage(
          svc: svc,
          onSend: (_) {},
          onShare: () {},
          onChat: (_) {},
          onConnect: (_) {},
        ),
        'span_devices_dark.png',
      );
    });

    testWidgets('Transfers Deck (Dark)', (tester) async {
      final svc = _buildSeededService();
      final staging = FileStagingController();
      addTearDown(() {
        staging.dispose();
        svc.dispose();
      });
      await verifyGolden(
        tester,
        GlobalTransferPage(
          svc: svc,
          staging: staging,
          onSend: (_) {},
          onShare: () {},
          onOpenGlobalConnect: () {},
          onOpenQrShare: () {},
        ),
        'span_transfers_dark.png',
      );
    });

    testWidgets('QR Share Console (Dark)', (tester) async {
      final svc = _buildSeededService();
      addTearDown(svc.dispose);
      await verifyGolden(
        tester,
        QrSharePage(svc: svc),
        'span_qr_dark.png',
      );
    });

    testWidgets('History Ledger (Dark)', (tester) async {
      final svc = _buildSeededService();
      addTearDown(svc.dispose);
      await verifyGolden(
        tester,
        HistoryPage(svc: svc),
        'span_history_dark.png',
      );
    });

    testWidgets('Settings Console (Light)', (tester) async {
      final svc = _buildSeededService(themeMode: ThemeMode.light);
      addTearDown(svc.dispose);
      await verifyGolden(
        tester,
        SettingsPage(settings: svc.cfg, svc: svc),
        'span_settings_light.png',
        mode: ThemeMode.light,
      );
    });
  });
}
