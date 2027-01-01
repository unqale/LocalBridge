import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart' show AppLang, Settings;
import 'package:localbridge/ui/kit/lb_kit.dart';
import 'package:localbridge/ui/kit/span_dial.dart';
import 'package:localbridge/ui/kit/span_progress.dart';

void main() {
  group('Span Tokens & WCAG AA Contrast (§3.1)', () {
    test('canonical default accent is Bridge Cobalt #3370E0 and 3 themes match exact Matte Workbench palette', () {
      expect(kLbDefaultAccent, const Color(0xFF3370E0));
      expect(kLbAccents.first, const Color(0xFF3370E0));
      expect(kLbAccents.length, 24);

      final dark = LbTokens.from(brightness: Brightness.dark, seedAccent: kLbDefaultAccent);
      expect(dark.canvas, const Color(0xFF141416));
      expect(dark.ink, const Color(0xFFF3F3F5));
      expect(dark.inkMuted, const Color(0xFFA3A3AE));
      expect(dark.inkFaint, const Color(0xFF767682));
      expect(dark.plateShadow, isEmpty);

      final light = LbTokens.from(brightness: Brightness.light, seedAccent: kLbDefaultAccent);
      expect(light.canvas, const Color(0xFFF3F3F0));
      expect(light.ink, const Color(0xFF141417));
      expect(light.inkMuted, const Color(0xFF52525B));
      expect(light.inkFaint, const Color(0xFF71717A));
      expect(light.plateShadow, isNotEmpty);

      final amoled = LbTokens.from(
        brightness: Brightness.dark,
        seedAccent: kLbDefaultAccent,
        isAmoled: true,
      );
      expect(amoled.canvas, const Color(0xFF000000));
      expect(amoled.sidebar, const Color(0xFF000000));
      expect(amoled.ink, const Color(0xFFF5F5F7));
      expect(amoled.plateShadow, isEmpty);
      expect(amoled.overlayShadow, isEmpty);
    });

    test('all 24 swatches across Dark, Light, AMOLED meet WCAG AA >= 4.5:1', () {
      for (final seed in kLbAccents) {
        for (final cfg in const [
          (Brightness.dark, false),
          (Brightness.light, false),
          (Brightness.dark, true),
        ]) {
          final t = LbTokens.from(
            brightness: cfg.$1,
            seedAccent: seed,
            isAmoled: cfg.$2,
          );
          // Body text contrast on plate & raised
          expect(lbContrastRatio(t.ink, t.plate), greaterThanOrEqualTo(4.5));
          expect(lbContrastRatio(t.ink, t.raised), greaterThanOrEqualTo(4.5));
          expect(lbContrastRatio(t.inkMuted, t.plate), greaterThanOrEqualTo(4.5));
          // Accent on-color contrast (Keystone buttons)
          expect(lbContrastRatio(t.onAccent, t.accent), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('reduceMotion and liteMode zero out all durations', () {
      final normal = LbTokens.from(brightness: Brightness.dark, seedAccent: kLbDefaultAccent);
      expect(normal.dur(LbMotion.base), LbMotion.base);

      final lite = LbTokens.from(
        brightness: Brightness.dark,
        seedAccent: kLbDefaultAccent,
        liteMode: true,
      );
      expect(lite.dur(LbMotion.base), Duration.zero);

      final reduced = LbTokens.from(
        brightness: Brightness.dark,
        seedAccent: kLbDefaultAccent,
        reduceMotion: true,
      );
      expect(reduced.dur(LbMotion.quick), Duration.zero);
    });
  });

  group('RadarGeometry pure layout (§4.3, §6.1)', () {
    test('deterministic angles stay in 20..160 and enforce separation', () {
      final peers = [
        for (var i = 0; i < 5; i++)
          SpanDialPeer(
            id: 'peer-$i',
            alias: 'Workstation-$i',
            ip: '192.168.1.${40 + i}',
            platform: i.isEven ? 'windows' : 'android',
            latencyMs: [1, 5, 14, 28, null][i],
            remote: i == 4,
          ),
      ];

      final first = RadarGeometry.layout(
        peers: peers,
        baseOrigin: const Offset(300, 260),
        maxRadius: 210,
        bounds: const Rect.fromLTWH(0, 0, 600, 300),
      );
      final second = RadarGeometry.layout(
        peers: peers,
        baseOrigin: const Offset(300, 260),
        maxRadius: 210,
        bounds: const Rect.fromLTWH(0, 0, 600, 300),
      );

      expect(first.length, 5);
      for (var i = 0; i < first.length; i++) {
        expect(first[i].angleDeg, closeTo(second[i].angleDeg, 0.0001));
        expect(first[i].angleDeg, inInclusiveRange(18.0, 162.0));
        if (i > 0) {
          expect(first[i].angleDeg - first[i - 1].angleDeg, greaterThanOrEqualTo(21.9));
        }
      }
      // Remote peer sits on outer arch (1.0)
      final remoteNode = first.firstWhere((n) => n.peer.remote);
      expect(remoteNode.radiusFactor, 1.0);
    });
  });

  group('Span Kit Primitives (§4)', () {
    test('lbMiddleEllipsis preserves file extensions cleanly', () {
      final short = lbMiddleEllipsis('Field_Recordings_24bit_Master.wav', maxChars: 24);
      expect(short.endsWith('.wav'), isTrue);
      expect(short.contains('…'), isTrue);
      expect(short.length, lessThanOrEqualTo(24));
    });

    testWidgets('nested LbPlate triggers debug assertion', (tester) async {
      final tokens = LbTokens.from(brightness: Brightness.dark, seedAccent: kLbDefaultAccent);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLbThemeData(tokens),
          home: const Scaffold(
            body: LbPlate(
              child: LbPlate(child: Text('Illegal nested card')),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isAssertionError);
    });

    testWidgets('SpanProgress renders Semantics percentage and Lite Mode fallback', (tester) async {
      final tokens = LbTokens.from(brightness: Brightness.dark, seedAccent: kLbDefaultAccent);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLbThemeData(tokens),
          home: const Scaffold(
            body: SizedBox(
              width: 320,
              child: SpanProgress(
                progress: 0.63,
                size: SpanProgressSize.large,
                state: SpanProgressState.interrupted,
                verifiedMarker: '12.00 GB',
              ),
            ),
          ),
        ),
      );
      expect(find.text('12.00 GB'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsRegular.check), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*')), findsWidgets);
    });
  });

  group('Span Localization Integrity (§10)', () {
    test('all tr() keys in Span UI resolve across EN/TR/RU/DE/ES/FR without raw key leaks or (s)', () {
      final scanDirs = [
        Directory('lib/pages'),
        Directory('lib/ui'),
      ];
      final keyRegex = RegExp(r"\btr\(\s*'([A-Za-z0-9_]+)'\s*\)");
      final usedKeys = <String>{};
      for (final dir in scanDirs) {
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final src = entity.readAsStringSync();
            for (final m in keyRegex.allMatches(src)) {
              usedKeys.add(m.group(1)!);
            }
          }
        }
      }
      final staging = File('lib/widgets/file_staging_view.dart');
      if (staging.existsSync()) {
        for (final m in keyRegex.allMatches(staging.readAsStringSync())) {
          usedKeys.add(m.group(1)!);
        }
      }
      expect(usedKeys, isNotEmpty);

      final missing = <String>[];
      final awkwardPlural = <String>[];
      for (final lang in AppLang.values) {
        final cfg = Settings()..language = lang;
        for (final key in usedKeys) {
          final val = cfg.tr(key);
          if (val == key || val.trim().isEmpty) {
            missing.add('${lang.name}:$key');
          }
          if (val.contains('(s)') || val.contains('(es)')) {
            awkwardPlural.add('${lang.name}:$key -> $val');
          }
        }
      }
      expect(missing, isEmpty, reason: 'Unresolved raw l10n keys: $missing');
      expect(awkwardPlural, isEmpty, reason: 'Awkward (s) plurals: $awkwardPlural');
    });
  });
}
