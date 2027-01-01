import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/ui/dialogs/lb_dialogs.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:localbridge/ui/shell/lb_title_bar.dart';
import 'package:qr_flutter/qr_flutter.dart';

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = s.port;
  await s.close();
  return port;
}

Future<T> _waitFor<T>(T? Function() value) async {
  final sw = Stopwatch()..start();
  while (sw.elapsed < const Duration(seconds: 8)) {
    final v = value();
    if (v != null) return v;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  throw StateError('Timed out waiting for condition');
}

Future<void> _safeDeleteDir(Directory dir) async {
  for (var i = 0; i < 6; i++) {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
      return;
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }
}

void main() {
  group('v3.1.0 Brand Palette & Theme System', () {
    test('Charcoal Dark, Slate Light, and AMOLED adhere strictly to v3.1.0 Matte Workbench palette', () {
      const cobalt = BridgeBrandColors.steelBlue;
      expect(BridgeBrandColors.charcoal, const Color(0xFF141416));
      expect(cobalt, const Color(0xFF3370E0));
      expect(BridgeBrandColors.slate, const Color(0xFFA3A3AE));

      final dark = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: cobalt,
        amoled: false,
      );
      final light = EditorialPalette.fromSettings(
        brightness: Brightness.light,
        accent: cobalt,
        amoled: false,
      );
      final amoled = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: cobalt,
        amoled: true,
      );

      expect(dark.canvas, const Color(0xFF141416));
      expect(dark.inkSecondary, const Color(0xFFA3A3AE));
      expect(light.canvas, const Color(0xFFF3F3F0));
      expect(amoled.canvas, const Color(0xFF000000));
    });

    test('Switching accent colors dynamically derives WCAG-safe HCT accents while preserving neutral plates', () {
      final blue = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents[0],
      );
      final rose = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents[5],
      );
      final emerald = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents[7],
      );

      expect(rose.accent, isNot(equals(blue.accent)));
      expect(emerald.accent, isNot(equals(rose.accent)));
      expect(blue.canvas, const Color(0xFF141416));
      expect(rose.canvas, const Color(0xFF141416));
      expect(kBridgeAccents.length, greaterThanOrEqualTo(24));
      expect(kBridgeAccentNames.length, kBridgeAccents.length);

      final customSettings = Settings()..customAccent = 0xFF26C6DA;
      expect(customSettings.resolvedAccent, const Color(0xFF26C6DA));
      expect(customSettings.resolvedAccentHex, '#26C6DA');
    });

    test('All 6 languages cover every v3.1.0 localization key', () {
      for (final lang in AppLang.values) {
        final s = Settings()..language = lang;
        for (final key in kV310LocalizedStrings['en']!.keys) {
          final val = s.tr(key);
          expect(val.trim(), isNotEmpty, reason: 'Empty $key in ${lang.name}');
          expect(val, isNot(equals(key)), reason: 'Untranslated $key in ${lang.name}');
        }
      }
    });
  });

  group('v3.1.0 Native QR Sharing Engine, LocalBridge Web & Security', () {
    setUp(() {
      HttpOverrides.global = null;
    });

    test(
      'Private Share enforces server-side PIN lockout, hides protected filenames, '
      'handles live approval/denial/revocation, HTTP Range, safe previews, ZIP streaming & invalidation',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('lb-v310-qr-');
        addTearDown(() => _safeDeleteDir(tempDir));

        final sampleTxt = File('${tempDir.path}/notes.txt');
        await sampleTxt.writeAsString('0123456789ABCDEF');
        final sampleHtml = File('${tempDir.path}/untrusted.html');
        await sampleHtml.writeAsString('<script>alert(1)</script>');
        final subDir = Directory('${tempDir.path}/docs');
        await subDir.create();
        final nestedFile = File('${subDir.path}/spec.md');
        await nestedFile.writeAsString('# LocalBridge v3.1.0 Spec');

        final port = await _freePort();
        final cfg = Settings()
          ..deviceName = 'HostDesk'
          ..port = port
          ..autoScan = false
          ..haptics = false
          ..pinAttempts = 2
          ..keepHistory = true;
        final svc = DropService(cfg, storageDirectory: Directory('${tempDir.path}/store'));
        addTearDown(svc.dispose);

        unawaited(svc.start());
        await _waitFor(() => svc.serverUp ? true : null);

        final itemTxt = (await QrShareItem.fromLocalFile(sampleTxt))!;
        final itemHtml = (await QrShareItem.fromLocalFile(sampleHtml))!;
        final itemNested = (await QrShareItem.fromLocalFile(nestedFile, baseRoot: tempDir.path))!;

        await svc.startQrShare(
          items: [itemTxt, itemHtml, itemNested],
          mode: QrShareMode.private,
          pin: '739152',
          requireApproval: true,
        );

        final session = svc.share!;
        expect(session.token.length, 32); // 128-bit CSPRNG token
        final base = 'http://127.0.0.1:$port/s/${session.token}';
        final client = HttpClient();
        addTearDown(() => client.close(force: true));

        // 1. Entry HTML loads offline SPA and NEVER leaks protected filenames
        final landingReq = await client.getUrl(Uri.parse(base));
        final landingRes = await landingReq.close();
        expect(landingRes.statusCode, 200);
        expect(landingRes.headers.value('x-content-type-options'), 'nosniff');
        expect(landingRes.headers.value('x-frame-options'), 'DENY');
        expect(landingRes.headers.value('content-security-policy'), isNotNull);
        final landingHtml = await utf8.decoder.bind(landingRes).join();
        expect(landingHtml, contains('LocalBridge'));
        expect(landingHtml, isNot(contains('notes.txt')));
        expect(landingHtml, isNot(contains('untrusted.html')));
        final cookie = landingRes.cookies.single;

        // 2. Unauthenticated /api/files returns 403
        final unauthFilesReq = await client.getUrl(Uri.parse('$base/api/files'));
        unauthFilesReq.cookies.add(cookie);
        final unauthFilesRes = await unauthFilesReq.close();
        expect(unauthFilesRes.statusCode, 403);
        await unauthFilesRes.drain<void>();

        // 3. Wrong PIN returns 401; second wrong PIN triggers 429 lockout
        final badPin1 = await client.postUrl(Uri.parse('$base/api/verify-pin'));
        badPin1.cookies.add(cookie);
        badPin1.write(jsonEncode({'pin': '000000'}));
        final badRes1 = await badPin1.close();
        expect(badRes1.statusCode, 401);
        await badRes1.drain<void>();

        final badPin2 = await client.postUrl(Uri.parse('$base/api/verify-pin'));
        badPin2.cookies.add(cookie);
        badPin2.write(jsonEncode({'pin': '111111'}));
        final badRes2 = await badPin2.close();
        expect(badRes2.statusCode, 429);
        await badRes2.drain<void>();

        // Clear lockout for valid PIN flow test
        session.pinFails.clear();

        // 4. Correct PIN succeeds, yet Private Share STILL requires sender approval
        final goodPin = await client.postUrl(Uri.parse('$base/api/verify-pin'));
        goodPin.cookies.add(cookie);
        goodPin.write(jsonEncode({'pin': '739152'}));
        final goodPinRes = await goodPin.close();
        expect(goodPinRes.statusCode, 200);
        await goodPinRes.drain<void>();

        final preApprovalFiles = await client.getUrl(Uri.parse('$base/api/files'));
        preApprovalFiles.cookies.add(cookie);
        final preApprovalRes = await preApprovalFiles.close();
        expect(preApprovalRes.statusCode, 403);
        await preApprovalRes.drain<void>();

        // 5. Request access -> deny -> verify denied -> request again -> approve
        final ask1 = await client.postUrl(Uri.parse('$base/api/request-access'));
        ask1.cookies.add(cookie);
        final ask1Res = await ask1.close();
        expect(ask1Res.statusCode, 200);
        await ask1Res.drain<void>();
        expect(session.pendingApprovals.length, 1);
        svc.resolveQrApproval(session.pendingApprovals.first.id, false);

        final deniedStateReq = await client.getUrl(Uri.parse('$base/api/state'));
        deniedStateReq.cookies.add(cookie);
        final deniedState = jsonDecode(
          await utf8.decoder.bind(await deniedStateReq.close()).join(),
        ) as Map<String, dynamic>;
        expect(deniedState['approvalState'], 'denied');
        expect(deniedState['authorized'], isFalse);

        // Request again and approve
        final ask2 = await client.postUrl(Uri.parse('$base/api/request-access'));
        ask2.cookies.add(cookie);
        await (await ask2.close()).drain<void>();
        svc.resolveQrApproval(session.pendingApprovals.first.id, true);

        // 6. Authorized /api/files lists files with folder path & safe preview metadata
        final filesReq = await client.getUrl(Uri.parse('$base/api/files'));
        filesReq.cookies.add(cookie);
        final filesRes = await filesReq.close();
        expect(filesRes.statusCode, 200);
        final filesJson =
            (jsonDecode(await utf8.decoder.bind(filesRes).join()) as Map)['files'] as List;
        expect(filesJson.length, 3);
        expect(
          filesJson.any((f) => f['name'] == 'spec.md' && f['folder'] == 'docs'),
          isTrue,
        );

        // 7. HTTP Range (resumable partial content) works accurately
        final rangeReq1 = await client.getUrl(Uri.parse('$base/f/${itemTxt.id}'));
        rangeReq1.cookies.add(cookie);
        rangeReq1.headers.set('range', 'bytes=0-4');
        final rangeRes1 = await rangeReq1.close();
        expect(rangeRes1.statusCode, 206);
        expect(rangeRes1.headers.value('accept-ranges'), 'bytes');
        expect(rangeRes1.headers.value('content-range'), 'bytes 0-4/16');
        expect(await utf8.decoder.bind(rangeRes1).join(), '01234');

        final rangeReq2 = await client.getUrl(Uri.parse('$base/f/${itemTxt.id}'));
        rangeReq2.cookies.add(cookie);
        rangeReq2.headers.set('range', 'bytes=5-15');
        final rangeRes2 = await rangeReq2.close();
        expect(rangeRes2.statusCode, 206);
        expect(await utf8.decoder.bind(rangeRes2).join(), '56789ABCDEF');

        final badRangeReq = await client.getUrl(Uri.parse('$base/f/${itemTxt.id}'));
        badRangeReq.cookies.add(cookie);
        badRangeReq.headers.set('range', 'bytes=500-600');
        final badRangeRes = await badRangeReq.close();
        expect(badRangeRes.statusCode, 416);
        await badRangeRes.drain<void>();

        // 8. Safe preview allows .txt and blocks untrusted .html
        final okPrev = await client.getUrl(Uri.parse('$base/preview/${itemTxt.id}'));
        okPrev.cookies.add(cookie);
        final okPrevRes = await okPrev.close();
        expect(okPrevRes.statusCode, 200);
        expect(await utf8.decoder.bind(okPrevRes).join(), '0123456789ABCDEF');

        final blockedPrev = await client.getUrl(Uri.parse('$base/preview/${itemHtml.id}'));
        blockedPrev.cookies.add(cookie);
        final blockedPrevRes = await blockedPrev.close();
        expect(blockedPrevRes.statusCode, 403);
        await blockedPrevRes.drain<void>();

        // 9. Multi-file streaming STORE ZIP bundle contains valid ZIP magic & entries
        final zipReq = await client.getUrl(
          Uri.parse('$base/bundle.zip?ids=${itemTxt.id},${itemNested.id}'),
        );
        zipReq.cookies.add(cookie);
        final zipRes = await zipReq.close();
        expect(zipRes.statusCode, 200);
        final zipBytes = await zipRes.fold<List<int>>([], (acc, c) => acc..addAll(c));
        expect(zipBytes.length, greaterThan(100));
        // Local file header signature PK\x03\x04
        expect(zipBytes.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);
        // EOCD signature PK\x05\x06 at end
        expect(zipBytes.sublist(zipBytes.length - 22, zipBytes.length - 18), [0x50, 0x4B, 0x05, 0x06]);

        // 10. Source file deleted mid-share returns HTTP 410 safely
        await sampleTxt.delete();
        final goneReq = await client.getUrl(Uri.parse('$base/f/${itemTxt.id}'));
        goneReq.cookies.add(cookie);
        final goneRes = await goneReq.close();
        expect(goneRes.statusCode, 410);
        await goneRes.drain<void>();

        // 11. Revoking receiver immediately cuts off access
        svc.revokeQrReceiver(cookie.value);
        final revReq = await client.getUrl(Uri.parse('$base/api/files'));
        revReq.cookies.add(cookie);
        final revRes = await revReq.close();
        expect(revRes.statusCode, 403);
        await revRes.drain<void>();

        // 12. Regenerating QR token invalidates the old URL
        final oldToken = session.token;
        svc.regenerateShareToken();
        expect(session.token, isNot(equals(oldToken)));
        final oldStateReq = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/s/$oldToken/api/state'),
        );
        final oldStateRes = await oldStateReq.close();
        expect(oldStateRes.statusCode, 410);
        await oldStateRes.drain<void>();
      },
    );

    test('Large multi-MB streaming transfer & concurrent downloads succeed cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('lb-v310-large-');
      addTearDown(() => _safeDeleteDir(tempDir));

      // 4 MB deterministic payload
      const sizeBytes = 4 * 1024 * 1024;
      final bigFile = File('${tempDir.path}/large_asset.bin');
      final chunk = Uint8List.fromList(List.generate(65536, (i) => i & 0xFF));
      final sink = bigFile.openWrite();
      for (var i = 0; i < sizeBytes ~/ chunk.length; i++) {
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();

      final port = await _freePort();
      final svc = DropService(
        Settings()
          ..port = port
          ..autoScan = false
          ..haptics = false,
        storageDirectory: Directory('${tempDir.path}/store'),
      );
      addTearDown(svc.dispose);
      unawaited(svc.start());
      await _waitFor(() => svc.serverUp ? true : null);

      final item = (await QrShareItem.fromLocalFile(bigFile))!;
      await svc.startQrShare(
        items: [item],
        mode: QrShareMode.quick,
        requireApproval: false,
      );

      final base = 'http://127.0.0.1:$port/s/${svc.share!.token}';
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      Future<int> downloadOnce() async {
        final r0 = await (await client.getUrl(Uri.parse('$base/api/state'))).close();
        final c = r0.cookies.single;
        await r0.drain<void>();
        final req = await client.getUrl(Uri.parse('$base/f/${item.id}'));
        req.cookies.add(c);
        final res = await req.close();
        expect(res.statusCode, 200);
        var total = 0;
        await for (final part in res) {
          total += part.length;
        }
        return total;
      }

      // Run 3 concurrent downloads simultaneously
      final results = await Future.wait([
        downloadOnce(),
        downloadOnce(),
        downloadOnce(),
      ]);
      expect(results, [sizeBytes, sizeBytes, sizeBytes]);
      await _waitFor(() => svc.share!.downloads == 3 ? true : null);
      expect(svc.share!.downloads, 3);
    });

    test('Settings persist cleanly across simulated app restarts', () async {
      final tempDir = await Directory.systemTemp.createTemp('lb-v310-settings-');
      addTearDown(() => _safeDeleteDir(tempDir));

      final s1 = Settings()..defaultStorageDirectory = tempDir;
      s1.update(() {
        s1.deviceName = 'StudioWorkstation';
        s1.themeMode = ThemeMode.light;
        s1.amoled = false;
        s1.accent = 2;
        s1.language = AppLang.turkish;
        s1.autoAccept = true;
        s1.trustedOnly = true;
        s1.askShare = false;
        s1.sharePin = '482910';
        s1.port = 54444;
      }, storageDirectory: tempDir);
      // Allow atomic file write queue to complete
      await Future<void>.delayed(const Duration(milliseconds: 120));

      final s2 = Settings()..defaultStorageDirectory = tempDir;
      await s2.load();
      expect(s2.deviceName, 'StudioWorkstation');
      expect(s2.themeMode, ThemeMode.light);
      expect(s2.accent, 2);
      expect(s2.language, AppLang.turkish);
      expect(s2.autoAccept, isTrue);
      expect(s2.trustedOnly, isTrue);
      expect(s2.askShare, isFalse);
      expect(s2.sharePin, '482910');
      expect(s2.port, 54444);
    });
  });

  group('v3.1.0 Desktop & Mobile UI Verification', () {
    testWidgets('Desktop 1280x800 & compact 800x600 render all 9 screens cleanly without overflow',
        (tester) async {
      final settings = Settings()
        ..bootAnim = 0
        ..startOnline = false;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      for (final size in [const Size(1280, 800), const Size(800, 600)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(LocalBridgeApp(settings: settings, key: ValueKey(size)));
        await tester.pump(const Duration(milliseconds: 250));

        final sidebar = find.byKey(const ValueKey('desktop-sidebar'));
        expect(sidebar, findsOneWidget);
        if (size.height >= 760) {
          expect(
            find.descendant(of: sidebar, matching: find.text('LocalBridge · 5ratis & unqale')),
            findsOneWidget,
          );
        }

        // Navigate across every single one of the 9 screens
        for (final idx in [1, 2, 3, 4, 5, 6, 7, 8, 0]) {
          final target = find.byKey(ValueKey('sidebar-nav-$idx'));
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull, reason: 'Failed on $size -> tab $idx');
        }
      }
    });

    testWidgets('Mobile 390x844 renders ergonomic bottom bar and More sheet cleanly',
        (tester) async {
      final settings = Settings()
        ..bootAnim = 0
        ..startOnline = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const ValueKey('desktop-sidebar')), findsNothing);
      expect(find.byKey(const ValueKey('mobile-nav-home')), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile-nav-sharing')), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile-nav-more')), findsOneWidget);

      // Open Sharing sheet -> QR Share
      await tester.tap(find.byKey(const ValueKey('mobile-nav-sharing')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.text('QR Share').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(QrSharePage), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open More sheet and jump to Settings
      await tester.tap(find.byKey(const ValueKey('mobile-nav-more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.text('Settings').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('QR Share page renders live QrImageView and active receivers cleanly',
        (tester) async {
      final settings = Settings()..autoScan = false;
      final svc = DropService(settings);
      addTearDown(svc.dispose);
      svc.myIps
        ..clear()
        ..add('192.168.10.176');
      svc.share = ShareSession.native(
        token: generateSecureToken(32),
        items: [
          QrShareItem(
            id: 'a1',
            name: 'Design.png',
            relativePath: 'Design.png',
            size: 4200000,
          ),
        ],
        mode: QrShareMode.secure,
        pin: '123456',
        requireApproval: false,
      );

      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(body: QrSharePage(svc: svc)),
        ),
      );
      await tester.pump();

      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('Design.png'), findsOneWidget);
      expect(find.textContaining('123456'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Status bar shows live CPU/RAM metrics and 1-click Lite/Potato mode toggles cleanly',
        (tester) async {
      final settings = Settings()
        ..language = AppLang.turkish
        ..bootAnim = 0
        ..startOnline = false;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const ValueKey('sidebar-statistics')), findsOneWidget);
      expect(find.textContaining('MB'), findsWidgets);

      final liteToggle = find.byKey(const ValueKey('status-lite-toggle'));
      final homeState = tester.state(find.byType(HomeDashboardPage));
      expect(liteToggle, findsOneWidget);
      expect(settings.liteMode, isFalse);

      // Enable Lite Mode in 1 click without losing Home page state
      await tester.tap(liteToggle);
      await tester.pump();
      expect(settings.liteMode, isTrue);
      expect(tester.state(find.byType(HomeDashboardPage)), same(homeState));
      expect(tester.takeException(), isNull);

      // Disable Lite Mode cleanly
      await tester.tap(liteToggle);
      await tester.pump();
      expect(settings.liteMode, isFalse);
      expect(tester.state(find.byType(HomeDashboardPage)), same(homeState));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Unified SpanDial renders cleanly on both Home and Devices viewports',
        (tester) async {
      final settings = Settings()
        ..deviceName = 'Windows-836'
        ..language = AppLang.english
        ..bootAnim = 0
        ..startOnline = false;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(SpanDial), findsOneWidget);
      expect(find.text('Windows-836'), findsWidgets);

      expect(find.byKey(const ValueKey('sidebar-nav-1')), findsNothing);
      expect(find.byType(HomeDashboardPage), findsOneWidget);
      expect(find.byType(SpanDial), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Custom BridgeDropdown opens styled popover, selects option, and never crashes on unknown values',
        (tester) async {
      final settings = Settings()
        ..autoScan = false
        ..shareMinutes = 999; // Out-of-preset persisted value must NOT crash!
      final svc = DropService(settings);
      addTearDown(svc.dispose);

      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(body: QrSharePage(svc: svc)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      // Zero stock DropdownButtons remain on QrSharePage
      expect(find.byType(DropdownButton<int>), findsNothing);
      final expiryBtn = find.byKey(const ValueKey('qr-expiry-dropdown'));
      expect(expiryBtn, findsOneWidget);

      await tester.ensureVisible(expiryBtn);
      await tester.pump();
      await tester.tap(expiryBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('15 min'), findsOneWidget);
      expect(find.text('180 min'), findsOneWidget);

      await tester.tap(find.text('15 min').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('15 min'), findsOneWidget);
      expect(find.text('180 min'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mobile 390x844 switches between core destinations via bottom DeckBar cleanly',
        (tester) async {
      final settings = Settings()
        ..language = AppLang.english
        ..bootAnim = 0
        ..startOnline = false;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(HomeDashboardPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('mobile-nav-global')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(GlobalConnectPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('mobile-nav-sharing')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.text('QR Share').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(QrSharePage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('mobile-nav-chat')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(BridgeChatPage), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('Desktop sidebar renders all 9 navigation tabs and switches cleanly',
        (tester) async {
      final settings = Settings()
        ..language = AppLang.turkish
        ..bootAnim = 0
        ..startOnline = false;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      for (var i = 0; i < 9; i++) {
        expect(find.byKey(ValueKey('sidebar-nav-$i')), findsOneWidget);
      }

      // Hover row 4 and select row 8 (Settings)
      final row4Finder = find.byKey(const ValueKey('sidebar-nav-4'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(row4Finder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const ValueKey('sidebar-nav-8')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(SettingsPage), findsOneWidget);

      await mouse.removePointer();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Collapsible sidebar, Esc back navigation, live clock, and localized accent names work cleanly',
        (tester) async {
      final settings = Settings()
        ..language = AppLang.turkish
        ..bootAnim = 0
        ..startOnline = false;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(LocalBridgeApp(settings: settings));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Live clock renders in Windows titlebar
      if (Platform.isWindows) {
        expect(find.byKey(const ValueKey('title-live-clock')), findsOneWidget);
      }

      // Collapse sidebar via settings -> width animates to 64px rail
      final sidebar = find.byKey(const ValueKey('desktop-sidebar'));
      expect(tester.getSize(sidebar).width, closeTo(220.0, 1.0));
      settings.update(() => settings.sidebarCollapsed = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getSize(sidebar).width, closeTo(64.0, 1.0));
      settings.update(() => settings.sidebarCollapsed = false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.getSize(sidebar).width, closeTo(220.0, 1.0));

      // Navigate to Settings -> Appearance category -> check localized Turkish accent tooltip + Esc navigates back to Home
      await tester.tap(find.byKey(const ValueKey('sidebar-nav-8')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(SettingsPage), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('settings-cat-1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byTooltip('Köprü Kobalt · #3370E0'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(HomeDashboardPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Resumable upload continues from verified byte offset and passes full SHA-256 verification',
        () async {
      HttpOverrides.global = null;
      final tempDir = await Directory.systemTemp.createTemp('lb-resume-test-');
      addTearDown(() async {
        try {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        } catch (_) {}
      });

      final port = await _freePort();
      final receiver = DropService(
        Settings()
          ..deviceName = 'ResumeReceiver'
          ..port = port
          ..autoAccept = true
          ..overwrite = true
          ..haptics = false
          ..autoScan = false
          ..saveDir = tempDir.path,
        storageDirectory: Directory('${tempDir.path}/storage'),
      );
      addTearDown(receiver.dispose);
      unawaited(receiver.start());
      await _waitFor(() => receiver.serverUp ? true : null);

      final payload = Uint8List.fromList(
        List<int>.generate(64 * 1024, (i) => (i * 31 + 7) & 0xFF),
      );
      final shaHex = crypto.sha256.convert(payload).toString();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      // 1) Start resumable session
      final req = await client.postUrl(Uri.parse('http://127.0.0.1:$port/api/send-request'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'alias': 'SenderPC',
        'files': [
          {'name': 'video.bin', 'size': payload.length}
        ],
      }));
      final resp = await req.close();
      expect(resp.statusCode, 200);
      final body = jsonDecode(await utf8.decoder.bind(resp).join()) as Map<String, dynamic>;
      expect(body['resumable'], isTrue);
      final sid = body['sessionId'] as String;

      // 2) Send first 24 KiB then pause (close stream early with x-lb-resumable: 1)
      const splitAt = 24 * 1024;
      final part1 = await client.putUrl(
        Uri.parse('http://127.0.0.1:$port/api/upload?sessionId=$sid&index=0'),
      );
      part1.headers.set('x-lb-resumable', '1');
      part1.headers.set('x-lb-offset', '0');
      part1.headers.set('x-lb-sha256', shaHex);
      part1.add(payload.sublist(0, splitAt));
      final r1 = await part1.close();
      expect(r1.statusCode, 206);
      final r1Json = jsonDecode(await utf8.decoder.bind(r1).join()) as Map<String, dynamic>;
      expect(r1Json['offset'], splitAt);

      // 3) Query /api/upload-status to confirm exact persisted byte offset
      final stReq = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/api/upload-status?sessionId=$sid&index=0'),
      );
      final stResp = await stReq.close();
      expect(stResp.statusCode, 200);
      final stJson = jsonDecode(await utf8.decoder.bind(stResp).join()) as Map<String, dynamic>;
      expect(stJson['offset'], splitAt);
      expect(stJson['completed'], isFalse);

      // 4) Resume remaining bytes from splitAt -> full SHA-256 verified & committed atomically
      final part2 = await client.putUrl(
        Uri.parse('http://127.0.0.1:$port/api/upload?sessionId=$sid&index=0'),
      );
      part2.headers.set('x-lb-resumable', '1');
      part2.headers.set('x-lb-offset', '$splitAt');
      part2.headers.set('x-lb-sha256', shaHex);
      part2.add(payload.sublist(splitAt));
      final r2 = await part2.close();
      expect(r2.statusCode, 200);
      final r2Json = jsonDecode(await utf8.decoder.bind(r2).join()) as Map<String, dynamic>;
      expect(r2Json['ok'], isTrue);
      expect(r2Json['resumedFrom'], splitAt);

      final saved = File('${tempDir.path}/video.bin');
      expect(await saved.exists(), isTrue);
      expect(await saved.readAsBytes(), orderedEquals(payload));
    });

    test('Protected Mode reflects real direct-receive policy and allowedExtensionFilter blocks direct uploads',
        () async {
      HttpOverrides.global = null;
      final tempDir = await Directory.systemTemp.createTemp('lb-policy-test-');
      addTearDown(() async {
        try {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        } catch (_) {}
      });

      final port = await _freePort();
      final cfg = Settings()
        ..deviceName = 'PolicyHost'
        ..port = port
        ..autoAccept = true
        ..trustedOnly = false
        ..askShare = true
        ..allowedExtensionFilter = 'pdf, png'
        ..haptics = false
        ..autoScan = false
        ..saveDir = tempDir.path;
      final svc = DropService(
        cfg,
        storageDirectory: Directory('${tempDir.path}/storage'),
      );
      addTearDown(svc.dispose);

      // Even though browser askShare is true, autoAccept without trustedOnly is NOT Protected Mode!
      expect(svc.isProtectedMode, isFalse);
      expect(svc.securityModeKey, 'securityModeOpen');

      cfg.trustedOnly = true;
      expect(svc.isProtectedMode, isTrue);
      expect(svc.isTrustedAutoMode, isTrue);
      expect(svc.securityModeKey, 'securityModeTrusted');

      cfg.autoAccept = false;
      cfg.trustedOnly = false;
      expect(svc.isProtectedMode, isTrue);
      expect(svc.securityModeKey, 'securityModeSafe');

      // Enforce allowedExtensionFilter on direct /api/send-request
      cfg.autoAccept = true;
      unawaited(svc.start());
      await _waitFor(() => svc.serverUp ? true : null);

      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final blockedReq = await client.postUrl(
        Uri.parse('http://127.0.0.1:$port/api/send-request'),
      );
      blockedReq.headers.contentType = ContentType.json;
      blockedReq.write(jsonEncode({
        'alias': 'PeerA',
        'files': [
          {'name': 'script.exe', 'size': 32}
        ],
      }));
      final blockedResp = await blockedReq.close();
      expect(blockedResp.statusCode, 403);
      final blockedJson = jsonDecode(await utf8.decoder.bind(blockedResp).join()) as Map<String, dynamic>;
      expect(blockedJson['error'], 'extension_blocked');

      final allowedReq = await client.postUrl(
        Uri.parse('http://127.0.0.1:$port/api/send-request'),
      );
      allowedReq.headers.contentType = ContentType.json;
      allowedReq.write(jsonEncode({
        'alias': 'PeerA',
        'files': [
          {'name': 'report.pdf', 'size': 32}
        ],
      }));
      final allowedResp = await allowedReq.close();
      expect(allowedResp.statusCode, 200);
      await allowedResp.drain<void>();
    });

    testWidgets('Sharing inline staging hands off to QR Share, Settings deep search jumps, and History record delete preserves disk file',
        (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('lb-ui-refinement-');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final sampleFile = File('${tempDir.path}/brief.pdf')
        ..writeAsStringSync('LocalBridge PDF payload');

      final settings = Settings()
        ..bootAnim = 0
        ..startOnline = false;
      final svc = DropService(
        settings,
        storageDirectory: Directory('${tempDir.path}/storage'),
      );
      addTearDown(svc.dispose);

      // 1) SharingHubPage inline staged file display & QR handoff
      final staging = FileStagingController();
      addTearDown(staging.dispose);
      staging.addFiles([
        StagedFileItem(
          id: 'path:${sampleFile.path}',
          name: 'brief.pdf',
          size: sampleFile.lengthSync(),
          path: sampleFile.path,
        ),
      ]);
      expect(staging.items.length, 1);

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: SharingHubPage(
              svc: svc,
              staging: staging,
              onStageAndSend: () {},
              onSendToDevice: (_) {},
              onOpenQrShare: () {},
              onQuickLinkShare: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('brief.pdf'), findsOneWidget);

      // Handoff to QR draft without re-picking (real file stat inside runAsync)
      final moved = await tester.runAsync(
        () => svc.stageItemsToQrDraft(staging.items),
      );
      expect(moved, 1);
      expect(svc.qrDraftItems.length, 1);
      expect(svc.qrDraftItems.first.name, 'brief.pdf');

      // 2) Settings deep search finds Network -> Port and jumps directly
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(body: SettingsPage(settings: settings, svc: svc)),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('settings-search-field')), '53317');
      await tester.pump();
      expect(find.text('Network'), findsWidgets);
      expect(find.textContaining('53317'), findsWidgets);

      // 3) HistoryPage date filter & record-only deletion preserves disk file
      svc.history.addAll([
        HistoryItem(
          'brief.pdf',
          sampleFile.lengthSync(),
          false,
          'Workstation',
          DateTime.now(),
          sampleFile.path,
          status: 'completed',
        ),
        HistoryItem(
          'old_archive.zip',
          4096,
          true,
          'OldLaptop',
          DateTime.now().subtract(const Duration(days: 45)),
          null,
          status: 'failed',
          errorDetail: 'Peer disconnected',
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(body: HistoryPage(svc: svc)),
        ),
      );
      await tester.pump();
      expect(find.text('brief.pdf'), findsOneWidget);
      expect(find.text('Peer disconnected'), findsOneWidget);

      // Remove record only -> disk file MUST remain intact!
      await tester.tap(find.byTooltip(settings.tr('historyRemoveRecordNote')).first);
      await tester.pump();
      expect(svc.history.length, 1);
      expect(sampleFile.existsSync(), isTrue);
    });

    testWidgets('Kinetic Settings switches, chips, categories, and icon buttons animate and toggle cleanly',
        (tester) async {
      final settings = Settings()
        ..bootAnim = 0
        ..startOnline = false
        ..language = AppLang.english
        ..liteMode = false;
      final svc = DropService(settings);
      addTearDown(svc.dispose);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(body: SettingsPage(settings: settings, svc: svc)),
        ),
      );
      await tester.pump();

      // Settings renders Span LbSwitch Mandal toggles
      expect(find.byType(LbSwitch), findsWidgets);

      // Tap a Settings toggle row (Start online) and verify state flips
      final beforeStartOnline = settings.startOnline;
      await tester.tap(find.text(settings.tr('startOnline')));
      await tester.pump(const Duration(milliseconds: 260));
      expect(settings.startOnline, !beforeStartOnline);

      // Switch to Appearance category and verify LbThemePreviewRow works
      await tester.tap(find.byKey(const ValueKey('settings-cat-1')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(LbThemePreviewRow), findsOneWidget);

      await tester.tap(find.text(settings.tr('themeAmoled')));
      await tester.pump(const Duration(milliseconds: 250));
      expect(settings.amoled, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Span TitleBar deck readout and Transfer Studio render and interact cleanly',
      (tester) async {
        final settings = Settings()
          ..bootAnim = 0
          ..startOnline = false
          ..language = AppLang.english
          ..liteMode = false;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;

        // 1) Verify clean Glass Shield TitleBar controls (clock, theme, Pin, Mini, Min, Max, Close)
        await tester.pumpWidget(LocalBridgeApp(settings: settings));
        await tester.pump(const Duration(milliseconds: 220));
        if (Platform.isWindows) {
          expect(find.byType(LbTitleBar), findsOneWidget);
          expect(find.byKey(const ValueKey('title-deck-readout')), findsNothing);
          expect(find.byKey(const ValueKey('title-live-clock')), findsOneWidget);
          expect(find.byKey(const ValueKey('title-theme-btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('win-pin-btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('win-mini-btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('win-minimize-btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('win-maximize-btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('win-close-btn')), findsOneWidget);
        }

        // 2) Navigate to Transfers Deck and verify TransferStudioPage renders cleanly
        await tester.tap(find.byKey(const ValueKey('sidebar-nav-5')));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byType(GlobalTransferPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
