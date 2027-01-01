import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/core/defender.dart';
import 'package:localbridge/ui/shell/auto_lock.dart';
import 'package:localbridge/theme/studio.dart';

void main() {
  testWidgets('lock on start and after idle, reject failed unlock', (
    tester,
  ) async {
    bool accepted = false;
    var now = DateTime(2026);
    await tester.pumpWidget(
      MaterialApp(
        home: AutoLockGate(
          minutes: 1,
          turkish: false,
          now: () => now,
          verify: (_) async => accepted,
          onLock: (_) {},
          child: const Text('private'),
        ),
      ),
    );
    expect(find.text('private'), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pump();
    expect(find.text('private'), findsNothing);
    accepted = true;
    await tester.tap(find.text('Unlock'));
    await tester.pump();
    expect(find.text('private'), findsOneWidget);
    now = now.add(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 61));
    expect(find.text('private'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('all 24 themes render different frames without hover', (
    tester,
  ) async {
    await tester.runAsync(StudioBackground.prepare);
    expect(StudioBackground.effectsReady, true);
    for (final v in Studio.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 180,
              height: 100,
              child: StudioBackground(theme: v, animate: true, preview: true),
            ),
          ),
        ),
      );
      final r = tester.renderObject<RenderRepaintBoundary>(
        find
            .descendant(
              of: find.byType(StudioBackground),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      Future<List<int>> frame() async {
        final img = await r.toImage();
        final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        img.dispose();
        return data!.buffer.asUint8List();
      }

      final a = await tester.runAsync(frame);
      await tester.pump(const Duration(milliseconds: 900));
      final b = await tester.runAsync(frame);
      expect(listEquals(a, b), false, reason: v.label);
    }
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'Defender accepts harmless local sample',
    () async {
      final dir = await Directory.systemTemp.createTemp('localbridge-check-');
      addTearDown(() => dir.delete(recursive: true));
      final sample = File('${dir.path}/test file.lbpart');
      await sample.writeAsString('LocalBridge test');
      expect(await scanWithDefender(sample), ScanResult.clean);
    },
    skip:
        !Platform.isWindows || Platform.environment['LB_TEST_DEFENDER'] != '1',
  );
}
