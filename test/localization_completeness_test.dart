import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:localbridge/localization/extra_strings.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/services/local_device_monitor.dart';
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/shell/lb_backdrop.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';
import 'package:localbridge/ui/shell/lb_status_bar.dart';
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

String _langCode(AppLang lang) => switch (lang) {
      AppLang.english => 'en',
      AppLang.turkish => 'tr',
      AppLang.russian => 'ru',
      AppLang.german => 'de',
      AppLang.spanish => 'es',
      AppLang.french => 'fr',
    };

String? _lookupWithoutEnglishFallback(AppLang lang, String key) {
  final code = _langCode(lang);
  return kV310LocalizedStrings[code]?[key] ??
      L10n.keys[lang]?[key] ??
      kExtraLocalizedStrings[code]?[key];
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
    final img = await boundary.toImage(pixelRatio: 1.25);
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

  group('Comprehensive 6-Language Localization Integrity', () {
    test('100% key parity across EN, TR, RU, DE, ES, FR without English fallback', () {
      final allKeys = <String>{};
      for (final lang in AppLang.values) {
        final code = _langCode(lang);
        allKeys.addAll(kV310LocalizedStrings[code]?.keys ?? const []);
        allKeys.addAll(L10n.keys[lang]?.keys ?? const []);
        allKeys.addAll(kExtraLocalizedStrings[code]?.keys ?? const []);
      }

      expect(allKeys.length, greaterThanOrEqualTo(800));

      for (final lang in AppLang.values) {
        final missing = <String>[];
        final empty = <String>[];
        for (final key in allKeys) {
          final raw = _lookupWithoutEnglishFallback(lang, key);
          if (raw == null) {
            missing.add(key);
          } else if (raw.trim().isEmpty) {
            empty.add(key);
          }
          final resolved = L10n.get(lang, key);
          expect(resolved, isNot(equals(key)),
              reason: 'Key leak for $key in ${lang.name}');
        }
        expect(missing, isEmpty,
            reason: '${lang.name} is missing keys: ${missing.take(20).toList()}');
        expect(empty, isEmpty,
            reason: '${lang.name} has empty values: ${empty.take(20).toList()}');
      }
    });

    test('100% placeholder parity across all 6 languages', () {
      final phRe = RegExp(r'\{[a-zA-Z0-9_]+\}');
      final allKeys = <String>{
        ...kV310LocalizedStrings['en']!.keys,
        ...L10n.keys[AppLang.english]!.keys,
        ...kExtraLocalizedStrings['en']!.keys,
      };

      for (final key in allKeys) {
        final enVal = L10n.get(AppLang.english, key);
        final enPh = phRe.allMatches(enVal).map((m) => m.group(0)!).toList()
          ..sort();
        for (final lang in AppLang.values) {
          if (lang == AppLang.english) continue;
          final val = L10n.get(lang, key);
          final langPh = phRe.allMatches(val).map((m) => m.group(0)!).toList()
            ..sort();
          expect(langPh, equals(enPh),
              reason:
                  'Placeholder mismatch on $key for ${lang.name}: expected $enPh got $langPh ("$val")');
        }
      }
    });

    test('Every changelog version has authentic titles and entries in all 6 languages', () {
      for (final entry in kChangelog) {
        for (final lang in AppLang.values) {
          expect(entry.titles[lang], isNotNull,
              reason: 'Missing title for v${entry.version} in ${lang.name}');
          expect(entry.titles[lang]!.trim(), isNotEmpty,
              reason: 'Empty title for v${entry.version} in ${lang.name}');
          expect(entry.details[lang], isNotNull,
              reason: 'Missing details for v${entry.version} in ${lang.name}');
          expect(entry.details[lang]!, isNotEmpty,
              reason: 'Empty details for v${entry.version} in ${lang.name}');
        }
      }
    });

    testWidgets('Desktop Shell + Local Device Panel + StatusBar render cleanly in all 6 languages with zero overflow', (tester) async {
      const size = Size(1280, 800);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const gb = 1024 * 1024 * 1024;
      final monitor = LocalDeviceMonitor(
        pollInterval: const Duration(seconds: 60),
        allowInTests: true,
        specsLoader: () async => const LocalDeviceSpecs(
          cpuName: 'AMD Ryzen 9 7950X',
          logicalCores: 32,
          gpuName: 'NVIDIA GeForce RTX 4080 SUPER',
          totalRamBytes: 32 * gb,
          osName: 'Windows 11 Pro 24H2',
          architecture: 'x86_64 (64-bit)',
          formFactor: LocalDeviceFormFactor.desktop,
          loaded: true,
        ),
        telemetryLoader: () async => const LocalDeviceTelemetry(
          cpuPercent: 18,
          ramPercent: 54,
          usedRamBytes: 17 * gb,
          totalRamBytes: 32 * gb,
        ),
      );
      addTearDown(monitor.dispose);

      for (final lang in AppLang.values) {
        final cfg = Settings()
          ..deviceName = 'Windows-464'
          ..deskId = 'LBRG4829'
          ..language = lang
          ..themeMode = ThemeMode.dark
          ..bootAnim = 0
          ..startOnline = false
          ..autoScan = false
          ..haptics = false;
        final svc = DropService(cfg)
          ..online = true
          ..serverUp = true
          ..tlsPort = 53318;
        svc.myIps
          ..clear()
          ..add('192.168.11.9');

        final tokens = LbTokens.fromAccent(kLbDefaultAccent, Brightness.dark);
        final palette = EditorialPalette.fromSettings(
          brightness: Brightness.dark,
          accent: kLbDefaultAccent,
        );
        final key = GlobalKey();

        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildLbThemeData(tokens),
              home: MediaQuery(
                data: const MediaQueryData(size: size, devicePixelRatio: 1.0),
                child: EditorialTheme(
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
                            localIp: '192.168.11.9',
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
                            tr: cfg.tr,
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
                                  online: true,
                                  onTogglePower: () {},
                                  railMode: false,
                                  showStats: true,
                                  nearbyCount: 0,
                                  sentCount: 0,
                                  receivedCount: 0,
                                  unreadChats: 0,
                                  pendingQrApprovals: 0,
                                  tr: cfg.tr,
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
                          LbStatusBar(
                            online: true,
                            serverUp: true,
                            ramText: '142 MB',
                            downText: '0 B/s',
                            upText: '0 B/s',
                            port: 53317,
                            version: 'v$kVersion',
                            liteMode: false,
                            protectedMode: true,
                            onToggleLiteMode: () {},
                            onOpenSecuritySettings: () {},
                            tr: cfg.tr,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        // Verify sidebar group header is localized & status bar has NO port segment
        expect(find.text(cfg.tr('navGroupBridge')), findsOneWidget);
        expect(find.text(cfg.tr('statNear')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(LbStatusBar),
            matching: find.text(':53317'),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull,
            reason: 'Layout error in ${lang.name}');

        await _maybeCapture(tester, key, 'lang_${_langCode(lang)}_1280x800.png');
      }
    });
  });
}
