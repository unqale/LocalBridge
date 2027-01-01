import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/local_device_monitor.dart';
import '../kit/lb_kit.dart';

/// Parses an address string like `192.168.11.9:53317` or `:53317` into separate
/// IP and Port components without fabricating values.
({String ip, String port}) parseLocalEndpoint(String ipPort) {
  final raw = ipPort.trim();
  if (raw.isEmpty) return (ip: '', port: '');
  final idx = raw.lastIndexOf(':');
  if (idx < 0) return (ip: raw, port: '');
  final host = raw.substring(0, idx).trim();
  final port = raw.substring(idx + 1).trim();
  return (ip: host, port: port);
}

/// Desktop Sidebar **Local Device Panel**.
///
/// Architectural replacement for the compact station box in the top-left of the
/// desktop sidebar:
/// - Original Desktop Workstation & Laptop vector illustrations harmonized with
///   [LbTokens] (Dark / Light / AMOLED + all 24 accents), zero gaming neon.
/// - Device alias + live online/offline power pill.
/// - Real-time thin CPU & RAM indicators backed by [LocalDeviceMonitor].
/// - Granular copy bar: click IP only, Port only, or Full Address (`IP:Port`).
/// - Automatically halts all telemetry polling whenever collapsed to rail,
///   unmounted, or when the window is minimized/hidden.
class LocalDevicePanel extends StatefulWidget {
  final String alias;
  final String ipPort;
  final bool online;
  final bool railMode;
  final VoidCallback onTogglePower;
  final String Function(String) tr;
  final LocalDeviceMonitor? monitor;

  const LocalDevicePanel({
    super.key,
    required this.alias,
    required this.ipPort,
    required this.online,
    required this.railMode,
    required this.onTogglePower,
    required this.tr,
    this.monitor,
  });

  @override
  State<LocalDevicePanel> createState() => _LocalDevicePanelState();
}

class _LocalDevicePanelState extends State<LocalDevicePanel> {
  late LocalDeviceMonitor _monitor;
  bool _attached = false;
  bool _stageHovered = false;
  String? _copiedKind; // 'ip' | 'port' | 'full'
  Timer? _copiedResetTimer;

  @override
  void initState() {
    super.initState();
    _monitor = widget.monitor ?? LocalDeviceMonitor.instance;
    _monitor.addListener(_onMonitorChanged);
    _syncAttachment();
  }

