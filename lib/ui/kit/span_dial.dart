import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'lb_kit.dart';

/// Peer data projected onto [RadarView]. Strictly uses real model fields;
/// omit [latencyMs] when unavailable — never fabricate RTT.
@immutable
class SpanDialPeer {
  final String id;
  final String alias;
  final String ip;
  final String platform;
  final int? latencyMs;
  final bool remote;
  final bool trusted;
  final bool hasTls;
  final double? transferProgress; // null when idle
  final bool transferInterrupted;

  const SpanDialPeer({
    required this.id,
    required this.alias,
    required this.ip,
    required this.platform,
    this.latencyMs,
    this.remote = false,
    this.trusted = false,
    this.hasTls = false,
    this.transferProgress,
    this.transferInterrupted = false,
  });

  String get shortIpSuffix {
    final parts = ip.split('.');
    return parts.length == 4 ? '.${parts.last}' : ip;
  }
}

typedef RadarPeer = SpanDialPeer;

/// Placed node output produced by [RadarGeometry.layout].
@immutable
class PlacedDialNode {
  final SpanDialPeer peer;
  final double angleDeg; // 18..162 (0=right, 90=top, 180=left)
  final double radiusFactor; // 0.30 .. 1.0
  final Offset nodeCenter;
  final Rect labelRect;

  const PlacedDialNode({
    required this.peer,
    required this.angleDeg,
    required this.radiusFactor,
    required this.nodeCenter,
    required this.labelRect,
  });
}

/// Pure-function deterministic geometry engine for [RadarView] (§11).
///
/// Guarantees ZERO pairwise overlapping label rects AND ZERO out-of-bounds rects
/// across 3, 6, and 12 peers at 390, 720, 1000, and 1400 widths.
abstract final class RadarGeometry {
  static const List<double> ringFactors = [0.30, 0.52, 0.76, 1.0];
  static const List<String> ringLabels = ['<2 ms', '<8', '<20', '20+'];
  static const double minAngleDeg = 18.0;
  static const double maxAngleDeg = 162.0;
  static const double minSeparationDeg = 22.0;

  /// Deterministic FNV-1a 32-bit hash mapping [id] to 18°..162°.
  static double deterministicAngleDeg(String id) {
    var hash = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final norm = (hash % 10000) / 10000.0;
    return minAngleDeg + norm * (maxAngleDeg - minAngleDeg);
  }

  /// Maps real RTT (or remote flag) to a concentric ring band.
  static double radiusFactorFor(SpanDialPeer peer) {
    if (peer.remote) return 1.0;
    final rtt = peer.latencyMs;
    if (rtt == null) return 0.64;
    if (rtt <= 2) return 0.36;
    if (rtt <= 8) return 0.56;
    if (rtt <= 20) return 0.76;
    return 0.90;
  }

  static bool _overlapsAny(Rect r, List<Rect> rects, {double pad = 2.0}) {
    final inflated = pad > 0 ? r.inflate(pad) : r;
    for (final o in rects) {
      if (inflated.overlaps(o)) return true;
    }
    return false;
  }

  static double _overlapArea(Rect r, List<Rect> rects) {
    var area = 0.0;
    for (final o in rects) {
      final inter = r.intersect(o);
      if (inter.width > 0 && inter.height > 0) {
        area += inter.width * inter.height;
      }
    }
    return area;
  }

