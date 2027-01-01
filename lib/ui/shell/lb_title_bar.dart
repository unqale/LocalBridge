import 'dart:async';

import 'package:flutter/material.dart';

import '../kit/lb_kit.dart';
import 'lb_backdrop.dart';

/// Glass Shield 40px Windows Desktop Title Bar (§5.1, §7.2, §12, §16):
/// - Top 1px accent light-line (fills proportionally during active transfer).
/// - Left: 22px static [LbBridgeMark.app] with 6s breathing accent halo + wordmark.
/// - Center: Glass Deck Readout (LED, status, peers, live sparkline with idle
///   pulse dot, or compact [LbProgress] + middle-ellipsis preserving ext & last 6 chars).
/// - Right: mono clock, theme toggle (emits global anchor for §16 theme wave),
///   Global Connect, Pin & Mini, flat 46x40 Windows controls (Close hover red).
class LbTitleBar extends StatefulWidget {
  final bool online;
  final bool serverUp;
  final int peerCount;
  final String localIp;
  final int port;
  final int activeSessions;
  final double bytesPerSecDown;
  final double bytesPerSecUp;
  final double? activeTransferProgress;
  final String? activeTransferLabel;
  final bool use24h;
  final bool isDark;
  final bool pinned;
  final bool miniMode;
  final bool maximized;
  final bool sidebarCollapsed;
  final String Function(String) tr;
  final VoidCallback onStartDrag;
  final VoidCallback onToggleMaximize;
  final VoidCallback onMinimize;
  final VoidCallback onClose;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleMini;
  final VoidCallback onToggleTheme;
  final ValueChanged<Offset>? onToggleThemeWithOrigin;
  final VoidCallback onTogglePower;
  final VoidCallback onRescan;
  final VoidCallback onOpenGlobalConnect;
  final VoidCallback? onOpenTransfers;
  final VoidCallback? onToggleSidebar;

  const LbTitleBar({
    super.key,
    required this.online,
    required this.serverUp,
    required this.peerCount,
    required this.localIp,
    required this.port,
    required this.activeSessions,
    required this.bytesPerSecDown,
    required this.bytesPerSecUp,
    this.activeTransferProgress,
    this.activeTransferLabel,
    required this.use24h,
    required this.isDark,
    required this.pinned,
    required this.miniMode,
    required this.maximized,
    required this.sidebarCollapsed,
    required this.tr,
    required this.onStartDrag,
    required this.onToggleMaximize,
    required this.onMinimize,
    required this.onClose,
    required this.onTogglePin,
    required this.onToggleMini,
    required this.onToggleTheme,
    this.onToggleThemeWithOrigin,
    required this.onTogglePower,
    required this.onRescan,
    required this.onOpenGlobalConnect,
    this.onOpenTransfers,
    this.onToggleSidebar,
  });

  @override
  State<LbTitleBar> createState() => _LbTitleBarState();
}

class _LbTitleBarState extends State<LbTitleBar> {
  final GlobalKey _themeBtnKey = GlobalKey();
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _handleThemeTap() {
    if (widget.onToggleThemeWithOrigin != null) {
      final box = _themeBtnKey.currentContext?.findRenderObject() as RenderBox?;
      final origin = box != null
          ? box.localToGlobal(box.size.center(Offset.zero))
          : Offset.zero;
      widget.onToggleThemeWithOrigin!(origin);
    } else {
      widget.onToggleTheme();
    }
  }

