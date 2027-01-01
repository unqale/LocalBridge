import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/ui/foundation/lb_bridge_path.dart';
import 'package:localbridge/ui/foundation/lb_glyphs.dart';

/// §1 Logo Golden Verification Gate:
/// Renders [LbBridgeMark.app] at 256×256 and compares every RGBA pixel against
/// `assets/brand/logo.png` downscaled to 256×256.
///
/// PASS CONDITION: mean per-channel RGB difference across all 256×256 pixels < 3.0%.
void main() {
  test('LbBridgeMark.app 256px render matches assets/brand/logo.png (<3% mean channel diff)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    const int size = 256;

    // 1. Load & decode assets/brand/logo.png downscaled to 256×256
    final logoFile = File('assets/brand/logo.png');
    expect(logoFile.existsSync(), isTrue, reason: 'assets/brand/logo.png must exist');
    final logoBytes = await logoFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(
      logoBytes,
      targetWidth: size,
      targetHeight: size,
    );
    final frame = await codec.getNextFrame();
    final refImg = frame.image;
    final refData = (await refImg.toByteData(format: ui.ImageByteFormat.rawRgba))!;

    // 2. Render LbBridgeMark.app via PictureRecorder directly at 256×256
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 256, 256));
    paintLbBridgeAppMark(canvas, const Size(256, 256));
    final pic = recorder.endRecording();
    final renderedImg = await pic.toImage(size, size);
    final rndData = (await renderedImg.toByteData(format: ui.ImageByteFormat.rawRgba))!;

    // Also save rendered 256px PNG to tools/ for visual side-by-side inspection
    final pngBytes = (await renderedImg.toByteData(format: ui.ImageByteFormat.png))!;
    File('tools/rendered_logo_256.png').writeAsBytesSync(pngBytes.buffer.asUint8List());

    final Uint8List a = refData.buffer.asUint8List();
    final Uint8List b = rndData.buffer.asUint8List();
    expect(a.length, equals(b.length));

    double sumDiff = 0.0;
    double sumOpaqueDiff = 0.0;
    int opaquePixels = 0;
    const int pixelCount = size * size;

    for (int i = 0; i < a.length; i += 4) {
      // Premultiply RGB over black so transparent corner outside squircle compares cleanly
      final aa = a[i + 3] / 255.0;
      final ba = b[i + 3] / 255.0;
      final ar = a[i] * aa;
      final ag = a[i + 1] * aa;
      final ab = a[i + 2] * aa;
      final br = b[i] * ba;
      final bg = b[i + 1] * ba;
      final bb = b[i + 2] * ba;

      final d = ((ar - br).abs() + (ag - bg).abs() + (ab - bb).abs() + (a[i + 3] - b[i + 3]).abs()) /
          (4.0 * 255.0);
      sumDiff += d;
      if (a[i + 3] > 20 || b[i + 3] > 20) {
        sumOpaqueDiff += ((ar - br).abs() + (ag - bg).abs() + (ab - bb).abs()) / (3.0 * 255.0);
        opaquePixels++;
      }
    }

    final meanPct = (sumDiff / pixelCount) * 100.0;
    final opaquePct = (sumOpaqueDiff / opaquePixels) * 100.0;
    // ignore: avoid_print
    print(
      'LOGO GOLDEN DIFF: all-pixels=${meanPct.toStringAsFixed(2)}% '
      'opaque-pixels=${opaquePct.toStringAsFixed(2)}% '
      '(threshold < 3.00%)',
    );

    expect(
      meanPct,
      lessThan(3.0),
      reason: 'LbBridgeMark.app deviated ${meanPct.toStringAsFixed(2)}% from assets/brand/logo.png (limit < 3.0%)',
    );
    expect(LbBridgePath.suspenderRects.length, equals(5));
  });
}