  @override
  void didUpdateWidget(covariant LocalDevicePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextMonitor = widget.monitor ?? LocalDeviceMonitor.instance;
    if (nextMonitor != _monitor) {
      _detachIfNeeded();
      _monitor.removeListener(_onMonitorChanged);
      _monitor = nextMonitor;
      _monitor.addListener(_onMonitorChanged);
    }
    _syncAttachment();
  }

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    _detachIfNeeded();
    _monitor.removeListener(_onMonitorChanged);
    super.dispose();
  }

  void _syncAttachment() {
    final wantAttached = !widget.railMode;
    if (wantAttached && !_attached) {
      _monitor.attach();
      _attached = true;
    } else if (!wantAttached && _attached) {
      _monitor.detach();
      _attached = false;
    }
  }

  void _detachIfNeeded() {
    if (_attached) {
      _monitor.detach();
      _attached = false;
    }
  }

  void _onMonitorChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _copyValue(String kind, String value) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    _copiedResetTimer?.cancel();
    setState(() => _copiedKind = kind);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _copiedKind = null);
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${widget.tr('copied')}: $value'),
            duration: const Duration(milliseconds: 1500),
          ),
        );
    }
  }


  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final ledColor = widget.online ? t.success : t.inkFaint;
    final specs = _monitor.specs;
    final telemetry = _monitor.telemetry;
    final isLaptop = specs.formFactor == LocalDeviceFormFactor.laptop;

    if (widget.railMode) {
      final cpuStr = telemetry.cpuPercent != null
          ? ' · CPU ${telemetry.cpuPercent!.round()}%'
          : '';
      final ramStr = telemetry.ramPercent != null
          ? ' · RAM ${telemetry.ramPercent!.round()}%'
          : '';
      return Tooltip(
        message:
            '${widget.alias} · ${widget.online ? widget.tr('statusOnline') : widget.tr('statusOffline')}$cpuStr$ramStr',
        child: InkWell(
          onTap: widget.onTogglePower,
          child: SizedBox(
            height: 58,
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: ShapeDecoration(
                      color: t.raised,
                      shape: lbSquircleShape(
                        LbRadius.sm,
                        side: BorderSide(
                          color: widget.online
                              ? t.accent.withValues(alpha: 0.34)
                              : t.hairline,
                          width: lbHairlineWidth(context),
                        ),
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        isLaptop
                            ? PhosphorIconsRegular.laptop
                            : PhosphorIconsRegular.desktop,
                        size: 17,
                        color: widget.online ? t.ink : t.inkFaint,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: ShapeDecoration(
                        color: ledColor,
                        shape: lbSquircleShape(
                          3,
                          side: BorderSide(color: t.sidebar, width: 1.5),
                        ),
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

    final windowH = MediaQuery.sizeOf(context).height;
    final compactHeight = windowH < 840;
    final endpoint = parseLocalEndpoint(widget.ipPort);
    final hasIp = endpoint.ip.isNotEmpty;
    final hasPort = endpoint.port.isNotEmpty;
    final fullAddress = hasIp && hasPort
        ? '${endpoint.ip}:${endpoint.port}'
        : widget.ipPort.trim();
    final formLabel = isLaptop
        ? widget.tr('deviceFormLaptop')
        : widget.tr('deviceFormDesktop');
    final statusText = widget.online
        ? widget.tr('chatOnline')
        : widget.tr('statusOffline');

    return Padding(
      key: const ValueKey('local-device-panel'),
      padding: EdgeInsets.fromLTRB(
        10,
        compactHeight ? 7 : 10,
        10,
        compactHeight ? 7 : 10,
      ),
      child: Container(
        decoration: ShapeDecoration(
          color: t.raised.withValues(alpha: t.isLight ? 0.82 : 0.56),
          shape: lbSquircleShape(
            LbRadius.sm + 2,
            side: BorderSide(
              color: widget.online
                  ? t.hairlineStrong
                  : t.hairline,
              width: lbHairlineWidth(context),
            ),
          ),
        ),
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: lbSquircleShape(LbRadius.sm + 2)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Visual Character Stage: Desktop Workstation or Laptop Illustration + Power Pill
              MouseRegion(
                cursor: MouseCursor.defer,
                onEnter: (_) => setState(() => _stageHovered = true),
                onExit: (_) => setState(() => _stageHovered = false),
                    child: Container(
                      height: compactHeight ? 68 : 84,
                      color: t.canvas.withValues(
                        alpha: t.isLight
                            ? (_stageHovered ? 0.72 : 0.58)
                            : (_stageHovered ? 0.54 : 0.42),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: EdgeInsets.only(
                                top: compactHeight ? 18 : 24,
                                bottom: compactHeight ? 4 : 6,
                                left: 8,
                                right: 8,
                              ),
                              child: CustomPaint(
                                key: ValueKey(
                                  isLaptop
                                      ? 'local-device-art-laptop'
                                      : 'local-device-art-desktop',
                                ),
                                painter: LocalComputerIllustrationPainter(
                                  tokens: t,
                                  formFactor: specs.formFactor,
                                  online: widget.online,
                                  hovered: _stageHovered,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: _PanelPowerPill(
                              key: const ValueKey('local-device-power-pill'),
                              online: widget.online,
                              ledColor: ledColor,
                              labelOn: widget.tr('powerOn'),
                              labelOff: widget.tr('powerOff'),
                              tooltip: widget.online
                                  ? widget.tr('turnOff')
                                  : widget.tr('turnOn'),
                              onTap: widget.onTogglePower,
                            ),
                          ),
                        ],
                      ),
                    ),
              ),
              Divider(height: 1, color: t.hairline),

              // 2. Identity Row (Alias + Form/Online Status)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  compactHeight ? 6 : 9,
                  8,
                  compactHeight ? 5 : 7,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.section.copyWith(
                              fontSize: 13.4,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$formLabel · $statusText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(
                              fontSize: 10.2,
                              color: widget.online ? t.inkMuted : t.inkFaint,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Real-Time Thin CPU & RAM Indicators
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  0,
                  10,
                  compactHeight ? 6 : 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ThinMetricBar(
                        key: const ValueKey('local-device-cpu-bar'),
                        label: 'CPU',
                        percent: telemetry.cpuPercent,
                        tooltip: specs.cpuName != null
                            ? '${specs.cpuName}${telemetry.cpuPercent != null ? ' · ${telemetry.cpuPercent!.round()}%' : ''}'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ThinMetricBar(
                        key: const ValueKey('local-device-ram-bar'),
                        label: 'RAM',
                        percent: telemetry.ramPercent,
                        tooltip: telemetry.ramUsageText ?? specs.formattedRam,
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Granular Copy Endpoint Strip (IP | Port | Full Copy)
              if (fullAddress.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    9,
                    0,
                    9,
                    compactHeight ? 7 : 9,
                  ),
                  child: Container(
                    height: compactHeight ? 24 : 26,
                    decoration: ShapeDecoration(
                      color: t.canvas.withValues(alpha: t.isLight ? 0.56 : 0.42),
                      shape: lbSquircleShape(
                        LbRadius.chip,
                        side: BorderSide(
                          color: _copiedKind != null
                              ? t.success.withValues(alpha: 0.45)
                              : t.hairline,
                          width: lbHairlineWidth(context),
                        ),
                      ),
                    ),
                    child: ClipPath(
                      clipper: ShapeBorderClipper(
                        shape: lbSquircleShape(LbRadius.chip),
                      ),
                      child: Row(
                        children: [
                          if (hasIp)
                            Expanded(
                              child: _EndpointSegment(
                                key: const ValueKey('local-device-copy-ip'),
                                text: endpoint.ip,
                                copied: _copiedKind == 'ip',
                                tooltip: widget.tr('copyIpOnly'),
                                onTap: () => _copyValue('ip', endpoint.ip),
                              ),
                            ),
                          if (hasIp && hasPort)
                            Container(
                              width: lbHairlineWidth(context),
                              height: 14,
                              color: t.hairline,
                            ),
                          if (hasPort)
                            _EndpointSegment(
                              key: const ValueKey('local-device-copy-port'),
                              text: ':${endpoint.port}',
                              copied: _copiedKind == 'port',
                              tooltip: widget.tr('copyPortOnly'),
                              expand: !hasIp,
                              onTap: () => _copyValue('port', endpoint.port),
                            ),
                          Container(
                            width: lbHairlineWidth(context),
                            height: 14,
                            color: t.hairline,
                          ),
                          Tooltip(
                            message: widget.tr('copyFullAddress'),
                            waitDuration: const Duration(milliseconds: 260),
                            child: InkWell(
                              key: const ValueKey('local-device-copy-full'),
                              onTap: () => _copyValue('full', fullAddress),
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: Center(
                                  child: Icon(
                                    _copiedKind == 'full'
                                        ? PhosphorIconsRegular.check
                                        : PhosphorIconsRegular.copy,
                                    size: 12.5,
                                    color: _copiedKind == 'full'
                                        ? t.success
                                        : t.inkMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Calm, thin 3px hardware telemetry indicator (no gaming styling, zero fake values).
class _ThinMetricBar extends StatelessWidget {
  final String label;
  final double? percent;
  final String? tooltip;

  const _ThinMetricBar({
    super.key,
    required this.label,
    required this.percent,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final hasVal = percent != null;
    final clamped = hasVal ? (percent!.clamp(0.0, 100.0) / 100.0) : 0.0;
    final barColor = !hasVal
        ? t.hairlineStrong
        : (percent! >= 92.0
            ? t.danger
            : (percent! >= 78.0 ? t.warn : t.accent));

    Widget bar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              label,
              style: t.labelCaps.copyWith(fontSize: 9.0, letterSpacing: 0.7),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                (hasVal ? '${percent!.round()}%' : '—'),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.monoS.copyWith(
                  fontSize: 9.8,
                  color: hasVal ? t.inkMuted : t.inkFaint,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(1.5),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: t.hairline),
                if (hasVal)
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: clamped.clamp(0.03, 1.0),
                    child: ColoredBox(color: barColor),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      bar = Tooltip(
        message: tooltip!,
        waitDuration: const Duration(milliseconds: 350),
        child: bar,
      );
    }
    return bar;
  }
}

class _EndpointSegment extends StatefulWidget {
  final String text;
  final bool copied;
  final String tooltip;
  final bool expand;
  final VoidCallback onTap;

  const _EndpointSegment({
    super.key,
    required this.text,
    required this.copied,
    required this.tooltip,
    this.expand = false,
    required this.onTap,
  });

  @override
  State<_EndpointSegment> createState() => _EndpointSegmentState();
}

class _EndpointSegmentState extends State<_EndpointSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final child = Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 260),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ColoredBox(
            color: _hovered
                ? t.accent.withValues(alpha: t.isLight ? 0.08 : 0.12)
                : t.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                widthFactor: widget.expand ? null : 1.0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.copied) ...[
                        Icon(
                          PhosphorIconsRegular.check,
                          size: 10.5,
                          color: t.success,
                        ),
                        const SizedBox(width: 3),
                      ],
                      Text(
                        widget.text,
                        maxLines: 1,
                        textScaler: TextScaler.linear(
                          MediaQuery.textScalerOf(context).scale(1.0).clamp(0.9, 1.12),
                        ),
                        style: t.monoS.copyWith(
                          fontSize: 10.1,
                          color: widget.copied
                              ? t.success
                              : (_hovered ? t.ink : t.inkMuted),
                          letterSpacing: 0.05,
                        ),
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
    return widget.expand ? Expanded(child: child) : child;
  }
}

class _PanelPowerPill extends StatefulWidget {
  final bool online;
  final Color ledColor;
  final String labelOn;
  final String labelOff;
  final String tooltip;
  final VoidCallback onTap;

  const _PanelPowerPill({
    super.key,
    required this.online,
    required this.ledColor,
    this.labelOn = 'ON',
    this.labelOff = 'OFF',
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_PanelPowerPill> createState() => _PanelPowerPillState();
}

class _PanelPowerPillState extends State<_PanelPowerPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final bg = widget.online
        ? widget.ledColor.withValues(
            alpha: _hovered
                ? (t.isLight ? 0.18 : 0.22)
                : (t.isLight ? 0.11 : 0.14),
          )
        : t.raised;
    final border = widget.online
        ? widget.ledColor.withValues(alpha: _hovered ? 0.60 : 0.36)
        : (_hovered ? t.hairlineStrong : t.hairline);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 260),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: const ValueKey('sidebar-power-btn'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 3),
            decoration: ShapeDecoration(
              color: bg,
              shape: lbSquircleShape(
                LbRadius.chip,
                side: BorderSide(
                  color: border,
                  width: lbHairlineWidth(context),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5.5,
                  height: 5.5,
                  decoration: BoxDecoration(
                    color: widget.ledColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4.5),
                Text(
                  widget.online ? widget.labelOn : widget.labelOff,
                  textScaler: TextScaler.linear(
                    MediaQuery.textScalerOf(context).scale(1.0).clamp(0.9, 1.12),
                  ),
                  style: t.monoS.copyWith(
                    fontSize: 8.8,
                    fontWeight: FontWeight.w600,
                    color: widget.online ? widget.ledColor : t.inkFaint,
                    letterSpacing: 0.4,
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

/// Original architectural vector computer illustrations (Desktop Workstation & Laptop).
///
/// Harmonized strictly with [LbTokens] — clean machined lines, recessed screen
/// bearing the subtle LocalBridge bridge mark, zero neon glare or gaming fluff.
class LocalComputerIllustrationPainter extends CustomPainter {
  final LbTokens tokens;
  final LocalDeviceFormFactor formFactor;
  final bool online;
  final bool hovered;

  const LocalComputerIllustrationPainter({
    required this.tokens,
    required this.formFactor,
    required this.online,
    required this.hovered,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final chassisFill = tokens.isLight
        ? Color.lerp(tokens.plate, tokens.ink, 0.05)!
        : Color.lerp(tokens.plate, tokens.ink, 0.04)!;
    final chassisStroke = hovered
        ? Color.lerp(tokens.rim, tokens.accent, 0.35)!
        : tokens.hairlineStrong;
    final screenFill = online
        ? Color.lerp(
            tokens.isLight ? const Color(0xFF1A2333) : tokens.canvas,
            tokens.accent,
            tokens.isLight ? 0.14 : 0.11,
          )!
        : (tokens.isLight
            ? const Color(0xFFD5DCE8)
            : tokens.canvas.withValues(alpha: 0.85));
    final standFill = tokens.isLight
        ? Color.lerp(tokens.plate, tokens.ink, 0.14)!
        : Color.lerp(tokens.raised, tokens.ink, 0.12)!;
    final ledColor = online ? tokens.success : tokens.inkFaint;

    final cx = size.width * 0.5;
    final groundY = size.height - 2.0;

    // Grounding studio desk hairline
    final groundHalf = (size.width * 0.40).clamp(52.0, 74.0);
    canvas.drawLine(
      Offset(cx - groundHalf, groundY),
      Offset(cx + groundHalf, groundY),
      Paint()
        ..color = tokens.hairline
        ..strokeWidth = 1.0,
    );

    if (formFactor == LocalDeviceFormFactor.laptop) {
      _paintLaptop(
        canvas: canvas,
        cx: cx,
        groundY: groundY,
        availW: size.width - 10.0,
        availH: size.height - 4.0,
        chassisFill: chassisFill,
        chassisStroke: chassisStroke,
        screenFill: screenFill,
        standFill: standFill,
        ledColor: ledColor,
      );
    } else {
      _paintDesktopWorkstation(
        canvas: canvas,
        cx: cx,
        groundY: groundY,
        availW: size.width - 10.0,
        availH: size.height - 4.0,
        chassisFill: chassisFill,
        chassisStroke: chassisStroke,
        screenFill: screenFill,
        standFill: standFill,
        ledColor: ledColor,
      );
    }
  }

  void _paintDesktopWorkstation({
    required Canvas canvas,
    required double cx,
    required double groundY,
    required double availW,
    required double availH,
    required Color chassisFill,
    required Color chassisStroke,
    required Color screenFill,
    required Color standFill,
    required Color ledColor,
  }) {
    final scaleH = availH / 52.0;
    final scaleW = availW / 116.0;
    final scale = (scaleH < scaleW ? scaleH : scaleW).clamp(0.76, 1.16);
    // Commanding studio workstation composition: Monitor (80w) + 8px gap + Tower (25w)
    final monW = 80.0 * scale;
    final monH = 44.0 * scale;
    final towerW = 25.0 * scale;
    final towerH = 47.0 * scale;
    final gap = 8.0 * scale;
    final totalW = monW + gap + towerW;
    final startX = cx - totalW * 0.5;

    // 1. Monitor stand base & neck
    final monCx = startX + monW * 0.5;
    final baseW = 32.0 * scale;
    final baseH = 2.6 * scale;
    final neckW = 7.0 * scale;
    final neckH = 5.4 * scale;
    final monBottom = groundY - baseH - neckH;
    final monTop = monBottom - monH;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(monCx - neckW * 0.5, monBottom - 1, neckW, neckH + 1),
        Radius.circular(1.2 * scale),
      ),
      Paint()..color = standFill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(monCx - baseW * 0.5, groundY - baseH, baseW, baseH),
        Radius.circular(1.3 * scale),
      ),
      Paint()..color = standFill,
    );

    // 2. Monitor chassis bezel
    final monRect = Rect.fromLTWH(startX, monTop, monW, monH);
    final monRRect = RRect.fromRectAndRadius(
      monRect,
      Radius.circular(5.2 * scale),
    );
    canvas.drawRRect(monRRect, Paint()..color = chassisFill);

    // Inner display glass
    final bezel = 3.0 * scale;
    final chinH = 5.0 * scale;
    final screenRect = Rect.fromLTRB(
      monRect.left + bezel,
      monRect.top + bezel,
      monRect.right - bezel,
      monRect.bottom - chinH,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(screenRect, Radius.circular(2.6 * scale)),
      Paint()..color = screenFill,
    );

    // Subtle top screen glass highlight hairline & LocalBridge mark
    _paintScreenBridgeMark(canvas, screenRect);

    // Monitor hairline outline & power LED on chin
    canvas.drawRRect(
      monRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = chassisStroke,
    );
    canvas.drawCircle(
      Offset(monRect.right - 6.0 * scale, monRect.bottom - chinH * 0.5),
      1.3 * scale,
      Paint()..color = ledColor,
    );

    // 3. Companion Architectural Desktop Tower (with subtle micro-feet)
    final footH = 1.6 * scale;
    final towerLeft = startX + monW + gap;
    final towerTop = groundY - footH - towerH;
    final towerRect = Rect.fromLTWH(towerLeft, towerTop, towerW, towerH);
    final towerRRect = RRect.fromRectAndRadius(
      towerRect,
      Radius.circular(3.6 * scale),
    );
    // Micro-feet resting on desk hairline
    canvas.drawRect(
      Rect.fromLTWH(towerLeft + 3.2 * scale, groundY - footH, 3.6 * scale, footH),
      Paint()..color = standFill,
    );
    canvas.drawRect(
      Rect.fromLTWH(towerRect.right - 6.8 * scale, groundY - footH, 3.6 * scale, footH),
      Paint()..color = standFill,
    );

    canvas.drawRRect(towerRRect, Paint()..color = chassisFill);
    canvas.drawRRect(
      towerRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = chassisStroke,
    );

    // Subtle studio chassis top intake vents
    final ventPaint = Paint()
      ..color = tokens.hairlineStrong.withValues(alpha: 0.48)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final vy = towerTop + (7.2 + i * 3.8) * scale;
      canvas.drawLine(
        Offset(towerLeft + 4.8 * scale, vy),
        Offset(towerRect.right - 4.8 * scale, vy),
        ventPaint,
      );
    }
    // Front I/O & panel seam hairline
    canvas.drawLine(
      Offset(towerLeft + 4.8 * scale, towerTop + 23.5 * scale),
      Offset(towerRect.right - 4.8 * scale, towerTop + 23.5 * scale),
      Paint()
        ..color = tokens.hairline
        ..strokeWidth = 1.0,
    );
    // Single quiet tower status LED near bottom front
    canvas.drawCircle(
      Offset(towerLeft + towerW * 0.5, towerRect.bottom - 6.8 * scale),
      1.6 * scale,
      Paint()..color = ledColor,
    );
  }

  void _paintLaptop({
    required Canvas canvas,
    required double cx,
    required double groundY,
    required double availW,
    required double availH,
    required Color chassisFill,
    required Color chassisStroke,
    required Color screenFill,
    required Color standFill,
    required Color ledColor,
  }) {
    final scaleH = availH / 52.0;
    final scaleW = availW / 116.0;
    final scale = (scaleH < scaleW ? scaleH : scaleW).clamp(0.76, 1.16);
    final lidW = 86.0 * scale;
    final lidH = 45.0 * scale;
    final baseW = 108.0 * scale;
    final baseH = 5.4 * scale;
    final footH = 1.3 * scale;
    final baseTop = groundY - footH - baseH;
    final lidTop = baseTop - lidH;

    // 1. Upper Lid Chassis
    final lidRect = Rect.fromLTWH(cx - lidW * 0.5, lidTop, lidW, lidH);
    final lidRRect = RRect.fromRectAndCorners(
      lidRect,
      topLeft: Radius.circular(5.5 * scale),
      topRight: Radius.circular(5.5 * scale),
      bottomLeft: Radius.circular(1.5 * scale),
      bottomRight: Radius.circular(1.5 * scale),
    );
    canvas.drawRRect(lidRRect, Paint()..color = chassisFill);

    // Inner display glass
    final bezel = 3.2 * scale;
    final screenRect = Rect.fromLTRB(
      lidRect.left + bezel,
      lidRect.top + bezel + 1.2 * scale,
      lidRect.right - bezel,
      lidRect.bottom - bezel,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(screenRect, Radius.circular(2.5 * scale)),
      Paint()..color = screenFill,
    );

    // Subtle webcam dot on top bezel
    canvas.drawCircle(
      Offset(cx, lidRect.top + 2.1 * scale),
      0.95 * scale,
      Paint()..color = tokens.inkFaint.withValues(alpha: 0.65),
    );

    // Authentic subtle LocalBridge bridge silhouette centered on laptop screen
    _paintScreenBridgeMark(canvas, screenRect);

    // Lid hairline stroke
    canvas.drawRRect(
      lidRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = chassisStroke,
    );

    // Subtle rubber feet under base deck
    canvas.drawRect(
      Rect.fromLTWH(cx - baseW * 0.5 + 7 * scale, groundY - footH, 6 * scale, footH),
      Paint()..color = chassisStroke.withValues(alpha: 0.55),
    );
    canvas.drawRect(
      Rect.fromLTWH(cx + baseW * 0.5 - 13 * scale, groundY - footH, 6 * scale, footH),
      Paint()..color = chassisStroke.withValues(alpha: 0.55),
    );

    // 2. Precision Unibody Base Deck
    final baseRect = Rect.fromLTWH(cx - baseW * 0.5, baseTop, baseW, baseH);
    final baseRRect = RRect.fromRectAndCorners(
      baseRect,
      topLeft: Radius.circular(1.4 * scale),
      topRight: Radius.circular(1.4 * scale),
      bottomLeft: Radius.circular(4.2 * scale),
      bottomRight: Radius.circular(4.2 * scale),
    );
    canvas.drawRRect(baseRRect, Paint()..color = standFill);
    canvas.drawRRect(
      baseRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05
        ..color = chassisStroke,
    );

    // Precision dark hinge line between lid and deck
    canvas.drawLine(
      Offset(lidRect.left + 8 * scale, baseTop),
      Offset(lidRect.right - 8 * scale, baseTop),
      Paint()
        ..color = tokens.canvas.withValues(alpha: 0.65)
        ..strokeWidth = 1.2,
    );

    // Center thumb-opening recess notch
    final notchW = 16.0 * scale;
    final notchH = 1.9 * scale;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - notchW * 0.5, baseTop, notchW, notchH),
        bottomLeft: Radius.circular(1.4 * scale),
        bottomRight: Radius.circular(1.4 * scale),
      ),
      Paint()..color = tokens.canvas.withValues(alpha: 0.55),
    );

    // Tiny status LED on right front deck edge
    canvas.drawCircle(
      Offset(baseRect.right - 7.5 * scale, baseTop + baseH * 0.5),
      1.25 * scale,
      Paint()..color = ledColor,
    );
  }

  void _paintScreenBridgeMark(Canvas canvas, Rect screenRect) {
    canvas.save();
    canvas.clipRect(screenRect);

    // Whisper-quiet top edge specular hairline (no glare/bloom)
    canvas.drawLine(
      Offset(screenRect.left + 3, screenRect.top + 0.8),
      Offset(screenRect.right - 3, screenRect.top + 0.8),
      Paint()
        ..color = tokens.pureWhite.withValues(alpha: online ? 0.08 : 0.04)
        ..strokeWidth = 1.0,
    );

    final bridgeW = screenRect.width * 0.50;
    final logoBox = bridgeW / 0.67;
    final dx = screenRect.center.dx - logoBox * 0.50;
    final dy = screenRect.center.dy - logoBox * 0.53;
    canvas.translate(dx, dy);

    final path = LbBridgePath.fullSilhouettePath(Size(logoBox, logoBox));
    final color = online
        ? Color.lerp(LbBridgePath.silverTop, tokens.accent, 0.38)!
            .withValues(alpha: 0.92)
        : tokens.inkFaint.withValues(alpha: 0.35);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();

    // Subtle recessed desktop dock hairline along bottom of display
    final dockW = screenRect.width * 0.30;
    canvas.drawLine(
      Offset(screenRect.center.dx - dockW * 0.5, screenRect.bottom - 2.6),
      Offset(screenRect.center.dx + dockW * 0.5, screenRect.bottom - 2.6),
      Paint()
        ..color = (online ? tokens.accent : tokens.inkFaint)
            .withValues(alpha: online ? 0.30 : 0.18)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant LocalComputerIllustrationPainter old) =>
      old.tokens != tokens ||
      old.formFactor != formFactor ||
      old.online != online ||
      old.hovered != hovered;
}