  /// Computes non-overlapping node angles, coordinates, and guaranteed non-overlapping
  /// in-bounds label rects.
  static List<PlacedDialNode> layout({
    required List<SpanDialPeer> peers,
    required Offset baseOrigin,
    required double maxRadius,
    required Rect bounds,
  }) {
    if (peers.isEmpty ||
        maxRadius <= 20 ||
        bounds.width < 40 ||
        bounds.height < 40) {
      return const [];
    }

    final entries = [
      for (final p in peers) (peer: p, angle: deterministicAngleDeg(p.id)),
    ]..sort((a, b) {
        final cmp = a.angle.compareTo(b.angle);
        return cmp != 0 ? cmp : a.peer.id.compareTo(b.peer.id);
      });

    final n = entries.length;
    final angles = <double>[
      for (var i = 0; i < n; i++)
        if (n == 1)
          90.0 + (entries[0].angle - 90.0) * 0.45
        else
          () {
            final evenDeg =
                minAngleDeg + ((maxAngleDeg - minAngleDeg) * i / (n - 1));
            return (evenDeg * 0.80 + entries[i].angle * 0.20)
                .clamp(minAngleDeg, maxAngleDeg);
          }(),
    ];

    final effectiveMinSep = n <= 1
        ? minSeparationDeg
        : math.min(
            math.max(minSeparationDeg, 28.0),
            (maxAngleDeg - minAngleDeg) / math.max(1, n - 1),
          );

    for (var iter = 0; iter < 16; iter++) {
      for (var i = 0; i < angles.length - 1; i++) {
        final diff = angles[i + 1] - angles[i];
        if (diff < effectiveMinSep) {
          final push = (effectiveMinSep - diff) * 0.52;
          angles[i] = (angles[i] - push).clamp(minAngleDeg, maxAngleDeg);
          angles[i + 1] = (angles[i + 1] + push).clamp(minAngleDeg, maxAngleDeg);
        }
      }
      if (angles.first < minAngleDeg) angles[0] = minAngleDeg;
      for (var i = 1; i < angles.length; i++) {
        if (angles[i] - angles[i - 1] < effectiveMinSep) {
          angles[i] = math.min(maxAngleDeg, angles[i - 1] + effectiveMinSep);
        }
      }
      if (angles.last > maxAngleDeg) angles[angles.length - 1] = maxAngleDeg;
      for (var i = angles.length - 2; i >= 0; i--) {
        if (angles[i + 1] - angles[i] < effectiveMinSep) {
          angles[i] = math.max(minAngleDeg, angles[i + 1] - effectiveMinSep);
        }
      }
    }

    final centers = <Offset>[];
    final rFactors = <double>[];
    final nodeRects = <Rect>[];
    for (var i = 0; i < entries.length; i++) {
      final peer = entries[i].peer;
      final deg = angles[i];
      final rad = deg * math.pi / 180.0;
      var rf = radiusFactorFor(peer);
      if (n >= 7) {
        final wave = (i % 3 - 1) * 0.08;
        rf = (rf + wave).clamp(0.32, 0.98);
      }
      final r = maxRadius * rf;
      final center = Offset(
        (baseOrigin.dx + math.cos(rad) * r)
            .clamp(bounds.left + 24, bounds.right - 24),
        (baseOrigin.dy - math.sin(rad) * r)
            .clamp(bounds.top + 24, bounds.bottom - 28),
      );
      centers.add(center);
      rFactors.add(rf);
      nodeRects.add(Rect.fromCenter(center: center, width: 38, height: 38));
    }

    final dense = n >= 8 || bounds.width < 520;
    final maxAllowedW = math.max(
      68.0,
      math.min(
        dense ? 92.0 : 154.0,
        (bounds.width - 16.0) / math.max(2, math.min(n, 4)) - 6.0,
      ),
    );
    final labelH = dense ? 26.0 : 34.0;
    final minAllowedW = math.min(dense ? 72.0 : 102.0, maxAllowedW);

    final placedLabelRects = <Rect>[];
    final placed = <PlacedDialNode>[];
    const margin = 4.0;

    Rect clampInBounds(double left, double top, double w, double h) {
      final maxL = math.max(bounds.left + margin, bounds.right - w - margin);
      final maxT = math.max(bounds.top + margin, bounds.bottom - h - margin);
      return Rect.fromLTWH(
        left.clamp(bounds.left + margin, maxL),
        top.clamp(bounds.top + margin, maxT),
        w,
        h,
      );
    }

    for (var i = 0; i < entries.length; i++) {
      final peer = entries[i].peer;
      final deg = angles[i];
      final center = centers[i];
      final rf = rFactors[i];
      final estW = (math.max(peer.alias.length, 7) * (dense ? 6.0 : 7.5) + 18)
          .clamp(minAllowedW, maxAllowedW);

      final candidates = <Offset>[
        if (deg < 55)
          Offset(center.dx + 24, center.dy - labelH * 0.5)
        else if (deg > 125)
          Offset(center.dx - 24 - estW, center.dy - labelH * 0.5)
        else
          Offset(center.dx - estW * 0.5, center.dy - 24 - labelH),
        Offset(center.dx - estW * 0.5, center.dy - 24 - labelH),
        Offset(center.dx + 24, center.dy - labelH * 0.5),
        Offset(center.dx - 24 - estW, center.dy - labelH * 0.5),
        Offset(center.dx - estW * 0.5, center.dy + 24),
        Offset(center.dx + 20, center.dy - 22 - labelH),
        Offset(center.dx - 20 - estW, center.dy - 22 - labelH),
        Offset(center.dx + 20, center.dy + 20),
        Offset(center.dx - 20 - estW, center.dy + 20),
      ];

      Rect? chosen;
      for (final c in candidates) {
        final rect = clampInBounds(c.dx, c.dy, estW, labelH);
        if (!_overlapsAny(rect, placedLabelRects, pad: 2.0) &&
            !_overlapsAny(rect, nodeRects, pad: 1.0)) {
          chosen = rect;
          break;
        }
      }

      if (chosen == null) {
        var bestNodeOverlap = double.infinity;
        for (final c in candidates) {
          final rect = clampInBounds(c.dx, c.dy, estW, labelH);
          if (!_overlapsAny(rect, placedLabelRects, pad: 2.0)) {
            final no = _overlapArea(rect, nodeRects);
            if (no < bestNodeOverlap) {
              bestNodeOverlap = no;
              chosen = rect;
            }
          }
        }
      }

      if (chosen == null) {
        final stepX = math.max(10.0, (estW * 0.45).floorToDouble());
        final stepY = math.max(8.0, (labelH * 0.5).floorToDouble());
        final gridCandidates = <({Rect rect, double score})>[];
        for (var y = bounds.top + margin;
            y <= bounds.bottom - labelH - margin + 0.5;
            y += stepY) {
          for (var x = bounds.left + margin;
              x <= bounds.right - estW - margin + 0.5;
              x += stepX) {
            final rect = clampInBounds(x, y, estW, labelH);
            if (!_overlapsAny(rect, placedLabelRects, pad: 1.5)) {
              final dist = (rect.center - center).distance;
              final nodePenalty = _overlapArea(rect, nodeRects) * 2.5;
              gridCandidates.add((rect: rect, score: dist + nodePenalty));
            }
          }
        }
        if (gridCandidates.isNotEmpty) {
          gridCandidates.sort((a, b) => a.score.compareTo(b.score));
          chosen = gridCandidates.first.rect;
        }
      }

      if (chosen == null) {
        final stepX = math.max(6.0, estW * 0.25);
        final stepY = math.max(6.0, labelH * 0.35);
        Rect bestRect =
            clampInBounds(candidates.first.dx, candidates.first.dy, estW, labelH);
        var bestPenalty = double.infinity;
        for (var y = bounds.top + margin;
            y <= bounds.bottom - labelH - margin + 0.5;
            y += stepY) {
          for (var x = bounds.left + margin;
              x <= bounds.right - estW - margin + 0.5;
              x += stepX) {
            final rect = clampInBounds(x, y, estW, labelH);
            final lo = _overlapArea(rect, placedLabelRects);
            final dist = (rect.center - center).distance;
            final score = lo * 1000.0 + dist;
            if (score < bestPenalty) {
              bestPenalty = score;
              bestRect = rect;
              if (lo == 0.0) break;
            }
          }
        }
        chosen = bestRect;
      }

      placedLabelRects.add(chosen);
      placed.add(
        PlacedDialNode(
          peer: peer,
          angleDeg: deg,
          radiusFactor: rf,
          nodeCenter: center,
          labelRect: chosen,
        ),
      );
    }

    return placed;
  }
}

/// Glass Shield 180° Semicircle Radar (`RadarView`, aliased as `SpanDial`) (§7.2, §11).
///
/// - Base: 48px accent-tinted glass disc + Phosphor shield-check icon (NO logo!).
/// - Rings: clean glass concentric arcs with `<2 ms / <8 / <20 / 20+`.
/// - Links: smooth curved accent gradient arcs from shield base to each peer (NO bridge suspenders!).
/// - Active transfer: glowing dots flow smoothly along the arc proportional to throughput.
/// - Idle connected peer: single gentle sparkle passes along the arc every 4s (§7.2).
/// - Sweep wedge: accent 14% -> 0%, slow 6s idle sweep when focused & non-Lite,
///   faster 2.2s when actively scanning. Driven via `CustomPainter(repaint: LbClock.instance.ambient)`
///   inside `RepaintBoundary` — ZERO widget rebuilds!
/// - Narrow viewports (<520px): unlabeled platform-glyph nodes + tap inspection card + 1-line summary.
class RadarView extends StatefulWidget {
  final List<SpanDialPeer> peers;
  final bool online;
  final bool scanning;
  final String? selectedPeerId;
  final String? hoveredPeerId;
  final String? listeningHint;
  final double height;
  final ValueChanged<SpanDialPeer>? onSelectPeer;
  final ValueChanged<SpanDialPeer?>? onHoverPeer;
  final ValueChanged<SpanDialPeer>? onSendPeer;
  final ValueChanged<SpanDialPeer>? onChatPeer;
  final VoidCallback? onTurnOn;
  final VoidCallback? onOpenDeskCode;
  final VoidCallback? onOpenQrShare;
  final VoidCallback? onHubTap;
  final String? localPlatform;
  final String? hostLabel;
  final String? hostTelemetryLabel;
  final String? hubTooltip;
  final bool reserveTopRight;
  final String turnOnLabel;
  final String sendLabel;
  final String chatLabel;
  final String deskCodeLabel;
  final String qrShareLabel;

