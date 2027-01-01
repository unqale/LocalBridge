import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';

class _RadarTestService extends DropService {
  _RadarTestService() : super(Settings());

  @override
  Future<void> scan({bool full = true, bool auto = false}) async {
    scanning = true;
    notifyListeners();
  }

  void finishScan() {
    scanning = false;
    notifyListeners();
  }
}

class _ChatTestService extends DropService {
  _ChatTestService() : super(Settings());
  final approval = Completer<({Device? device, String? error})>();
  String? sentText;

  @override
  Future<({Device? device, String? error})> connectChat(Device device) =>
      approval.future;

  @override
  Future<bool> sendChatMessage(Device? target, String text) async {
    sentText = text;
    return true;
  }
}

void main() {
  testWidgets('Startup covers the app and uses undecorated text', (tester) async {
    final settings = Settings()
      ..bootAnim = 1 // Short (1.2s)
      ..startOnline = false;
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(LocalBridgeApp(settings: settings));
    await tester.pump();

    final splash = find.byKey(const ValueKey('launch-screen'));
    expect(splash, findsOneWidget);
    expect(tester.getSize(splash), const Size(800, 600));
    final text = find.descendant(of: splash, matching: find.textContaining(kAppName));
    expect(tester.widget<Text>(text.first).style!.decoration, TextDecoration.none);
    // Advance through short 1.2s startup + 320ms exit fly-to-titlebar
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(splash, findsNothing);
    expect(find.byType(HomeDashboardPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Startup uses brief 600ms static scene when reduced motion is enabled', (tester) async {
    final settings = Settings()..startOnline = false;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(LocalBridgeApp(settings: settings));
    await tester.pump();
    expect(find.byKey(const ValueKey('launch-screen')), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('launch-screen')), findsNothing);
    expect(find.byType(HomeDashboardPage), findsOneWidget);
  });

  testWidgets('Aurora backdrop renders cleanly and respects Lite Mode',
      (tester) async {
    final settings = Settings()
      ..bootAnim = 0
      ..startOnline = false;
    await tester.pumpWidget(LocalBridgeApp(settings: settings));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(LbAuroraBackdrop), findsWidgets);

    settings.update(() => settings.liteMode = true);
    await tester.pump();
    expect(find.byType(LbAuroraBackdrop), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop sidebar navigates cleanly and renders History empty state',
      (tester) async {
    final settings = Settings()
      ..bootAnim = 0
      ..startOnline = false;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(LocalBridgeApp(settings: settings));
    await tester.pump(const Duration(milliseconds: 300));

    final historyTab = find.byKey(const ValueKey('sidebar-nav-7'));
    expect(historyTab, findsOneWidget);
    await tester.tap(historyTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(HistoryPage), findsOneWidget);
    expect(find.text(settings.tr('noHistory')), findsOneWidget);
  });

  testWidgets('Release notes dialog displays v3.1.0 changelog cleanly',
      (tester) async {
    final settings = Settings()..language = AppLang.turkish;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          return TextButton(
            onPressed: () => showChangelog(context, settings),
            child: const Text('Open changelog'),
          );
        }),
      ),
    ));
    await tester.tap(find.text('Open changelog'));
    await tester.pumpAndSettle();

    expect(find.textContaining('3.1.0'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Main pages fit a short Windows window at increased text size',
      (tester) async {
    final settings = Settings()
      ..bootAnim = 0
      ..startOnline = false
      ..textScale = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final size in [const Size(800, 600), const Size(1024, 600)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(LocalBridgeApp(settings: settings, key: ValueKey(size)));
      await tester.pump(const Duration(milliseconds: 300));
      for (final idx in [1, 2, 3, 4, 5, 6, 7, 8, 0]) {
        final tab = find.byKey(ValueKey('sidebar-nav-$idx'));
        await tester.ensureVisible(tab);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(tab);
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: '$size tab $idx');
      }
    }
  });

  testWidgets('Language changes the navigation and Desk Code card', (tester) async {
    final settings = Settings()
      ..bootAnim = 0
      ..startOnline = false;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(LocalBridgeApp(settings: settings));
    await tester.pump(const Duration(milliseconds: 300));
    for (final (lang, _, code) in [
      (AppLang.german, 'Geräte', 'Dein Desk Code'),
      (AppLang.spanish, 'Dispositivos', 'Tu Desk Code'),
      (AppLang.french, 'Appareils', 'Votre Desk Code'),
    ]) {
      settings.update(() => settings.language = lang);
      await tester.pump();
      expect(find.text(settings.tr('navGlobalConnect')), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-4')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text(code), findsWidgets);
    }
  });

  testWidgets('SpanDial selects a real device and sends actions to that device', (tester) async {
    final service = _RadarTestService();
    service.online = true;
    service.serverUp = true;
    final device = Device('Studio laptop', '192.168.1.28', 'windows');
    service.devices[service.addressOf(device)] = device;
    Device? chatTarget;
    Device? fileTarget;
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(service.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: service,
          builder: (context, _) => DevicesPage(
            svc: service,
            onSend: (target) => fileTarget = target,
            onChat: (target) => chatTarget = target,
            onShare: () {},
            onConnect: (_) {},
          ),
        ),
      ),
    ));
    expect(find.byType(SpanDial), findsOneWidget);
    expect(find.text('Studio laptop'), findsWidgets);
    await tester.tap(find.text('Studio laptop').first);
    await tester.pump();
    await tester.tap(find.text(service.cfg.tr('send')).first);
    await tester.pump();
    expect(fileTarget, same(device));
    await tester.tap(find.text(service.cfg.tr('bridgeChat')).first);
    await tester.pump();
    expect(chatTarget, same(device));
  });

  testWidgets('Home SpanDial stays interactive in Lite Mode and respects visibility settings', (tester) async {
    final service = _RadarTestService();
    service.online = true;
    service.serverUp = true;
    final phone = Device('Test phone', '192.168.1.20', 'android');
    service.devices[service.addressOf(phone)] = phone;
    service.cfg.liteMode = true;
    addTearDown(service.dispose);
    tester.view.physicalSize = const Size(390, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var reduceMotion = false;
    Future<void> render() => tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: reduceMotion),
        child: Scaffold(
          body: HomeDashboardPage(
            svc: service, unreadChats: 0, onSendFiles: () {}, onSendToDevice: (_) {},
            onOpenQrShare: () {}, onCreateLink: () {}, onAddDevice: () {},
            onOpenChat: (_) {}, onOpenHistory: () {},
            onOpenSettings: () {}, onOpenDevices: () {},
          ),
        ),
      ),
    ));
    final dial = find.byType(SpanDial);
    await render();
    expect(dial, findsOneWidget);
    expect(find.byTooltip('Test phone (192.168.1.20)'), findsWidgets);

    service.cfg.compactHeader = true;
    await render();
    expect(dial, findsNothing);
    service.cfg.compactHeader = false;
    service.cfg.showRadar = false;
    await render();
    expect(dial, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nearby chat accepts a draft and sends after approval', (tester) async {
    final svc = _ChatTestService();
    final device = Device('Android', '192.168.0.8', 'android');
    final address = svc.addressOf(device);
    svc.devices[address] = device;
    addTearDown(svc.dispose);
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BridgeChatPage(
          svc: svc, address: address, onTargetChanged: (_) {}, onSendFiles: (_) {},
        ),
      ),
    ));
    final input = find.byType(TextField);
    expect(input.hitTestable(), findsOneWidget);
    await tester.enterText(input, 'Hello Android');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text(svc.cfg.tr('chatApprovalPending')), findsOneWidget);
    expect(svc.sentText, isNull);
    svc.approval.complete((device: device, error: null));
    await tester.pump();
    expect(svc.sentText, 'Hello Android');
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
  });

  testWidgets(
    'LocalBridge 3.0.6 boots and renders radar, navigation, sidebar statistics, and pages',
    (WidgetTester tester) async {
      final settings = Settings()
        ..bootAnim = 0
        ..startOnline = false;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump(const Duration(milliseconds: 300));

      // Verify navigation & Home dashboard
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Devices'), findsWidgets);
      expect(find.text('Sharing'), findsWidgets);
      expect(find.text('QR Share'), findsWidgets);
      expect(find.text('Global Connect'), findsWidgets);
      expect(find.text('Transfers'), findsWidgets);
      expect(find.text('Bridge Chat'), findsWidgets);
      expect(find.text('History'), findsWidgets);
      expect(find.text('Settings'), findsWidgets);

      final sidebar = find.byKey(const ValueKey('desktop-sidebar'));
      expect(sidebar, findsOneWidget);
      expect(tester.getTopLeft(sidebar).dy, lessThan(55));
      expect(
        find.descendant(of: sidebar, matching: find.text('LocalBridge · 5ratis & unqale')),
        findsOneWidget,
      );

      final stats = find.byKey(const ValueKey('sidebar-statistics'));
      expect(stats, findsOneWidget);
      expect(find.descendant(of: stats, matching: find.text('NEAR')), findsOneWidget);
      settings.update(() => settings.showRailStats = false);
      await tester.pump();
      expect(stats, findsNothing);
      settings.update(() => settings.showRailStats = true);
      await tester.pump();
      expect(stats, findsOneWidget);

      // Navigate to Global Connect page
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-4')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(GlobalConnectPage), findsOneWidget);

      // Navigate to Transfers page
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-5')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(GlobalTransferPage), findsOneWidget);

      // Navigate to Bridge Chat page
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-6')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(BridgeChatPage), findsOneWidget);

      // Navigate to History page
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-7')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HistoryPage), findsOneWidget);

      // Navigate to Settings page
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-8')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SettingsPage), findsOneWidget);
    },
  );

  test('DropService.scan(full: true) runs background Isolate without closure capture error',
      () async {
    final settings = Settings()
      ..scanSpeed = 2
      ..autoScan = false;
    final service = DropService(settings);
    addTearDown(service.dispose);
    service.online = true;
    await service.scan(full: true);
    expect(service.status, isNot(contains('Scan error')));
    expect(service.status, isNot(contains('unsendable')));
  });
}