  String _formatClock() {
    final h = _now.hour;
    final m = _now.minute.toString().padLeft(2, '0');
    if (widget.use24h) return '${h.toString().padLeft(2, '0')}:$m';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:$m ${h >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final progressFill = widget.activeTransferProgress?.clamp(0.0, 1.0);

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: hasWindowWash(context) ? t.transparent : t.sidebar,
        border: Border(
          bottom: BorderSide(color: t.hairline, width: lbHairlineWidth(context)),
        ),
      ),
      child: Stack(
        children: [
          // Top 1.5px transfer progress hairline (appears cleanly only during active transfer)
          if (progressFill != null)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1.5,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: progressFill,
                    heightFactor: 1.0,
                    child: ColoredBox(
                      color: t.accent,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),

          Row(
            children: [
              // Left: 22px static logo + 6s breathing accent halo + Unbounded wordmark (§2, §7.2)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => widget.onStartDrag(),
                onDoubleTap: widget.onToggleMaximize,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LbBridgeMark.app(
                        size: 22,
                        offline: !widget.online,
                        breathingHalo: false,
                      ),
                      if (w >= 360) ...[
                        const SizedBox(width: 9),
                        Text('LocalBridge', style: t.wordmark),
                      ],
                    ],
                  ),
                ),
              ),
              if (widget.onToggleSidebar != null)
                LbIconButton(
                  key: const ValueKey('title-sidebar-toggle'),
                  icon: PhosphorIconsRegular.sidebarSimple,
                  tooltip: widget.tr('toggleSidebar'),
                  size: 30,
                  iconSize: 16,
                  active: widget.sidebarCollapsed,
                  onTap: widget.onToggleSidebar,
                ),

              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanStart: (_) => widget.onStartDrag(),
                  onDoubleTap: widget.onToggleMaximize,
                  child: const SizedBox.expand(),
                ),
              ),

              if (w >= 960)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    _formatClock(),
                    key: const ValueKey('title-live-clock'),
                    style: t.monoS.copyWith(color: t.inkFaint),
                  ),
                ),
              if (w >= 480)
                KeyedSubtree(
                  key: _themeBtnKey,
                  child: LbIconButton(
                    key: const ValueKey('title-theme-btn'),
                    icon: widget.isDark
                        ? PhosphorIconsRegular.sun
                        : PhosphorIconsRegular.moon,
                    tooltip: widget.tr('theme'),
                    size: 30,
                    iconSize: 15.5,
                    onTap: _handleThemeTap,
                  ),
                ),
              if (w >= 540)
                LbIconButton(
                  icon: PhosphorIconsRegular.globeHemisphereWest,
                  tooltip: widget.tr('navGlobalConnect'),
                  size: 30,
                  iconSize: 15.5,
                  onTap: widget.onOpenGlobalConnect,
                ),
              if (w >= 600) ...[
                Container(
                  width: 1,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  color: t.rim,
                ),
                LbIconButton(
                  key: const ValueKey('win-pin-btn'),
                  icon: PhosphorIconsRegular.pushPin,
                  tooltip: widget.tr('winPinTooltip'),
                  size: 30,
                  iconSize: 15.5,
                  active: widget.pinned,
                  onTap: widget.onTogglePin,
                ),
                LbIconButton(
                  key: const ValueKey('win-mini-btn'),
                  icon: PhosphorIconsRegular.squaresFour,
                  tooltip: widget.tr('winMiniTooltip'),
                  size: 30,
                  iconSize: 15.5,
                  active: widget.miniMode,
                  onTap: widget.onToggleMini,
                ),
                const SizedBox(width: 4),
              ],

              _WinCaptionButton(
                key: const ValueKey('win-minimize-btn'),
                tooltip: widget.tr('winMinimize'),
                onTap: widget.onMinimize,
                painter: (c, s, col) {
                  c.drawLine(
                    Offset(s.width * 0.39, s.height * 0.5),
                    Offset(s.width * 0.61, s.height * 0.5),
                    Paint()
                      ..color = col
                      ..strokeWidth = 1.15,
                  );
                },
              ),
              _WinCaptionButton(
                key: const ValueKey('win-maximize-btn'),
                tooltip: widget.maximized
                    ? widget.tr('winRestore')
                    : widget.tr('winMaximize'),
                onTap: widget.onToggleMaximize,
                painter: (c, s, col) {
                  final p = Paint()
                    ..color = col
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.15;
                  final r = Rect.fromCenter(
                    center: Offset(s.width * 0.5, s.height * 0.5),
                    width: 9.5,
                    height: 9.5,
                  );
                  c.drawRect(r, p);
                },
              ),
              _WinCaptionButton(
                key: const ValueKey('win-close-btn'),
                tooltip: widget.tr('winClose'),
                isClose: true,
                onTap: widget.onClose,
                painter: (c, s, col) {
                  final p = Paint()
                    ..color = col
                    ..strokeWidth = 1.2
                    ..strokeCap = StrokeCap.square;
                  final cx = s.width * 0.5;
                  final cy = s.height * 0.5;
                  c.drawLine(
                    Offset(cx - 4.8, cy - 4.8),
                    Offset(cx + 4.8, cy + 4.8),
                    p,
                  );
                  c.drawLine(
                    Offset(cx + 4.8, cy - 4.8),
                    Offset(cx - 4.8, cy + 4.8),
                    p,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WinCaptionButton extends StatefulWidget {
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;
  final void Function(Canvas canvas, Size size, Color color) painter;

  const _WinCaptionButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.painter,
    this.isClose = false,
  });

  @override
  State<_WinCaptionButton> createState() => _WinCaptionButtonState();
}

class _WinCaptionButtonState extends State<_WinCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final bg = _hovered
        ? (widget.isClose ? t.windowCloseRed : t.ink.withValues(alpha: 0.08))
        : t.transparent;
    final fg = _hovered && widget.isClose
        ? t.pureWhite
        : (_hovered ? t.ink : t.inkMuted);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ColoredBox(
            color: bg,
            child: SizedBox(
              width: 46,
              height: 40,
              child: CustomPaint(
                painter: _DelegateCaptionPainter(widget.painter, fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DelegateCaptionPainter extends CustomPainter {
  final void Function(Canvas, Size, Color) fn;
  final Color color;
  const _DelegateCaptionPainter(this.fn, this.color);

  @override
  void paint(Canvas canvas, Size size) => fn(canvas, size, color);

  @override
  bool shouldRepaint(_DelegateCaptionPainter old) => old.color != color;
}