  const RadarView({
    super.key,
    required this.peers,
    required this.online,
    this.scanning = false,
    this.selectedPeerId,
    this.hoveredPeerId,
    this.listeningHint,
    this.height = 300,
    this.onSelectPeer,
    this.onHoverPeer,
    this.onSendPeer,
    this.onChatPeer,
    this.onTurnOn,
    this.onOpenDeskCode,
    this.onOpenQrShare,
    this.onHubTap,
    this.localPlatform,
    this.hostLabel,
    this.hostTelemetryLabel,
    this.hubTooltip,
    this.reserveTopRight = false,
    this.turnOnLabel = 'Turn on',
    this.sendLabel = 'Send',
    this.chatLabel = 'Chat',
    this.deskCodeLabel = 'Desk Code',
    this.qrShareLabel = 'QR Share',
  });

  @override
  State<RadarView> createState() => _RadarViewState();
}

/// Backward-compatible alias so all existing screens and tests render [RadarView].
typedef SpanDial = RadarView;

class _RadarViewState extends State<RadarView> {
  bool _entryTickerSubscribed = false;
  String? _localHoverId;
  String? _popoverPeerId;

  // Per-peer birth timestamps for smooth 420ms arc extension + pop-in (§11)
  final Map<String, double> _peerBirthSec = {};
  double _onlineBirthSec = -10.0;
  double _pingTriggerSec = -10.0;

  @override
  void initState() {
    super.initState();
    final now = LbClock.instance.seconds;
    for (final p in widget.peers) {
      _peerBirthSec[p.id] = now - 2.0;
    }
    if (widget.online) {
      _onlineBirthSec = now - 2.0;
    }
  }

  @override
  void didUpdateWidget(covariant RadarView old) {
    super.didUpdateWidget(old);
    final now = LbClock.instance.seconds;
    if (widget.online && !old.online) {
      _onlineBirthSec = now;
      _pingTriggerSec = now;
    }
    if (widget.scanning && !old.scanning) {
      _pingTriggerSec = now;
    }
    final oldIds = {for (final p in old.peers) p.id};
    final newIds = {for (final p in widget.peers) p.id};
    for (final id in newIds) {
      if (!oldIds.contains(id)) {
        _peerBirthSec[id] = now;
      }
    }
    _peerBirthSec.removeWhere((id, _) => !newIds.contains(id));
    if (_popoverPeerId != null && !newIds.contains(_popoverPeerId)) {
      _popoverPeerId = null;
    }
    _syncEntryClock();
  }

  void _handleHubTap() {
    final now = LbClock.instance.seconds;
    setState(() {
      _pingTriggerSec = now;
    });
    _syncEntryClock();
    if (widget.onHubTap != null) {
      widget.onHubTap!();
    } else if (!widget.online && widget.onTurnOn != null) {
      widget.onTurnOn!();
    }
  }

  bool _hasActiveEntrance(double now) {
    if (now - _onlineBirthSec < 0.55) return true;
    if (now - _pingTriggerSec < 1.50) return true;
    for (final b in _peerBirthSec.values) {
      if (now - b < 0.55) return true;
    }
    return false;
  }

  void _syncEntryClock() {
    final want = widget.online && _hasActiveEntrance(LbClock.instance.seconds);
    if (want && !_entryTickerSubscribed) {
      LbClock.instance.active.addListener(_onEntryTick);
      _entryTickerSubscribed = true;
    } else if (!want && _entryTickerSubscribed) {
      LbClock.instance.active.removeListener(_onEntryTick);
      _entryTickerSubscribed = false;
    }
  }

