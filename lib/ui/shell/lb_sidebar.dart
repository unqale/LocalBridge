import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../services/local_device_monitor.dart';
import '../kit/lb_kit.dart';
import 'lb_backdrop.dart';
import 'wheel.dart';


class LbNavEntry {
  final int tabIndex;
  final String group; // BRIDGE, SHARE, REACH, RECORD, '' (pinned)
  final IconData regularIcon;
  final IconData activeIcon;
  final String label;
  final String? monoBadge;
  final int unreadCount;

  const LbNavEntry({
    required this.tabIndex,
    required this.group,
    required this.regularIcon,
    required this.activeIcon,
    required this.label,
    this.monoBadge,
    this.unreadCount = 0,
  });
}

/// Glass Shield Desktop Sidebar (220px full / 64px rail, §3, §5.1, §10, §12):
/// - Top 1px accent light-line.
/// - Station header with static authentic [LbBridgeMark.app] + alias + mono IP:port + power.
/// - Grouped nav with 260ms elastic active bar, +3px hover slide, duotone icon on hover/active.
/// - Bottom rolling NEAR · OUT · IN counter strip with brief accent flash on change (§12, §16).
/// - Equal attribution `LocalBridge · 5ratis & unqale` (opens About).
class LbSidebar extends StatelessWidget {
  final int activeTab;
  final ValueChanged<int> onSelectTab;
  final String deviceAlias;
  final String localIpPort;
  final bool online;
  final VoidCallback onTogglePower;
  final bool railMode;
  final bool showStats;
  final int nearbyCount;
  final int sentCount;
  final int receivedCount;
  final int unreadChats;
  final int pendingQrApprovals;
  final String Function(String) tr;
  final VoidCallback onOpenAbout;
  final double throughputNormalized;
  final LocalDeviceMonitor? deviceMonitor;

  const LbSidebar({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    required this.deviceAlias,
    required this.localIpPort,
    required this.online,
    required this.onTogglePower,
    required this.railMode,
    required this.showStats,
    required this.nearbyCount,
    required this.sentCount,
    required this.receivedCount,
    required this.unreadChats,
    required this.pendingQrApprovals,
    required this.tr,
    required this.onOpenAbout,
    this.throughputNormalized = 0.0,
    this.deviceMonitor,
  });

