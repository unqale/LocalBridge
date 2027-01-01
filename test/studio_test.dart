import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/theme/studio.dart';

void main() {
  test('Custom theme colors and motion survive reload', () async {
    final dir = await Directory.systemTemp.createTemp('lb-personal-');
    addTearDown(() => dir.delete(recursive: true));
    final s = Settings()..defaultStorageDirectory = dir;
    final theme = Studio.custom({
      ...Studio.silk.toJson(),
      'name': 'Lilac',
      'speed': 1.4,
      'strength': .29,
    });
    s.update(() {
      s.customThemes.add(theme);
      s.selectStudio(theme);
    });
    for (
      var i = 0;
      i < 100 && !File('${dir.path}/settings.json').existsSync();
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final loaded = Settings()..defaultStorageDirectory = dir;
    await loaded.load();
    expect(loaded.studio?.toJson(), theme.toJson());
    expect(loaded.customThemes.single, loaded.studio);
  });
  test('Glass opacity and motion persist', () async {
    final dir = await Directory.systemTemp.createTemp('lb-theme');
    addTearDown(() => dir.delete(recursive: true));
    final s = Settings()..defaultStorageDirectory = dir;
    expect(s.glassOpacity, 90);
    s.update(() {
      s.selectStudio(Studio.glass);
      s.glassOpacity = 82;
      s.animateThemes = false;
    });
    for (
      int n = 0;
      n < 100 && !File('${dir.path}/settings.json').existsSync();
      n++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final loaded = Settings()..defaultStorageDirectory = dir;
    await loaded.load();
    expect(loaded.studio, Studio.glass);
    expect(loaded.glassOpacity, 82);
    expect(loaded.animateThemes, false);
    expect(loaded.resolvedAccent.toARGB32(), 0xffe8ecf2);
  });
  test('every theme maps to matching canvas and accent', () {
    expect(Studio.values.length, 24);
    for (final v in Studio.values) {
      final s = Settings()..selectStudio(v);
      final t = v.apply(
        LbTokens.fromAccent(
          s.resolvedAccent,
          s.themeMode == ThemeMode.dark ? Brightness.dark : Brightness.light,
        ),
        90,
      );
      expect(t.canvas, v.bg);
      expect(t.accent, v.accent);
      expect(t.isLight, v.light);
    }
  });
  testWidgets('theme picker desktop and narrow', (tester) async {
    Studio? value;
    for (final width in [740.0, 300.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: SingleChildScrollView(
                child: StudioPicker(
                  selected: Studio.glass,
                  turkish: true,
                  animate: true,
                  opacity: 90,
                  onSelect: (v) => value = v,
                  onAnimate: (_) {},
                  onOpacity: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('90%'), findsOneWidget);
      expect(find.text('Animasyonlu'), findsNWidgets(24));
      await tester.ensureVisible(find.text('Obsidian'));
      await tester.pump();
      await tester.tap(find.text('Obsidian'));
      expect(value, Studio.obsidian);
      expect(tester.takeException(), isNull);
      value = null;
    }
    await tester.pumpWidget(const SizedBox());
  });
}