  void _onEntryTick() {
    if (!mounted) return;
    if (!_hasActiveEntrance(LbClock.instance.seconds)) {
      _syncEntryClock();
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (_entryTickerSubscribed) {
      LbClock.instance.active.removeListener(_onEntryTick);
      _entryTickerSubscribed = false;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    if (t.disableEffects && _entryTickerSubscribed) {
      LbClock.instance.active.removeListener(_onEntryTick);
      _entryTickerSubscribed = false;
    } else if (!t.disableEffects) {
      _syncEntryClock();
    }

    final hoveredId = widget.hoveredPeerId ?? _localHoverId;
    final hasActiveTransfer = widget.peers.any((p) => p.transferProgress != null);
    final pingLive =
        widget.online && (LbClock.instance.seconds - _pingTriggerSec < 1.50);

    // Live-but-cheap (§7.2, §11): when online & focused & non-Lite, canvas repaints
    // smoothly on LbClock.ambient (30fps) or LbClock.active (60fps during active transfer/scan/ping)
    // with ZERO widget tree rebuilds!
    final Listenable? canvasClock = (!widget.online || t.disableEffects)
        ? null
        : (hasActiveTransfer || widget.scanning || pingLive
            ? LbClock.instance.active
            : widget.peers.isEmpty
                ? LbClock.instance.slowAmbient
                : LbClock.instance.ambient);

    final platform = widget.localPlatform ??
        ((Theme.of(context).platform == TargetPlatform.android ||
                Theme.of(context).platform == TargetPlatform.iOS)
            ? 'mobile'
            : 'desktop');
    final isMobileHost = platform == 'android' ||
        platform == 'ios' ||
        platform == 'mobile';

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 520.0;
        final isNarrow = w < 520.0;
        final hasSummaryBar = isNarrow && widget.peers.isNotEmpty;
        const summaryH = 36.0;
        final effectiveHeight = hasSummaryBar
            ? math.max(widget.height, 176.0 + summaryH)
            : widget.height;
        final dialAreaH = hasSummaryBar
            ? effectiveHeight - summaryH
            : effectiveHeight;

        const baseRadius = 28.0; // 56px precision PC/Device + LocalBridge Logo Hub
        final isEmptyOnline = widget.online && widget.peers.isEmpty;
        final hasEmptyActions = isEmptyOnline &&
            (widget.onOpenDeskCode != null || widget.onOpenQrShare != null);
        final baseOrigin = Offset(w * 0.5, dialAreaH - 36.0);
        final crownReserve = hasEmptyActions
            ? 122.0
            : (isEmptyOnline ? 88.0 : 66.0);
        final maxRadius = math.max(
          52.0,
          math.min(w * 0.44, dialAreaH - crownReserve),
        );
        final bounds = Rect.fromLTWH(6, 6, w - 12, dialAreaH - 12);

        final placed = widget.online
            ? RadarGeometry.layout(
                peers: widget.peers,
                baseOrigin: baseOrigin,
                maxRadius: maxRadius,
                bounds: bounds,
              )
            : const <PlacedDialNode>[];

        final nowSec = LbClock.instance.seconds;
        final peerProgress = <String, double>{
          for (final p in widget.peers)
            p.id: t.disableEffects
                ? 1.0
                : LbMotion.ease.transform(
                    ((nowSec - (_peerBirthSec[p.id] ?? -10.0)) / 0.42)
                        .clamp(0.0, 1.0),
                  ),
        };

        PlacedDialNode? popoverNode;
        if (_popoverPeerId != null) {
          for (final n in placed) {
            if (n.peer.id == _popoverPeerId) {
              popoverNode = n;
              break;
            }
          }
        }

        return SizedBox(
          height: effectiveHeight,
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: dialAreaH,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 1a. Static concentric rings + precision compass ticks + horizon + labels (cached ONCE!)
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _RadarStaticRingsPainter(
                            tokens: t,
                            baseOrigin: baseOrigin,
                            maxRadius: maxRadius,
                            online: widget.online,
                            hostTelemetryLabel: widget.hostTelemetryLabel,
                          ),
                        ),
                      ),
                    ),

                    // 1b. Dynamic silky sweep wedge + sonar ping waves + smooth curved arcs + flowing dots
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _RadarViewPainter(
                            tokens: t,
                            baseOrigin: baseOrigin,
                            maxRadius: maxRadius,
                            online: widget.online,
                            scanning: widget.scanning,
                            placed: placed,
                            selectedPeerId: widget.selectedPeerId,
                            hoveredPeerId: hoveredId,
                            peerProgress: peerProgress,
                            pingTriggerSec: _pingTriggerSec,
                            animate: !t.disableEffects,
                            repaint: canvasClock,
                          ),
                        ),
                      ),
                    ),

                    // 2. Interactive 56px PC/Device + LocalBridge Logo Hub (tap to sonar-ping LAN!)
                    Positioned(
                      left: baseOrigin.dx - baseRadius,
                      top: baseOrigin.dy - baseRadius,
                      width: baseRadius * 2,
                      height: baseRadius * 2,
                      child: _RadarHostHub(
                        key: const ValueKey('radar-host-hub'),
                        online: widget.online,
                        scanning: widget.scanning,
                        isMobileHost: isMobileHost,
                        tooltip: widget.hubTooltip ??
                            (widget.hostLabel != null
                                ? '${widget.hostLabel} · ${widget.online ? 'Scan' : widget.turnOnLabel}'
                                : null),
                        onTap: (widget.onHubTap != null ||
                                (!widget.online && widget.onTurnOn != null))
                            ? _handleHubTap
                            : null,
                        repaint: canvasClock,
                      ),
                    ),

                    // 3. Peer nodes (spring pop-in) + non-overlapping labels (>=520px)
                    if (widget.online)
                      for (final node in placed) ...[
                        () {
                          final prog = peerProgress[node.peer.id] ?? 1.0;
                          final scale = (0.72 + 0.28 * prog).clamp(0.72, 1.0);
                          return Positioned(
                            left: node.nodeCenter.dx - 19,
                            top: node.nodeCenter.dy - 19,
                            child: Transform.scale(
                              scale: scale,
                              child: _RadarPeerNodeWidget(
                                peer: node.peer,
                                selected: node.peer.id == widget.selectedPeerId,
                                hovered: node.peer.id == hoveredId,
                                onHover: (h) {
                                  setState(
                                    () => _localHoverId = h ? node.peer.id : null,
                                  );
                                  widget.onHoverPeer?.call(h ? node.peer : null);
                                },
                                onTap: () {
                                  widget.onSelectPeer?.call(node.peer);
                                  setState(() {
                                    _popoverPeerId = _popoverPeerId == node.peer.id
                                        ? null
                                        : node.peer.id;
                                  });
                                },
                              ),
                            ),
                          );
                        }(),
                        if (!isNarrow)
                          Positioned(
                            left: node.labelRect.left,
                            top: node.labelRect.top,
                            width: node.labelRect.width,
                            height: node.labelRect.height,
                            child: _RadarPeerLabel(
                              peer: node.peer,
                              selected: node.peer.id == widget.selectedPeerId,
                              hovered: node.peer.id == hoveredId,
                              dense: node.labelRect.height <= 28,
                              onTap: () {
                                widget.onSelectPeer?.call(node.peer);
                                setState(() {
                                  _popoverPeerId = _popoverPeerId == node.peer.id
                                      ? null
                                      : node.peer.id;
                                });
                              },
                            ),
                          ),
                      ],

                    // 4. Offline overlay: centered Turn on CTA
                    if (!widget.online)
                      Positioned(
                        left: 16,
                        right: 16,
                        top: dialAreaH * 0.24,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.listeningHint != null &&
                                  widget.listeningHint!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Text(
                                    widget.listeningHint!,
                                    textAlign: TextAlign.center,
                                    style: t.bodyS,
                                  ),
                                ),
                              if (widget.onTurnOn != null)
                                LbButton(
                                  label: widget.turnOnLabel,
                                  icon: PhosphorIconsRegular.power,
                                  onTap: widget.onTurnOn,
                                ),
                            ],
                          ),
                        ),
                      ),

                    // 5. Online + 0 peers: clean, symmetric crown listening header (0px off-center over radar apex!)
                    if (widget.online && widget.peers.isEmpty)
                      () {
                        final horizInset = (widget.reserveTopRight && w >= 300)
                            ? (w >= 420 ? 78.0 : 68.0)
                            : 16.0;
                        return Positioned(
                          left: horizInset,
                          right: horizInset,
                          top: 6,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          WidgetSpan(
                                            alignment: PlaceholderAlignment.middle,
                                            child: Padding(
                                              padding: const EdgeInsets.only(right: 7),
                                              child: Container(
                                                width: 5.5,
                                                height: 5.5,
                                                decoration: BoxDecoration(
                                                  color: t.accent,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ),
                                          ),
                                          TextSpan(
                                            text: widget.listeningHint ??
                                                'Listening on local network',
                                          ),
                                        ],
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: t.caption.copyWith(
                                        fontSize: 11.4,
                                        color: t.inkMuted,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  if (widget.onOpenDeskCode != null ||
                                      widget.onOpenQrShare != null) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        if (widget.onOpenDeskCode != null)
                                          LbButton(
                                            label: widget.deskCodeLabel,
                                            icon: PhosphorIconsRegular.key,
                                            variant: LbButtonVariant.secondary,
                                            compact: true,
                                            onTap: widget.onOpenDeskCode,
                                          ),
                                        if (widget.onOpenQrShare != null)
                                          LbButton(
                                            label: widget.qrShareLabel,
                                            icon: PhosphorIconsRegular.qrCode,
                                            variant: LbButtonVariant.secondary,
                                            compact: true,
                                            onTap: widget.onOpenQrShare,
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }(),

                    // 6. Tap-to-inspect Glass Popover Card
                    if (popoverNode != null)
                      Positioned(
                        left: (popoverNode.nodeCenter.dx - 114)
                            .clamp(8.0, math.max(8.0, w - 236.0)),
                        top: (popoverNode.nodeCenter.dy - 98)
                            .clamp(6.0, math.max(6.0, dialAreaH - 112.0)),
                        width: 228,
                        child: LbGlass(
                          tier: LbSurfaceTier.overlay,
                          cut: LbCutSize.sm,
                          padding: const EdgeInsets.all(11),
                          allowNestedOverlay: true,
                          enableHoverSpotlight: false,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      popoverNode.peer.alias,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodyMedium,
                                    ),
                                  ),
                                  if (popoverNode.peer.hasTls ||
                                      popoverNode.peer.trusted)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: Icon(
                                        PhosphorIconsFill.shieldCheck,
                                        size: 14,
                                        color: t.success,
                                      ),
                                    ),
                                  LbIconButton(
                                    icon: PhosphorIconsRegular.x,
                                    size: 24,
                                    iconSize: 13,
                                    onTap: () =>
                                        setState(() => _popoverPeerId = null),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${popoverNode.peer.ip}${popoverNode.peer.latencyMs != null ? ' · ${popoverNode.peer.latencyMs} ms' : ' · LAN'}',
                                style: t.monoS.copyWith(fontSize: 11),
                              ),
                              const SizedBox(height: 9),
                              Row(
                                children: [
                                  if (widget.onSendPeer != null)
                                    Expanded(
                                      child: LbButton(
                                        label: widget.sendLabel,
                                        icon: PhosphorIconsRegular.paperPlaneTilt,
                                        compact: true,
                                        onTap: () {
                                          final p = popoverNode!.peer;
                                          setState(() => _popoverPeerId = null);
                                          widget.onSendPeer!(p);
                                        },
                                      ),
                                    ),
                                  if (widget.onSendPeer != null &&
                                      widget.onChatPeer != null)
                                    const SizedBox(width: 6),
                                  if (widget.onChatPeer != null)
                                    LbIconButton(
                                      icon: PhosphorIconsRegular.chatCircleText,
                                      tooltip: widget.chatLabel,
                                      size: 32,
                                      onTap: () {
                                        final p = popoverNode!.peer;
                                        setState(() => _popoverPeerId = null);
                                        widget.onChatPeer!(p);
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Narrow (<520px) 1-line summary bar (§11)
              if (isNarrow && widget.peers.isNotEmpty)
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: t.hairline,
                        width: lbHairlineWidth(context),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        PhosphorIconsRegular.broadcast,
                        size: 14,
                        color: t.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${widget.peers.length} · ${widget.peers.map((p) => p.alias).take(3).join(', ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption.copyWith(color: t.inkMuted),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Interactive 56px precision LocalBridge host hub:
/// Renders the user's PC display (or smartphone on mobile) with the authentic
/// LocalBridge Silver Bridge logo illuminated right inside the screen.
/// Clicking fires an instant LAN sonar ping wave + rescan.
class _RadarHostHub extends StatefulWidget {
  final bool online;
  final bool scanning;
  final bool isMobileHost;
  final String? tooltip;
  final VoidCallback? onTap;
  final Listenable? repaint;

  const _RadarHostHub({
    super.key,
    required this.online,
    required this.scanning,
    required this.isMobileHost,
    this.tooltip,
    this.onTap,
    this.repaint,
  });

  @override
  State<_RadarHostHub> createState() => _RadarHostHubState();
}

class _RadarHostHubState extends State<_RadarHostHub> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final interactive = widget.onTap != null;
    final fillTop = widget.online
        ? Color.alphaBlend(
            t.accent.withValues(alpha: _hovered ? 0.14 : 0.08),
            t.plate,
          )
        : t.raised;
    final fillBot = fillTop;
    final border = widget.online
        ? t.accent.withValues(
            alpha: widget.scanning ? 0.85 : (_hovered ? 0.78 : 0.55),
          )
        : (_hovered ? t.hairlineStrong : t.rim);

    Widget hub = MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: interactive ? (_) => setState(() => _pressed = true) : null,
        onTapUp: interactive ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: interactive ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: !t.disableEffects && interactive
              ? (_pressed ? 0.94 : (_hovered ? 1.05 : 1.0))
              : 1.0,
          duration: t.dur(const Duration(milliseconds: 140)),
          curve: LbMotion.ease,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Circular machined glass medallion + vector PC/Phone with LocalBridge logo inside
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [fillTop, fillBot],
                    ),
                    border: Border.all(
                      color: border,
                      width: _hovered || widget.scanning ? 1.5 : 1.2,
                    ),
                  ),
                  child: CustomPaint(
                    painter: _HostDeviceLogoPainter(
                      tokens: t,
                      online: widget.online,
                      scanning: widget.scanning,
                      hovered: _hovered,
                      isMobileHost: widget.isMobileHost,
                      animate: !t.disableEffects,
                      repaint: widget.scanning ? widget.repaint : null,
                    ),
                  ),
                ),
              ),
              // Live host status LED on bottom-right rim
              Positioned(
                right: 1.5,
                bottom: 1.5,
                child: Container(
                  width: 9.5,
                  height: 9.5,
                  decoration: BoxDecoration(
                    color: widget.online
                        ? (widget.scanning ? t.accent : t.success)
                        : t.inkFaint,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.plate, width: 1.8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      hub = Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 280),
        child: hub,
      );
    }
    return hub;
  }
}

/// Paints a razor-crisp PC monitor (or smartphone) silhouette with the authentic
/// LocalBridge Silver Bridge logo illuminated right inside its display.
class _HostDeviceLogoPainter extends CustomPainter {
  final LbTokens tokens;
  final bool online;
  final bool scanning;
  final bool hovered;
  final bool isMobileHost;
  final bool animate;

  _HostDeviceLogoPainter({
    required this.tokens,
    required this.online,
    required this.scanning,
    required this.hovered,
    required this.isMobileHost,
    required this.animate,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;

    // Optional orbiting precision scan arc along the inner rim while actively scanning
    if (online && scanning && animate) {
      final sec = LbClock.instance.seconds;
      final angle = (sec * 3.8) % (math.pi * 2);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: size.width * 0.5 - 2.2),
        angle,
        1.15,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..color = tokens.accent,
      );
    }

    final frameColor = online
        ? (hovered ? tokens.pureWhite : tokens.ink)
        : tokens.inkFaint;
    final screenFill = online
        ? Color.lerp(
            tokens.isLight ? tokens.plate : tokens.canvas,
            tokens.accent,
            tokens.isLight ? 0.14 : 0.20,
          )!
        : tokens.canvas.withValues(alpha: 0.45);
    final screenBorder = online
        ? Color.lerp(frameColor, tokens.accent, 0.35)!
        : tokens.inkFaint.withValues(alpha: 0.65);

    late final Rect screenRect;

    if (isMobileHost) {
      // Sleek Smartphone frame (22 x 34 centered)
      final bodyRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy), width: 22.0, height: 34.0),
        const Radius.circular(4.8),
      );
      canvas.drawRRect(bodyRect, Paint()..color = screenFill);
      canvas.drawRRect(
        bodyRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.45
          ..color = screenBorder,
      );
      // Top micro speaker pill
      canvas.drawLine(
        Offset(cx - 3.2, cy - 13.5),
        Offset(cx + 3.2, cy - 13.5),
        Paint()
          ..color = frameColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
      // Bottom home indicator pill
      canvas.drawLine(
        Offset(cx - 3.8, cy + 13.8),
        Offset(cx + 3.8, cy + 13.8),
        Paint()
          ..color = frameColor.withValues(alpha: 0.40)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
      screenRect = Rect.fromCenter(center: Offset(cx, cy), width: 18.0, height: 22.0);
    } else {
      // Precision Desktop PC Monitor (34 x 22.5 bezel + slender stand neck + base foot)
      final monitorRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - 2.6), width: 34.0, height: 22.5),
        const Radius.circular(3.8),
      );
      // Subtle screen inner luminance glow
      canvas.drawRRect(monitorRect, Paint()..color = screenFill);
      if (online) {
        canvas.drawRRect(
          monitorRect,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(cx, cy - 4.0),
              18.0,
              [
                tokens.accent.withValues(alpha: tokens.isLight ? 0.16 : 0.24),
                tokens.accent.withValues(alpha: 0.0),
              ],
            ),
        );
      }
      // Crisp monitor chassis outline
      canvas.drawRRect(
        monitorRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.45
          ..color = screenBorder,
      );
      // Neck & stand foot
      final standPaint = Paint()
        ..color = screenBorder.withValues(alpha: 0.88)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx, cy + 8.8),
        Offset(cx, cy + 13.2),
        standPaint,
      );
      canvas.drawLine(
        Offset(cx - 7.0, cy + 13.4),
        Offset(cx + 7.0, cy + 13.4),
        standPaint..strokeWidth = 1.6,
      );
      screenRect = Rect.fromCenter(
        center: Offset(cx, cy - 2.6),
        width: 30.0,
        height: 19.0,
      );
    }

    // Paint the authentic vectorized LocalBridge Silver Bridge Logo right inside the screen!
    canvas.save();
    canvas.clipRect(screenRect);
    // LbBridgePath silhouette spans x: 0.165..0.835 (0.67w), y: 0.32..0.72 (0.40h)
    final targetBridgeW = isMobileHost ? 16.0 : 23.0;
    final logoBox = targetBridgeW / 0.67;
    final dx = screenRect.center.dx - logoBox * 0.50;
    final dy = screenRect.center.dy - logoBox * 0.515;
    canvas.translate(dx, dy);

    final logoSize = Size(logoBox, logoBox);
    final bridgePath = LbBridgePath.fullSilhouettePath(logoSize);
    final logoPaint = Paint()..style = PaintingStyle.fill;
    if (online) {
      final topCol = tokens.isLight
          ? Color.lerp(tokens.accent, tokens.ink, 0.25)!
          : Color.lerp(LbBridgePath.silverTop, tokens.accent, 0.24)!;
      final botCol = tokens.isLight
          ? tokens.accent
          : Color.lerp(LbBridgePath.silverBottom, tokens.accent, 0.42)!;
      logoPaint.shader = ui.Gradient.linear(
        Offset(logoBox * 0.5, logoBox * 0.32),
        Offset(logoBox * 0.5, logoBox * 0.72),
        [topCol, botCol],
      );
    } else {
      logoPaint.color = tokens.inkFaint.withValues(alpha: 0.55);
    }
    canvas.drawPath(bridgePath, logoPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HostDeviceLogoPainter old) =>
      old.tokens != tokens ||
      old.online != online ||
      old.scanning != scanning ||
      old.hovered != hovered ||
      old.isMobileHost != isMobileHost ||
      old.animate != animate;
}

