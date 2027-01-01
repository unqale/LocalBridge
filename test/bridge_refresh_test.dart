import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localbridge/ui/foundation/lb_clock.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/ui/shell/local_device_panel.dart';

class _RealHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('What’s New keeps both 3.1 previews in release order', () {
    expect(kChangelog.first.version, kVersion);
    expect(kChangelog[1].version, '3.1.0-beta.1');
    for (final language in AppLang.values) {
      expect(kChangelog.first.lines(language).join(), contains('Defender'));
      expect(kChangelog[1].lines(language).join(), contains('ClamAV'));
    }
  });
  testWidgets('Protocol panel fits narrow Turkish screens', (tester) async {
    final service = DropService(Settings()..language = AppLang.turkish);
    addTearDown(service.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      SizedBox(width: 260, child: SingleChildScrollView(child:
        ProtocolPanel(service: service))))));
    expect(find.text('Bağlantı protokolleri'), findsOneWidget);
    expect(find.text('HTTPS / TLS'), findsOneWidget);
    expect(find.text('QR / HTTP'), findsOneWidget);
    expect(find.text('WebSocket'), findsOneWidget);
    expect(find.text('Cihaz keşfi'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'Protect Mode settings persist without overwriting preferences',
    () async {
      final dir = await Directory.systemTemp.createTemp('bridge-policy-');
      addTearDown(() => dir.delete(recursive: true));
      final s = Settings()..defaultStorageDirectory = dir;
      s.update(() {
        s.autoAccept = true;
        s.autoAcceptTrusted = true;
        s.protectMode = true;
        s.requireIncomingTls = true;
        s.blockRiskyFiles = true;
      });
      for (
        var n = 0;
        n < 100 && !File('${dir.path}/settings.json').existsSync();
        n++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final loaded = Settings()..defaultStorageDirectory = dir;
      await loaded.load();
      expect(loaded.protectMode, isTrue);
      expect(loaded.requireIncomingTls, isTrue);
      expect(loaded.allowAuto, isFalse);
      expect(loaded.allowTrustedAuto, isFalse);
      for (final name in [
        'foo.Ps1',
        'a.exe. ',
        'a.bat',
        'update.apk',
        'report.pdf.lnk',
      ]) {
        expect(loaded.blocksName(name), isTrue);
      }
      expect(loaded.blocksName('a.txt'), isFalse);
      loaded.protectMode = false;
      expect(loaded.allowAuto, true);
      expect(loaded.allowTrustedAuto, true);
      expect(loaded.blocksName('file.apk'), true);
      loaded.blockRiskyFiles = false;
      expect(loaded.blocksName('file.apk'), false);
    },
  );

  test(
    'Internet page is bundled and served only to the local browser',
    () async {
      final u = await openBridgePage();
      expect(u.host, '127.0.0.1');
      final c = _RealHttp().createHttpClient(null);
      addTearDown(() => c.close(force: true));
      final bad = await (await c.getUrl(u.replace(path: '/'))).close();
      expect(bad.statusCode, 404);
      await bad.drain<void>();
      final response = await (await c.getUrl(u)).close();
      expect(response.statusCode, 200);
      expect(
        await response.transform(utf8.decoder).join(),
        contains('RTCPeerConnection'),
      );
    },
  );

  testWidgets('Empty radar ticks between ambient frames', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
        RadarView(peers: [], online: true))));
    await tester.pump(const Duration(milliseconds: 16));
    final before = LbClock.instance.seconds;
    await tester.pump(const Duration(milliseconds: 16));
    expect(LbClock.instance.seconds, greaterThan(before));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Large Windows drop has one compact transparent dialog', (tester) async {
    tester.view.physicalSize = const Size(2450, 1380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cfg = Settings()..bootAnim = 0..startOnline = false;
    await tester.pumpWidget(LocalBridgeApp(settings: cfg));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('title-live-clock')), findsOneWidget);
    expect(find.byKey(const ValueKey('title-theme-btn')), findsNothing);
    await tester.runAsync(() async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'localbridge/window',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onFilesDropped', [File('pubspec.yaml').absolute.path])),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final dialog = find.byKey(const ValueKey('staging-dialog'));
    expect(tester.widget<Dialog>(dialog).backgroundColor, Colors.transparent);
    final plate = find.descendant(of: dialog, matching: find.byType(Material)).first;
    expect(tester.getSize(plate).width, lessThanOrEqualTo(560));
    expect(tester.getSize(plate).height, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }, skip: !Platform.isWindows);

  for (final w in [320, 390, 1024, 1366]) {
    testWidgets('Home and internet guide at $w', (tester) async {
      tester.view.physicalSize = Size(w.toDouble(), 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cfg = Settings()
        ..bootAnim = 0
        ..startOnline = false
        ..language = AppLang.turkish;
      await tester.pumpWidget(LocalBridgeApp(settings: cfg));
      await tester.pump(const Duration(milliseconds: 400));
      final home = find.byType(HomeDashboardPage);
      final svc = tester.widget<HomeDashboardPage>(home).svc;
      svc.online = true;
      svc.serverUp = true;
      for (var i = 0; i < 5; i++) {
        final d = Device('Tablet $i', '192.168.2.${i + 1}', 'android');
        svc.devices[svc.addressOf(d)] = d;
      }
      tester.element(home).markNeedsBuild();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(DeviceLedgerRow), findsNWidgets(5));
      expect(find.byType(LocalDevicePanel), findsNothing);
      expect(find.byKey(const ValueKey('sidebar-nav-1')), findsNothing);
      expect(tester.takeException(), isNull);
      final protect = find.byKey(const ValueKey('protect-mode'));
      await tester.ensureVisible(protect);
      await tester.pump();
      await tester.tap(protect);
      await tester.pump(const Duration(milliseconds: 400));
      expect(cfg.protectMode, true);
      await tester.tap(
        find.byKey(ValueKey(w < 720 ? 'mobile-nav-global' : 'nav-item-4')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const ValueKey('open-internet')), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (w == 1366) {
        await tester.tap(find.byKey(const ValueKey('nav-item-8')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(cfg.tr('settingsCatSecurity')).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Riskli uzantıları engelle'), findsWidgets);
        await tester.ensureVisible(protect);
        await tester.pump();
        await tester.tap(protect);
        await tester.pump(const Duration(milliseconds: 400));
        expect(cfg.protectMode, false);
        expect(find.byType(SecurityCenter),findsOneWidget);
        await tester.ensureVisible(find.text(cfg.tr('appearance')).first);
        await tester.pump();
        await tester.tap(find.text(cfg.tr('appearance')).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds:500));
        expect(find.text('Theme Studio'), findsOneWidget);
        expect(find.text('Onyx'), findsOneWidget);
        expect(find.text('Carbon'), findsOneWidget);
        expect(tester.takeException(),isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