  List<LbNavEntry> _entries() => [
        LbNavEntry(
          tabIndex: 0,
          group: tr('navGroupBridge'),
          regularIcon: PhosphorIconsRegular.house,
          activeIcon: PhosphorIconsDuotone.house,
          label: tr('navHome'),
        ),
        LbNavEntry(
          tabIndex: 2,
          group: tr('navGroupShare'),
          regularIcon: PhosphorIconsRegular.shareNetwork,
          activeIcon: PhosphorIconsDuotone.shareNetwork,
          label: tr('navSharing'),
        ),
        LbNavEntry(
          tabIndex: 3,
          group: tr('navGroupShare'),
          regularIcon: PhosphorIconsRegular.qrCode,
          activeIcon: PhosphorIconsDuotone.qrCode,
          label: tr('navQrShare'),
          unreadCount: pendingQrApprovals,
        ),
        LbNavEntry(
          tabIndex: 5,
          group: tr('navGroupShare'),
          regularIcon: PhosphorIconsRegular.arrowsLeftRight,
          activeIcon: PhosphorIconsDuotone.arrowsLeftRight,
          label: tr('navTransferCenter'),
        ),
        LbNavEntry(
          tabIndex: 4,
          group: tr('navGroupReach'),
          regularIcon: PhosphorIconsRegular.globeHemisphereWest,
          activeIcon: PhosphorIconsDuotone.globeHemisphereWest,
          label: tr('navGlobalConnect'),
          monoBadge: tr('expShort'),
        ),
        LbNavEntry(
          tabIndex: 6,
          group: tr('navGroupReach'),
          regularIcon: PhosphorIconsRegular.chatCircle,
          activeIcon: PhosphorIconsDuotone.chatCircle,
          label: tr('navMessages'),
          unreadCount: unreadChats,
        ),
        LbNavEntry(
          tabIndex: 7,
          group: tr('navGroupRecord'),
          regularIcon: PhosphorIconsRegular.clockCounterClockwise,
          activeIcon: PhosphorIconsDuotone.clockCounterClockwise,
          label: tr('navHistory'),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final h = MediaQuery.sizeOf(context).height;
    final compactH = h < 840;
    final entries = _entries();
    final width = railMode ? 64.0 : 220.0;

    return SidebarWheel(
      tabs: [for(final e in entries)e.tabIndex,8],
      current: activeTab, select: onSelectTab,
      child: AnimatedContainer(
      key: const ValueKey('desktop-sidebar'),
      duration: t.dur(LbMotion.base),
      curve: LbMotion.ease,
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: hasWindowWash(context) ? t.transparent : t.sidebar,
          border: Border(
            right: BorderSide(color: t.hairline, width: lbHairlineWidth(context)),
          ),
        ),
        child: LayoutBuilder(
            builder: (context, box) {
              final compact = railMode || box.maxWidth < 156;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      primary: false,
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 10,
                        vertical: compactH ? 6 : 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < entries.length; i++) ...[
                            if (i == 0 ||
                                entries[i].group != entries[i - 1].group) ...[
                              if (i > 0)
                                SizedBox(
                                  height: compact
                                      ? 8
                                      : (compactH ? 7 : 12),
                                ),
                              if (!compact)
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    10,
                                    compactH ? 2 : 4,
                                    10,
                                    compactH ? 3 : 5,
                                  ),
                                  child: Text(
                                    entries[i].group,
                                    style: t.caption.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: t.inkFaint,
                                    ),
                                  ),
                                )
                              else if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Divider(height: 1, color: t.hairline),
                                ),
                            ],
                            _SidebarNavItem(
                              key: ValueKey('sidebar-nav-${entries[i].tabIndex}'),
                              entry: entries[i],
                              active: activeTab == entries[i].tabIndex,
                              railMode: compact,
                              compactHeight: compactH,
                              onTap: () => onSelectTab(entries[i].tabIndex),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 8 : 10,
                      vertical: compactH ? 4 : 6,
                    ),
                    child: _SidebarNavItem(
                      key: const ValueKey('sidebar-nav-8'),
                      entry: LbNavEntry(
                        tabIndex: 8,
                        group: '',
                        regularIcon: PhosphorIconsRegular.gearSix,
                        activeIcon: PhosphorIconsDuotone.gearSix,
                        label: tr('navSettings'),
                      ),
                      active: activeTab == 8,
                      railMode: compact,
                      compactHeight: compactH,
                      onTap: () => onSelectTab(8),
                    ),
                  ),

                  if (showStats && !compact)
                    Padding(
                      key: const ValueKey('sidebar-statistics'),
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        decoration: ShapeDecoration(
                          color: t.raised.withValues(alpha: t.isLight ? 0.72 : 0.56),
                          shape: lbSquircleShape(
                            LbRadius.sm,
                            side: BorderSide(
                              color: t.hairline,
                              width: lbHairlineWidth(context),
                            ),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _MiniStat(label: tr('statNear'), value: nearbyCount),
                              const SizedBox(width: 12),
                              _MiniStat(label: tr('statOut'), value: sentCount),
                              const SizedBox(width: 12),
                              _MiniStat(label: tr('statIn'), value: receivedCount),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Equal attribution (§3): LocalBridge · 5ratis & unqale
                  if (!compact && h >= 760)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(LbRadius.chip),
                        onTap: onOpenAbout,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 5,
                          ),
                          child: Text(
                            'LocalBridge · 5ratis & unqale',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.monoS.copyWith(
                              fontSize: 10.0,
                              color: t.inkFaint,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ),
    ));
  }
}

