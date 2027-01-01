import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/ui/kit/span_dial.dart';

/// Verifies §3.2 non-overlapping RadarGeometry invariant across
/// 3, 6, and 12 peers at 390, 720, 1000, and 1400 px widths.
void main() {
  List<SpanDialPeer> makePeers(int count) => [
        for (var i = 0; i < count; i++)
          SpanDialPeer(
            id: 'peer-station-$i-${(i * 37) % 97}',
            alias: i.isEven ? 'Workstation-${i + 1}' : 'Studio-Laptop-Pro-${i + 1}',
            ip: '192.168.1.${10 + i * 7}',
            platform: const ['windows', 'macos', 'linux', 'android', 'ios'][i % 5],
            latencyMs: const [1, 3, 6, 14, 28, null][i % 6],
            remote: i == count - 1 && count >= 6,
            hasTls: true,
          ),
      ];

  group('RadarGeometry Rev3 non-overlap & bounds proof', () {
    for (final width in const [390.0, 720.0, 1000.0, 1400.0]) {
      for (final count in const [3, 6, 12]) {
        test('$count peers at ${width.round()}px width -> 0 label overlaps & 0 out-of-bounds', () {
          final height = width < 520 ? 240.0 : 300.0;
          final bounds = Rect.fromLTWH(0, 0, width, height);
          final baseOrigin = Offset(width * 0.5, height - 34.0);
          final maxRadius = math.max(64.0, math.min(width * 0.43, height - 62.0));

          final placed = RadarGeometry.layout(
            peers: makePeers(count),
            baseOrigin: baseOrigin,
            maxRadius: maxRadius,
            bounds: bounds,
          );

          expect(placed.length, equals(count));

          for (var i = 0; i < placed.length; i++) {
            final r = placed[i].labelRect;
            expect(r.left, greaterThanOrEqualTo(bounds.left), reason: 'left out of bounds');
            expect(r.top, greaterThanOrEqualTo(bounds.top), reason: 'top out of bounds');
            expect(r.right, lessThanOrEqualTo(bounds.right + 0.01), reason: 'right out of bounds');
            expect(r.bottom, lessThanOrEqualTo(bounds.bottom + 0.01), reason: 'bottom out of bounds');

            for (var j = i + 1; j < placed.length; j++) {
              final other = placed[j].labelRect;
              final inter = r.intersect(other);
              final overlapArea =
                  (inter.width > 0 && inter.height > 0) ? inter.width * inter.height : 0.0;
              expect(
                overlapArea,
                equals(0.0),
                reason:
                    'Label $i ($r) overlapped label $j ($other) at width=$width count=$count',
              );
            }
          }
        });
      }
    }
  });
}