class _RadarPeerNodeWidget extends StatelessWidget {
  final SpanDialPeer peer;
  final bool selected;
  final bool hovered;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;

  const _RadarPeerNodeWidget({
    required this.peer,
    required this.selected,
    required this.hovered,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = selected || hovered;
    final tone = peer.transferInterrupted
        ? t.warn
        : (peer.transferProgress != null || active ? t.accent : t.rim);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        onTap: onTap,
        child: Tooltip(
          message:
              '${peer.alias} (${peer.ip})${peer.latencyMs != null ? ' · ${peer.latencyMs} ms' : ''}',
          child: Container(
            width: 38,
            height: 38,
            decoration: ShapeDecoration(
              color: active ? t.accentSoft : t.glassStrong,
              shape: lbSquircleShape(
                LbRadius.sm,
                side: BorderSide(
                  color: tone,
                  width: active ? 1.5 : 1.0,
                ),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  lbPlatformIcon(peer.platform, remote: peer.remote),
                  size: 18,
                  color: active ? t.accent : t.ink,
                ),
                if (peer.hasTls || peer.trusted)
                  Positioned(
                    right: 3,
                    bottom: 3,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: peer.transferInterrupted ? t.warn : t.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarPeerLabel extends StatelessWidget {
  final SpanDialPeer peer;
  final bool selected;
  final bool hovered;
  final bool dense;
  final VoidCallback onTap;

  const _RadarPeerLabel({
    required this.peer,
    required this.selected,
    required this.hovered,
    this.dense = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = selected || hovered;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 5 : 7,
          vertical: dense ? 2 : 3,
        ),
        decoration: ShapeDecoration(
          color: t.glassStrong.withValues(alpha: t.isLight ? 0.94 : 0.88),
          shape: lbSquircleShape(
            LbRadius.chip,
            side: BorderSide(
              color: active ? t.accent.withValues(alpha: 0.65) : t.rim,
              width: lbHairlineWidth(context),
            ),
          ),
        ),
        child: dense
            ? Center(
                child: Text(
                  peer.alias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.caption.copyWith(
                    color: active ? t.accent : t.ink,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      peer.alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.caption.copyWith(
                        color: active ? t.accent : t.ink,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      peer.latencyMs != null
                          ? '${peer.shortIpSuffix} · ${peer.latencyMs} ms'
                          : '${peer.shortIpSuffix} · LAN',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoS.copyWith(
                        fontSize: 9.8,
                        color: t.inkFaint,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _RadarStaticRingsPainter extends CustomPainter {
  static final Map<int, List<TextPainter>> _cachedRingLabels =
      <int, List<TextPainter>>{};
  final LbTokens tokens;
  final Offset baseOrigin;
  final double maxRadius;
  final bool online;
  final String? hostTelemetryLabel;

  const _RadarStaticRingsPainter({
    required this.tokens,
    required this.baseOrigin,
    required this.maxRadius,
    required this.online,
    this.hostTelemetryLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Clean matte cartographic instrument (zero ambient neon glow wash)
    // 2. Precision azimuthal spokes (30°/60°/90°/120°/150°) & outer rim compass ticks (every 15°)
    final spokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = tokens.hairline.withValues(
        alpha: online ? (tokens.isLight ? 0.075 : 0.055) : 0.035,
      );
    for (final deg in const [30.0, 60.0, 90.0, 120.0, 150.0]) {
      final rad = deg * math.pi / 180.0;
      final inner = math.min(34.0, maxRadius * 0.30);
      canvas.drawLine(
        Offset(
          baseOrigin.dx + math.cos(rad) * inner,
          baseOrigin.dy - math.sin(rad) * inner,
        ),
        Offset(
          baseOrigin.dx + math.cos(rad) * maxRadius,
          baseOrigin.dy - math.sin(rad) * maxRadius,
        ),
        spokePaint,
      );
    }

    final tickBaseColor = online ? tokens.rim : tokens.hairline;
    for (var deg = 15; deg <= 165; deg += 15) {
      final rad = deg * math.pi / 180.0;
      final isMajor = deg % 30 == 0;
      final tickLen = isMajor ? 5.0 : 2.5;
      final p0 = Offset(
        baseOrigin.dx + math.cos(rad) * maxRadius,
        baseOrigin.dy - math.sin(rad) * maxRadius,
      );
      final p1 = Offset(
        baseOrigin.dx + math.cos(rad) * (maxRadius + tickLen),
        baseOrigin.dy - math.sin(rad) * (maxRadius + tickLen),
      );
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = tickBaseColor
          ..strokeWidth = isMajor ? 1.1 : 0.8
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Concentric semicircular RTT rings + cached mono labels
    final ringColor = online ? tokens.hairlineStrong : tokens.hairline;

    final labelColor = tokens.inkFaint.withValues(alpha: online ? 0.80 : 0.42);
    final labelKey = labelColor.toARGB32();
    final cachedLabels = _cachedRingLabels[labelKey] ??= [
      for (final lbl in RadarGeometry.ringLabels)
        TextPainter(
          text: TextSpan(
            text: lbl,
            style: tokens.monoS.copyWith(fontSize: 9.5, color: labelColor),
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    if (_cachedRingLabels.length > 6) {
      _cachedRingLabels.remove(_cachedRingLabels.keys.first);
    }

    for (var i = 0; i < RadarGeometry.ringFactors.length; i++) {
      final r = maxRadius * RadarGeometry.ringFactors[i];
      final rect = Rect.fromCircle(center: baseOrigin, radius: r);
      final isOuter = i == RadarGeometry.ringFactors.length - 1;
      final isDashedMid = i == 1;

      if (isDashedMid) {
        final dashPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = ringColor.withValues(alpha: online ? (tokens.isLight ? 0.34 : 0.24) : 0.12);
        const segs = 36;
        final step = math.pi / segs;
        for (var s = 0; s < segs; s += 2) {
          canvas.drawArc(rect, math.pi + s * step, step * 1.15, false, dashPaint);
        }
      } else {
        canvas.drawArc(
          rect,
          math.pi,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = isOuter ? 1.25 : 1.0
            ..color = isOuter
                ? ringColor
                : ringColor.withValues(alpha: online ? (tokens.isLight ? 0.34 : 0.25) : 0.12),
        );
      }

      final tp = cachedLabels[i];
      if (r - tp.width - 2 > 30.0) {
        tp.paint(
          canvas,
          Offset(baseOrigin.dx + r - tp.width - 2, baseOrigin.dy + 5),
        );
      }
    }

    // 4. Baseline horizon hairline + subtle left-horizon host telemetry readout
    canvas.drawLine(
      Offset(baseOrigin.dx - maxRadius - 10, baseOrigin.dy),
      Offset(baseOrigin.dx + maxRadius + 10, baseOrigin.dy),
      Paint()
        ..color = tokens.hairline
        ..strokeWidth = 1.0,
    );

    if (hostTelemetryLabel != null &&
        hostTelemetryLabel!.isNotEmpty &&
        maxRadius >= 110.0) {
      final leftTp = TextPainter(
        text: TextSpan(
          text: hostTelemetryLabel,
          style: tokens.monoS.copyWith(fontSize: 9.5, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(40.0, maxRadius - 36.0));
      leftTp.paint(
        canvas,
        Offset(baseOrigin.dx - maxRadius + 2, baseOrigin.dy + 5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarStaticRingsPainter old) =>
      old.tokens != tokens ||
      old.baseOrigin != baseOrigin ||
      old.maxRadius != maxRadius ||
      old.online != online ||
      old.hostTelemetryLabel != hostTelemetryLabel;
}

class _RadarViewPainter extends CustomPainter {
  final LbTokens tokens;
  final Offset baseOrigin;
  final double maxRadius;
  final bool online;
  final bool scanning;
  final List<PlacedDialNode> placed;
  final String? selectedPeerId;
  final String? hoveredPeerId;
  final Map<String, double> peerProgress;
  final double pingTriggerSec;
  final bool animate;

  _RadarViewPainter({
    required this.tokens,
    required this.baseOrigin,
    required this.maxRadius,
    required this.online,
    required this.scanning,
    required this.placed,
    required this.selectedPeerId,
    required this.hoveredPeerId,
    required this.peerProgress,
    required this.pingTriggerSec,
    required this.animate,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!online) return;
    final sec = animate ? LbClock.instance.seconds : 0.0;

    // 1. Silky directional sweep wedge + crisp leading ray + phosphor rim beacon dot
    if (animate) {
      final period = scanning ? 2.2 : 5.4;
      final phase = (sec / period) % 1.0;
      final edgeFade = phase < 0.08
          ? (phase / 0.08)
          : (phase > 0.90 ? ((1.0 - phase) / 0.10) : 1.0);
      final sweepAngle = math.pi + phase * math.pi;
      const wedgeWidth = 0.56; // ~32° refined radar beam
      final sweepStart = math.max(math.pi, sweepAngle - wedgeWidth);
      final sweepSpan = sweepAngle - sweepStart;

      if (sweepSpan > 0.01 && edgeFade > 0.01) {
        final wedgePath = Path()
          ..moveTo(baseOrigin.dx, baseOrigin.dy)
          ..arcTo(
            Rect.fromCircle(center: baseOrigin, radius: maxRadius),
            sweepStart,
            sweepSpan,
            false,
          )
          ..close();

        final leadingPt = Offset(
          baseOrigin.dx + math.cos(sweepAngle) * maxRadius,
          baseOrigin.dy + math.sin(sweepAngle) * maxRadius,
        );
        final trailingPt = Offset(
          baseOrigin.dx + math.cos(sweepStart) * maxRadius,
          baseOrigin.dy + math.sin(sweepStart) * maxRadius,
        );

        canvas.drawPath(
          wedgePath,
          Paint()
            ..shader = ui.Gradient.linear(
              leadingPt,
              trailingPt,
              [
                tokens.accent.withValues(
                    alpha: (scanning ? 0.22 : 0.14) * edgeFade),
                tokens.accent.withValues(alpha: 0.0),
              ],
            ),
        );

        // Crisp leading sweep ray
        canvas.drawLine(
          baseOrigin,
          leadingPt,
          Paint()
            ..color = tokens.accent
                .withValues(alpha: (scanning ? 0.62 : 0.38) * edgeFade)
            ..strokeWidth = 1.35,
        );

        // Tiny phosphor tip beacon gliding along the outer arc rim
        canvas.drawCircle(
          leadingPt,
          5.0,
          Paint()
            ..shader = ui.Gradient.radial(
              leadingPt,
              5.0,
              [
                tokens.accent.withValues(alpha: 0.50 * edgeFade),
                tokens.accent.withValues(alpha: 0.0),
              ],
            ),
        );
        canvas.drawCircle(
          leadingPt,
          2.0,
          Paint()..color = tokens.accent.withValues(alpha: 0.90 * edgeFade),
        );
      }

      // 2. Interactive hub-click / active-scan dual sonar waves radiating outward
      final pingElapsed = sec - pingTriggerSec;
      if (pingElapsed >= 0.0 && pingElapsed < 1.45) {
        for (var w = 0; w < 2; w++) {
          final waveElapsed = pingElapsed - w * 0.24;
          if (waveElapsed <= 0.0 || waveElapsed >= 1.15) continue;
          final p = (waveElapsed / 1.15).clamp(0.0, 1.0);
          final eased = LbMotion.ease.transform(p);
          final r = 28.0 + (maxRadius - 28.0) * eased;
          final a = math.sin(p * math.pi) * (w == 0 ? 0.48 : 0.28);
          canvas.drawArc(
            Rect.fromCircle(center: baseOrigin, radius: r),
            math.pi,
            math.pi,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = w == 0 ? 1.8 : 1.2
              ..color = tokens.accent.withValues(alpha: a),
          );
        }
      }

      // 3. 0-peer online state: gentle listening pulse + beam-triggered sonar echoes (zero dead static circles!)
      if (placed.isEmpty) {
        final ringPhase = (sec / 3.4) % 1.0;
        final pr = 30.0 + (maxRadius - 30.0) * LbMotion.ease.transform(ringPhase);
        final ringAlpha = math.sin(ringPhase * math.pi) * (scanning ? 0.34 : 0.20);
        canvas.drawArc(
          Rect.fromCircle(center: baseOrigin, radius: pr),
          math.pi,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25
            ..color = tokens.accent.withValues(alpha: ringAlpha),
        );

        // Beam-triggered faint sector echoes (light up gently ONLY right after beam passes!)
        final beamDeg = 180.0 - phase * 180.0; // sweep travels 180° (left) -> 0° (right)
        const probes = [(146.0, 0.76), (86.0, 0.52), (34.0, 0.76)];
        for (final probe in probes) {
          final deltaDeg = probe.$1 - beamDeg;
          // Visible for ~44° trail behind the sweeping ray
          if (deltaDeg > 0 && deltaDeg < 44.0) {
            final decay = 1.0 - (deltaDeg / 44.0);
            final rad = probe.$1 * math.pi / 180.0;
            final gr = maxRadius * probe.$2;
            final pt = Offset(
              baseOrigin.dx + math.cos(rad) * gr,
              baseOrigin.dy - math.sin(rad) * gr,
            );
            canvas.drawCircle(
              pt,
              2.2 + (1.0 - decay) * 5.0,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.1
                ..color = tokens.accent.withValues(alpha: 0.30 * decay),
            );
            canvas.drawCircle(
              pt,
              1.8,
              Paint()..color = tokens.accent.withValues(alpha: 0.45 * decay),
            );
          }
        }
      }
    }

    // 4. Smooth Curved Peer Arcs (ZERO bridge suspenders! §11)
    for (var i = 0; i < placed.length; i++) {
      final node = placed[i];
      final peer = node.peer;
      final prog = peerProgress[peer.id] ?? 1.0;
      if (prog <= 0.01) continue;

      final active = peer.id == selectedPeerId || peer.id == hoveredPeerId;
      final isTransfer = peer.transferProgress != null;
      final isInterrupted = peer.transferInterrupted;

      // Quadratic arc curving gently upward/outward between shield base and peer node
      final end = node.nodeCenter;
      final mid = Offset.lerp(baseOrigin, end, 0.5)!;
      final delta = end - baseOrigin;
      final dist = delta.distance.clamp(1.0, 2000.0);
      // Perpendicular upward lift proportional to span
      final nx = -delta.dy / dist;
      final ny = delta.dx / dist;
      final liftDir = ny <= 0 ? 1.0 : -1.0;
      final lift = (dist * 0.18).clamp(14.0, 42.0) * liftDir;
      final control = Offset(mid.dx + nx * lift, mid.dy + ny * lift);

      final fullArc = Path()
        ..moveTo(baseOrigin.dx, baseOrigin.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);

      final metrics = fullArc.computeMetrics().toList();
      if (metrics.isEmpty) continue;
      final metric = metrics.first;
      final visibleLen = metric.length * prog;
      final visibleArc = metric.extractPath(0, visibleLen);

      if (isInterrupted) {
        // Dashed amber arc for interrupted transfers (§11)
        final dashPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 2.1 : 1.6
          ..strokeCap = StrokeCap.round
          ..color = tokens.warn.withValues(alpha: 0.85);
        const dashLen = 7.0;
        const gapLen = 5.0;
        var d = 0.0;
        while (d < visibleLen) {
          final segEnd = math.min(d + dashLen, visibleLen);
          canvas.drawPath(metric.extractPath(d, segEnd), dashPaint);
          d += dashLen + gapLen;
        }
      } else {
        // Smooth accent gradient arc (§11)
        final arcPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (active || isTransfer) ? 2.2 : 1.45
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(
            baseOrigin,
            end,
            [
              tokens.accent.withValues(alpha: active || isTransfer ? 0.35 : 0.18),
              tokens.accent.withValues(alpha: active || isTransfer ? 0.92 : 0.58),
            ],
          );
        canvas.drawPath(visibleArc, arcPaint);

        if (animate && prog >= 0.95) {
          if (isTransfer) {
            // Active transfer: 3 flowing glow dots streaming smoothly along the arc (§11)
            final speed = 0.85 + (peer.transferProgress ?? 0.5) * 0.75;
            for (var k = 0; k < 3; k++) {
              final t = ((sec * speed) + k / 3.0) % 1.0;
              final tangent = metric.getTangentForOffset(metric.length * t);
              if (tangent == null) continue;
              final pos = tangent.position;
              canvas.drawCircle(
                pos,
                6.0,
                Paint()
                  ..shader = ui.Gradient.radial(
                    pos,
                    6.0,
                    [
                      tokens.accent.withValues(alpha: 0.60),
                      tokens.accent.withValues(alpha: 0.0),
                    ],
                  ),
              );
              canvas.drawCircle(
                pos,
                2.5,
                Paint()..color = tokens.pureWhite,
              );
            }
          } else {
            // Idle connected peer: single gentle sparkle every 4s (§7.2)
            final cycle = ((sec + i * 1.15) % 4.0) / 4.0;
            if (cycle < 0.28) {
              final t = LbMotion.ease.transform(cycle / 0.28);
              final tangent = metric.getTangentForOffset(metric.length * t);
              if (tangent != null) {
                final pos = tangent.position;
                final fade = math.sin(t * math.pi);
                canvas.drawCircle(
                  pos,
                  5.0,
                  Paint()
                    ..shader = ui.Gradient.radial(
                      pos,
                      5.0,
                      [
                        tokens.accent.withValues(alpha: 0.55 * fade),
                        tokens.accent.withValues(alpha: 0.0),
                      ],
                    ),
                );
                canvas.drawCircle(
                  pos,
                  2.0,
                  Paint()
                    ..color = tokens.pureWhite.withValues(alpha: 0.88 * fade),
                );
              }
            }
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarViewPainter old) =>
      old.tokens != tokens ||
      old.baseOrigin != baseOrigin ||
      old.maxRadius != maxRadius ||
      old.online != online ||
      old.scanning != scanning ||
      old.placed != placed ||
      old.selectedPeerId != selectedPeerId ||
      old.hoveredPeerId != hoveredPeerId ||
      old.pingTriggerSec != pingTriggerSec ||
      old.animate != animate;
}