class _OnlinePulseDot extends StatelessWidget {
  final bool online;
  final Color color;
  const _OnlinePulseDot({required this.online, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _SidebarStatusPill extends StatefulWidget {
  final bool online;
  final Color ledColor;
  final String labelOn;
  final String labelOff;
  final String tooltip;
  final VoidCallback onTap;
  const _SidebarStatusPill({
    required this.online,
    required this.ledColor,
    this.labelOn = 'ON',
    this.labelOff = 'OFF',
    required this.tooltip,
    required this.onTap,
  });

  @override
  State<_SidebarStatusPill> createState() => _SidebarStatusPillState();
}

class _SidebarStatusPillState extends State<_SidebarStatusPill>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.93,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final tone = widget.online ? widget.ledColor : t.inkFaint;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: const ValueKey('sidebar-power-btn'),
          onTapDown: (_) => _pressDown(t),
          onTapUp: (_) => _pressUp(t),
          onTapCancel: () => _pressUp(t),
          onTap: widget.onTap,
          child: AnimatedBuilder(
            animation: _scaleCtrl,
            builder: (_, child) => Transform.scale(
              scale: _scaleCtrl.value.clamp(0.88, 1.06),
              child: child,
            ),
            child: AnimatedContainer(
              duration: t.dur(const Duration(milliseconds: 180)),
              curve: LbMotion.ease,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: ShapeDecoration(
                color: widget.online
                    ? tone.withValues(alpha: _hovered ? 0.18 : 0.11)
                    : (_hovered
                        ? t.accent.withValues(alpha: 0.10)
                        : t.canvas.withValues(alpha: 0.35)),
                shape: lbSquircleShape(
                  LbRadius.chip,
                  side: BorderSide(
                    color: widget.online
                        ? tone.withValues(alpha: _hovered ? 0.56 : 0.32)
                        : (_hovered ? t.rim : t.hairline),
                    width: lbHairlineWidth(context),
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _OnlinePulseDot(online: widget.online, color: tone),
                  const SizedBox(width: 4),
                  Text(
                    widget.online ? widget.labelOn : widget.labelOff,
                    style: t.labelCaps.copyWith(
                      fontSize: 9.0,
                      letterSpacing: 0.7,
                      color: widget.online ? tone : t.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  final LbNavEntry entry;
  final bool active;
  final bool railMode;
  final bool compactHeight;
  final VoidCallback onTap;

  const _SidebarNavItem({
    super.key,
    required this.entry,
    required this.active,
    required this.railMode,
    this.compactHeight = false,
    required this.onTap,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  final ValueNotifier<Offset?> _pointer = ValueNotifier<Offset?>(null);
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void didUpdateWidget(_SidebarNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active || oldWidget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active) return;
      final position = Scrollable.maybeOf(context)?.position;
      if (position == null || !position.hasContentDimensions ||
          position.maxScrollExtent <= 0) {
        return;
      }
      final item = context.findRenderObject();
      if (item == null || !item.attached) return;
      position.ensureVisible(item, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      position.ensureVisible(item, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    });
  }

  @override
  void dispose() {
    _pointer.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _pressDown(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.975,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _pressUp(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = widget.active;
    final shape = lbSquircleShape(
      LbRadius.sm,
      side: BorderSide(
        color: active ? t.hairlineStrong : t.transparent,
        width: lbHairlineWidth(context),
      ),
    );

    Widget row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        _pointer.value = null;
        setState(() => _hovered = false);
      },
      child: GestureDetector(
        key: ValueKey('nav-item-${widget.entry.tabIndex}'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _pressDown(t),
        onTapUp: (_) => _pressUp(t),
        onTapCancel: () => _pressUp(t),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.96, 1.01),
            child: child,
          ),
          child: AnimatedContainer(
            duration: t.dur(const Duration(milliseconds: 140)),
            curve: LbMotion.ease,
            height: widget.compactHeight ? 32 : 35,
            margin: const EdgeInsets.only(bottom: 2),
            padding: EdgeInsets.symmetric(
              horizontal: widget.railMode ? 0 : 11,
            ),
            decoration: ShapeDecoration(
              color: active
                  ? (t.isLight ? t.plate : t.raised)
                  : (_hovered ? t.glassHoverFill : t.transparent),
              shape: shape,
            ),
            child: Row(
              mainAxisAlignment: widget.railMode
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  active ? widget.entry.activeIcon : widget.entry.regularIcon,
                  size: 17,
                  color: active ? t.accent : (_hovered ? t.ink : t.inkMuted),
                ),
                if (!widget.railMode) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodyS.copyWith(
                        color: active ? t.ink : (_hovered ? t.ink : t.inkMuted),
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.entry.monoBadge != null)
                    Text(
                      widget.entry.monoBadge!,
                      style: t.monoS.copyWith(
                        fontSize: 9.5,
                        color: t.inkFaint,
                      ),
                    ),
                  if (widget.entry.unreadCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.5,
                        vertical: 1.5,
                      ),
                      decoration: ShapeDecoration(
                        color: t.accentSoft,
                        shape: lbSquircleShape(LbRadius.chip),
                      ),
                      child: Text(
                        '${widget.entry.unreadCount}',
                        style: t.monoS.copyWith(
                          fontSize: 10,
                          color: t.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.railMode) {
      row = Tooltip(message: widget.entry.label, child: row);
    }
    return Semantics(
      selected: active,
      button: true,
      label: widget.entry.label,
      child: row,
    );
  }
}

/// Live rolling counter item in sidebar bottom strip with brief accent flash (§12, §16).
class _MiniStat extends StatefulWidget {
  final String label;
  final int value;
  const _MiniStat({required this.label, required this.value});

  @override
  State<_MiniStat> createState() => _MiniStatState();
}

class _MiniStatState extends State<_MiniStat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  @override
  void didUpdateWidget(covariant _MiniStat old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      final t = LbTokens.of(context);
      if (!t.disableEffects) {
        _flash.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return AnimatedBuilder(
      animation: _flash,
      builder: (_, __) {
        final glow = _flash.isAnimating ? (1.0 - _flash.value) : 0.0;
        final valColor = Color.lerp(t.ink, t.accent, glow)!;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.label, style: t.labelCaps.copyWith(fontSize: 9.5)),
            const SizedBox(width: 4),
            LbRollingCounter(
              text: '${widget.value}',
              style: t.monoS.copyWith(color: valColor, fontSize: 11.5),
            ),
          ],
        );
      },
    );
  }
}

/// Glass Shield Mobile Top Header (<720px) — brings desktop `.exe` polish to Android:
/// - Top 1px accent light-line (fills proportionally during active transfer).
/// - Left: real [LbBridgeMark.app] + device alias + subtle mono IP:port.
/// - Right: interactive `ON/OFF` glass status pill + Bridge Chat (`mobile-nav-chat`)
///   with unread badge + Theme Wave toggle + quick Settings gear.
class LbMobileTopBar extends StatefulWidget {
  final String alias;
  final String ipPort;
  final bool online;
  final bool isDark;
  final int activeTab;
  final int unreadChats;
  final double? activeTransferProgress;
  final VoidCallback onTogglePower;
  final VoidCallback onOpenChat;
  final ValueChanged<Offset> onToggleThemeWithOrigin;
  final VoidCallback onOpenSettings;
  final String Function(String) tr;

  const LbMobileTopBar({
    super.key,
    required this.alias,
    required this.ipPort,
    required this.online,
    required this.isDark,
    required this.activeTab,
    required this.unreadChats,
    this.activeTransferProgress,
    required this.onTogglePower,
    required this.onOpenChat,
    required this.onToggleThemeWithOrigin,
    required this.onOpenSettings,
    required this.tr,
  });

  @override
  State<LbMobileTopBar> createState() => _LbMobileTopBarState();
}

class _LbMobileTopBarState extends State<LbMobileTopBar> {
  final GlobalKey _themeKey = GlobalKey();

  void _tapTheme() {
    final box = _themeKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(box.size.center(Offset.zero))
        : Offset.zero;
    widget.onToggleThemeWithOrigin(origin);
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final ledColor = widget.online ? t.success : t.inkFaint;
    final progressFill = widget.activeTransferProgress?.clamp(0.0, 1.0);
    final transferring = progressFill != null;

    return Container(
      key: const ValueKey('mobile-top-bar'),
      decoration: BoxDecoration(
        color: hasWindowWash(context) ? t.transparent : t.isAmoled
            ? t.sidebar
            : t.glassStrong.withValues(alpha: t.isLight ? 0.88 : 0.84),
        border: Border(
          bottom: BorderSide(color: t.hairline, width: lbHairlineWidth(context)),
        ),
      ),
      child: Stack(
        children: [
          // Top 1px luminous accent light-line (fills during active transfer)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: transferring ? 1.8 : 1.0,
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          t.accentLightLine.withValues(alpha: 0.78),
                          t.accentLightLine.withValues(alpha: 0.25),
                          t.accentLightLine.withValues(alpha: 0.06),
                        ],
                      ),
                    ),
                  ),
                  if (progressFill != null)
                    Align(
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
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                LbBridgeMark.app(
                  size: 30,
                  offline: !widget.online,
                  breathingHalo: widget.online,
                ),
                const SizedBox(width: 9),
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
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.25,
                          height: 1.12,
                        ),
                      ),
                      if (widget.ipPort.isNotEmpty)
                        Text(
                          widget.ipPort,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.monoS.copyWith(
                            fontSize: 10.2,
                            color: t.inkFaint,
                            height: 1.2,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _SidebarStatusPill(
                  online: widget.online,
                  ledColor: ledColor,
                  labelOn: widget.tr('powerOn'),
                  labelOff: widget.tr('powerOff'),
                  tooltip: widget.online
                      ? widget.tr('turnOff')
                      : widget.tr('turnOn'),
                  onTap: widget.onTogglePower,
                ),
                const SizedBox(width: 4),
                LbIconButton(
                  key: const ValueKey('mobile-nav-chat'),
                  icon: widget.activeTab == 6
                      ? PhosphorIconsFill.chatCircle
                      : PhosphorIconsRegular.chatCircle,
                  tooltip: widget.tr('navMessages'),
                  badgeCount: widget.unreadChats,
                  active: widget.activeTab == 6,
                  size: 34,
                  iconSize: 17.5,
                  onTap: widget.onOpenChat,
                ),
                KeyedSubtree(
                  key: _themeKey,
                  child: LbIconButton(
                    key: const ValueKey('mobile-theme-btn'),
                    icon: widget.isDark
                        ? PhosphorIconsRegular.sun
                        : PhosphorIconsRegular.moon,
                    tooltip: widget.tr('theme'),
                    size: 34,
                    iconSize: 17.5,
                    onTap: _tapTheme,
                  ),
                ),
                LbIconButton(
                  key: const ValueKey('mobile-settings-btn'),
                  icon: widget.activeTab == 8
                      ? PhosphorIconsFill.gearSix
                      : PhosphorIconsRegular.gearSix,
                  tooltip: widget.tr('navSettings'),
                  active: widget.activeTab == 8,
                  size: 34,
                  iconSize: 17.5,
                  onTap: widget.onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Symmetrical Glass Shield Mobile Dock (<720px):
/// Exact 2-Left (Home, Devices) · DEAD-CENTER Elevated Glowing Send · 2-Right (Share, More).
/// Supports both Floating Glass Capsule and Edge-to-Edge modes (`floating`).
class LbMobileDeckBar extends StatelessWidget {
  final int activeTab;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onSendTap;
  final VoidCallback onOpenShareSheet;
  final VoidCallback onOpenMoreSheet;
  final int unreadChats;
  final int pendingApprovals;
  final String Function(String) tr;
  final bool floating;
  final double? activeTransferProgress;
  final VoidCallback? onHaptic;

  const LbMobileDeckBar({
    super.key,
    required this.activeTab,
    required this.onSelectTab,
    required this.onSendTap,
    required this.onOpenShareSheet,
    required this.onOpenMoreSheet,
    required this.unreadChats,
    required this.pendingApprovals,
    required this.tr,
    this.floating = true,
    this.activeTransferProgress,
    this.onHaptic,
  });

  void _trigger(VoidCallback cb) {
    onHaptic?.call();
    cb();
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final isShareActive = activeTab == 2 || activeTab == 3 || activeTab == 5;
    final isMoreActive =
        activeTab == 6 || activeTab == 7 || activeTab == 8;
    final moreBadge = unreadChats;

    final Decoration dockDecoration = floating
        ? ShapeDecoration(
            color: hasWindowWash(context) ? t.transparent : t.isAmoled
                ? t.sidebar
                : t.glassStrong.withValues(alpha: t.isLight ? 0.94 : 0.92),
            shape: lbSquircleShape(
              24,
              side: BorderSide(
                color: t.isLight
                    ? t.hairlineStrong
                    : t.pureWhite.withValues(alpha: 0.11),
                width: lbHairlineWidth(context),
              ),
            ),
            shadows: t.disableEffects || t.isAmoled
                ? null
                : [
                    BoxShadow(
                      color: t.pureBlack.withValues(
                        alpha: t.isLight ? 0.10 : 0.42,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
          )
        : BoxDecoration(
            color: hasWindowWash(context) ? t.transparent : t.isAmoled
                ? t.sidebar
                : t.glassStrong.withValues(alpha: t.isLight ? 0.94 : 0.92),
            border: Border(
              top: BorderSide(
                color: t.hairline,
                width: lbHairlineWidth(context),
              ),
            ),
          );

    final dockBar = Container(
      height: 64,
      decoration: dockDecoration,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Subtle 1px top accent reflection across dock
          Positioned(
            left: floating ? 24 : 0,
            right: floating ? 24 : 0,
            top: 0,
            height: 1.0,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      t.transparent,
                      t.accentLightLine.withValues(alpha: 0.55),
                      t.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Exact symmetrical 2-Left · Center spacer · 2-Right navigation row
          Row(
            children: [
              _MobileDockTab(
                key: const ValueKey('mobile-nav-home'),
                icon: PhosphorIconsRegular.house,
                activeIcon: PhosphorIconsDuotone.house,
                label: tr('navHome'),
                active: activeTab == 0,
                onTap: () => _trigger(() => onSelectTab(0)),
              ),
              _MobileDockTab(
                key: const ValueKey('mobile-nav-global'),
                icon: PhosphorIconsRegular.globe,
                activeIcon: PhosphorIconsDuotone.globe,
                label: tr('navGlobalConnect'),
                active: activeTab == 4,
                onTap: () => _trigger(() => onSelectTab(4)),
              ),
              // Reserved exact center bay for the elevated Send button
              const SizedBox(width: 72),
              _MobileDockTab(
                key: const ValueKey('mobile-nav-sharing'),
                icon: PhosphorIconsRegular.shareNetwork,
                activeIcon: PhosphorIconsDuotone.shareNetwork,
                label: tr('navSharing'),
                active: isShareActive,
                badge: pendingApprovals,
                onTap: () => _trigger(onOpenShareSheet),
              ),
              _MobileDockTab(
                key: const ValueKey('mobile-nav-more'),
                icon: PhosphorIconsRegular.squaresFour,
                activeIcon: PhosphorIconsDuotone.squaresFour,
                label: tr('more'),
                active: isMoreActive,
                badge: moreBadge,
                onTap: () => _trigger(onOpenMoreSheet),
              ),
            ],
          ),
          // DEAD-CENTER Elevated Glowing Send Action Button
          Positioned(
            top: -12,
            left: 0,
            right: 0,
            child: Center(
              child: _MobileCenterSendButton(
                key: const ValueKey('mobile-nav-send'),
                tooltip: tr('actionSendFiles'),
                progress: activeTransferProgress,
                onTap: () => _trigger(onSendTap),
              ),
            ),
          ),
        ],
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: floating
            ? const EdgeInsets.fromLTRB(12, 12, 12, 10)
            : const EdgeInsets.only(top: 10),
        child: dockBar,
      ),
    );
  }
}

class _MobileDockTab extends StatefulWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _MobileDockTab({
    super.key,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    this.badge = 0,
    required this.onTap,
  });

  @override
  State<_MobileDockTab> createState() => _MobileDockTabState();
}

class _MobileDockTabState extends State<_MobileDockTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _down(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.90,
        duration: const Duration(milliseconds: 65),
        curve: LbMotion.ease,
      );
    }
  }

  void _up(LbTokens t) {
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(LbMotion.pressSpring, _scaleCtrl.value, 1.0, 0.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _down(t),
        onTapUp: (_) => _up(t),
        onTapCancel: () => _up(t),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.86, 1.06),
            child: child,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: t.dur(const Duration(milliseconds: 220)),
                curve: LbMotion.ease,
                padding: EdgeInsets.symmetric(
                  horizontal: widget.active ? 12 : 8,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  color: widget.active
                      ? t.accent.withValues(alpha: t.isLight ? 0.14 : 0.18)
                      : t.transparent,
                  shape: lbSquircleShape(LbRadius.sm),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedScale(
                      scale: widget.active ? 1.06 : 1.0,
                      duration: t.dur(const Duration(milliseconds: 200)),
                      curve: LbMotion.ease,
                      child: widget.active
                          ? LbDuotoneIcon(
                              regular: widget.icon,
                              fill: widget.activeIcon,
                              color: t.accent,
                              size: 20,
                            )
                          : Icon(widget.icon, size: 20, color: t.inkMuted),
                    ),
                    if (widget.badge > 0)
                      Positioned(
                        right: -7,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: ShapeDecoration(
                            color: t.warn,
                            shape: lbSquircleShape(6),
                          ),
                          child: Text(
                            widget.badge > 9 ? '9+' : '${widget.badge}',
                            style: t.monoS.copyWith(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: t.pureBlack,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: t.caption.copyWith(
                    fontSize: 10.0,
                    color: widget.active ? t.accent : t.inkFaint,
                    fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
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

class _MobileCenterSendButton extends StatefulWidget {
  final String tooltip;
  final double? progress;
  final VoidCallback onTap;

  const _MobileCenterSendButton({
    super.key,
    required this.tooltip,
    this.progress,
    required this.onTap,
  });

  @override
  State<_MobileCenterSendButton> createState() =>
      _MobileCenterSendButtonState();
}

class _MobileCenterSendButtonState extends State<_MobileCenterSendButton>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _scaleCtrl = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  void _down(LbTokens t) {
    setState(() => _pressed = true);
    if (!t.disableEffects) {
      _scaleCtrl.animateTo(
        0.88,
        duration: const Duration(milliseconds: 70),
        curve: LbMotion.ease,
      );
    }
  }

  void _up(LbTokens t) {
    setState(() => _pressed = false);
    if (!t.disableEffects) {
      _scaleCtrl.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 480, damping: 20),
          _scaleCtrl.value,
          1.0,
          0.0,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final prog = widget.progress?.clamp(0.0, 1.0);
    final shape = lbSquircleShape(
      19,
      side: BorderSide(
        color: t.pureWhite.withValues(alpha: t.isLight ? 0.36 : 0.24),
        width: 1.1,
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        onTapDown: (_) => _down(t),
        onTapUp: (_) => _up(t),
        onTapCancel: () => _up(t),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _scaleCtrl,
          builder: (_, child) => Transform.scale(
            scale: _scaleCtrl.value.clamp(0.84, 1.12),
            child: child,
          ),
          child: SizedBox(
            width: 58,
            height: 58,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (prog != null)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CenterSendProgressPainter(
                        progress: prog,
                        color: t.accent,
                        track: t.rim,
                      ),
                    ),
                  ),
                Container(
                  width: 52,
                  height: 52,
                  decoration: ShapeDecoration(
                    gradient: t.primaryButtonGradient(),
                    shape: shape,
                    shadows: t.disableEffects
                        ? null
                        : [
                            BoxShadow(
                              color: t.accent.withValues(
                                alpha: t.isLight ? 0.34 : 0.44,
                              ),
                              blurRadius: _pressed ? 10 : 18,
                              offset: const Offset(0, 6),
                            ),
                            BoxShadow(
                              color: t.pureBlack.withValues(alpha: 0.28),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: Center(
                    child: AnimatedSlide(
                      offset: _pressed
                          ? const Offset(0.06, -0.06)
                          : Offset.zero,
                      duration: t.dur(const Duration(milliseconds: 120)),
                      curve: LbMotion.ease,
                      child: Icon(
                        PhosphorIconsFill.paperPlaneTilt,
                        size: 22,
                        color: t.onAccent,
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
}

class _CenterSendProgressPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color track;

  const _CenterSendProgressPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(1.2),
      const Radius.circular(20),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = track.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    final sweep = math.pi * 2.0 * progress;
    canvas.drawArc(
      rect.deflate(1.2),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CenterSendProgressPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
