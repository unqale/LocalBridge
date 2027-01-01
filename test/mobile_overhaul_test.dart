import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:localbridge/main.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';

Future<void> _saveRepaintBoundary(
  WidgetTester tester,
  GlobalKey key,
  String relPath,
) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 2.0);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final f = File(relPath);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bd!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    LbClock.instance.setWindowFocused(false);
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
  });

  group('Android / Mobile Glass Shield Overhaul Verification', () {
    test('All 6 new mobile & UX settings localize cleanly across all 6 languages', () {
      const keys = [
        'keepScreenAwake',
        'keepScreenAwakeDesc',
        'floatingMobileDock',
        'floatingMobileDockDesc',
        'swipeNavigation',
        'swipeNavigationDesc',
        'showSpeedGraph',
        'showSpeedGraphDesc',
        'autoCopyReceivedText',
        'autoCopyReceivedTextDesc',
        'wifiOnlyGuard',
        'wifiOnlyGuardDesc',
        'hapticStrength',
        'hapticStrengthDesc',
        'hapticOff',
        'hapticLight',
        'hapticCrisp',
        'wifiGuardBlocked',
        'mobileQuickHub',
      ];
      for (final lang in AppLang.values) {
        final s = Settings()..language = lang;
        for (final k in keys) {
          final v = s.tr(k);
          expect(v, isNot(equals(k)), reason: 'Missing "$k" in ${lang.name}');
          expect(v.trim(), isNotEmpty);
        }
      }
    });

    test('All 6 new settings persist and reset cleanly', () async {
      final tmp = await Directory.systemTemp.createTemp('lb_mobile_settings_');
      try {
        Future<void> waitForSavedValue(bool value) async {
          final file = File('${tmp.path}/settings.json');
          for (var n = 0; n < 100; n++) {
            try {
              if (jsonDecode(await file.readAsString())['keepScreenAwake'] == value) return;
            } on FileSystemException {
              // The first atomic rename may still be pending.
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          fail('Settings write did not finish');
        }

        final s1 = Settings()..defaultStorageDirectory = tmp;
        s1.update(() {
          s1.keepScreenAwake = false;
          s1.floatingMobileDock = false;
          s1.swipeNavigation = false;
          s1.showSpeedGraph = false;
          s1.autoCopyReceivedText = true;
          s1.wifiOnlyGuard = true;
          s1.hapticStrength = 2;
        }, storageDirectory: tmp);
        await waitForSavedValue(false);

        final s2 = Settings()..defaultStorageDirectory = tmp;
        await s2.load();
        expect(s2.keepScreenAwake, isFalse);
        expect(s2.floatingMobileDock, isFalse);
        expect(s2.swipeNavigation, isFalse);
        expect(s2.showSpeedGraph, isFalse);
        expect(s2.autoCopyReceivedText, isTrue);
        expect(s2.wifiOnlyGuard, isTrue);
        expect(s2.hapticStrength, equals(2));

        s2.reset();
        await waitForSavedValue(true);
        expect(s2.keepScreenAwake, isTrue);
        expect(s2.floatingMobileDock, isTrue);
        expect(s2.swipeNavigation, isTrue);
        expect(s2.showSpeedGraph, isTrue);
        expect(s2.autoCopyReceivedText, isFalse);
        expect(s2.wifiOnlyGuard, isFalse);
        expect(s2.hapticStrength, equals(1));
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    testWidgets(
      'Mobile Dock places Send button DEAD CENTER with symmetrical 2-Left / 2-Right tabs and captures 390x844 mobile UI screenshots',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final settings = Settings()
          ..bootAnim = 0
          ..startOnline = false
          ..themeMode = ThemeMode.dark
          ..floatingMobileDock = true
          ..language = AppLang.turkish;

        final capKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: capKey,
            child: LocalBridgeApp(settings: settings),
          ),
        );
        await tester.pump(const Duration(milliseconds: 280));

        // 1. Verify symmetrical 2-Left · DEAD-CENTER Send · 2-Right geometry!
        final homeRect = tester.getRect(find.byKey(const ValueKey('mobile-nav-home')));
        final devRect = tester.getRect(find.byKey(const ValueKey('mobile-nav-global')));
        final sendRect = tester.getRect(find.byKey(const ValueKey('mobile-nav-send')));
        final shareRect = tester.getRect(find.byKey(const ValueKey('mobile-nav-sharing')));
        final moreRect = tester.getRect(find.byKey(const ValueKey('mobile-nav-more')));

        expect(homeRect.center.dx, lessThan(devRect.center.dx));
        expect(devRect.center.dx, lessThan(sendRect.center.dx));
        expect(sendRect.center.dx, lessThan(shareRect.center.dx));
        expect(shareRect.center.dx, lessThan(moreRect.center.dx));
        // Mathematical center check: Send button center within 1.5px of 390/2 = 195px!
        expect((sendRect.center.dx - 195.0).abs(), lessThanOrEqualTo(1.5));

        // Verify Mobile Top Bar controls
        expect(find.byKey(const ValueKey('mobile-top-bar')), findsOneWidget);
        expect(find.byKey(const ValueKey('mobile-nav-chat')), findsOneWidget);
        expect(find.byKey(const ValueKey('mobile-theme-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('mobile-settings-btn')), findsOneWidget);

        // Capture Mobile Home Dark (390x844)
        await _saveRepaintBoundary(
          tester,
          capKey,
          'screenshots_glass/mobile_home_dark_390.png',
        );

        // Open Mobile Settings -> Appearance (tab 1) and capture
        await tester.tap(find.byKey(const ValueKey('mobile-settings-btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(SettingsPage), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-search-field')), findsOneWidget);

        final appCat = find.byKey(const ValueKey('settings-cat-1'));
        expect(appCat, findsOneWidget);
        await tester.tap(appCat);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await _saveRepaintBoundary(
          tester,
          capKey,
          'screenshots_glass/mobile_settings_appearance_390.png',
        );

        // Open Mobile More Sheet and verify clean Glass Hub layout
        await tester.tap(find.byKey(const ValueKey('mobile-nav-more')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await _saveRepaintBoundary(
          tester,
          capKey,
          'screenshots_glass/mobile_more_sheet_390.png',
        );
        Navigator.of(tester.element(find.byType(SettingsPage))).pop();
        await tester.pump(const Duration(milliseconds: 250));

        // Switch to Light mode via Mobile Top Bar Theme button & capture Home Light
        await tester.tap(find.byKey(const ValueKey('mobile-nav-home')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('mobile-theme-btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 420));
        await _saveRepaintBoundary(
          tester,
          capKey,
          'screenshots_glass/mobile_home_light_390.png',
        );

        // Toggle Floating Dock OFF -> verify Edge-to-Edge dock also renders with 0 overflows
        settings.update(() => settings.floatingMobileDock = false);
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
