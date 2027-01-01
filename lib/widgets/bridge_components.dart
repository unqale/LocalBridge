import 'package:flutter/material.dart';

import '../ui/kit/lb_kit.dart';

/// Glass Shield compatibility facade for legacy `Bridge*` widgets referenced in Settings & dialogs.
/// Delegates directly to [LbTokens] and `lb_kit` (ZERO hardcoded colors, ZERO dead v3.0.6 layers).

/// Formats throughput in bytes/second as human-readable speed (`B/s`, `KB/s`, `MB/s`, `GB/s`).
String fmtSpeed(double bytesPerSec) {
  if (bytesPerSec <= 0 || !bytesPerSec.isFinite) return '0 B/s';
  if (bytesPerSec < 1024) return '${bytesPerSec.round()} B/s';
  if (bytesPerSec < 1024 * 1024) {
    return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
  }
  if (bytesPerSec < 1024 * 1024 * 1024) {
    return '${(bytesPerSec / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }
  return '${(bytesPerSec / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
}

enum BridgeButtonVariant { primary, secondary, subtle, danger }

class BridgeKineticShell extends StatefulWidget {
  final bool enabled;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;
  final Color? glowColor;
  final double glowRadius;
  final double glowIntensity;
  final double hoverLift;
  final double pressScale;
  final Widget Function(
    BuildContext context,
    bool hovered,
    bool pressed,
    bool focused,
  ) builder;

  const BridgeKineticShell({
    super.key,
    this.enabled = true,
    this.onTap,
    this.borderRadius,
    this.glowColor,
    this.glowRadius = 90,
    this.glowIntensity = 0.8,
    this.hoverLift = 1.0,
    this.pressScale = 0.97,
    required this.builder,
  });

  @override
  State<BridgeKineticShell> createState() => _BridgeKineticShellState();
}

class _BridgeKineticShellState extends State<BridgeKineticShell> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    final active = widget.enabled && widget.onTap != null;
    final scale =
        active && _pressed && !t.disableEffects ? widget.pressScale : 1.0;
    final dy = active && !t.disableEffects
        ? (_pressed ? 1.0 : (_hovered ? -widget.hoverLift : 0.0))
        : 0.0;

    return FocusableActionDetector(
      enabled: active,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTapDown: active ? (_) => setState(() => _pressed = true) : null,
        onTapUp: active ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: active ? () => setState(() => _pressed = false) : null,
        onTap: active ? widget.onTap : null,
        child: AnimatedScale(
          scale: scale,
          duration: t.dur(LbMotion.instant),
          curve: LbMotion.ease,
          child: AnimatedContainer(
            duration: t.dur(LbMotion.quick),
            curve: LbMotion.ease,
            transform: Matrix4.translationValues(0, dy, 0),
            child: widget.builder(context, _hovered, _pressed, _focused),
          ),
        ),
      ),
    );
  }
}

class BridgeButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final BridgeButtonVariant variant;
  final bool compact;
  final bool fullWidth;
  final bool busy;
  final bool iconTrailing;

  const BridgeButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.variant = BridgeButtonVariant.primary,
    this.compact = false,
    this.fullWidth = false,
    this.busy = false,
    this.iconTrailing = false,
  });

  @override
  Widget build(BuildContext context) {
    final mapped = switch (variant) {
      BridgeButtonVariant.primary => LbButtonVariant.primary,
      BridgeButtonVariant.secondary => LbButtonVariant.secondary,
      BridgeButtonVariant.subtle => LbButtonVariant.ghost,
      BridgeButtonVariant.danger => LbButtonVariant.danger,
    };
    return LbButton(
      label: label,
      icon: icon,
      onTap: onTap,
      variant: mapped,
      compact: compact,
      fullWidth: fullWidth,
      loading: busy,
    );
  }
}

class BridgeStatusBadge extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  final bool showDot;

  const BridgeStatusBadge({
    super.key,
    required this.label,
    this.color,
    this.icon,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return LbChip(
      label: label,
      color: color,
      icon: icon,
      showLed: showDot,
    );
  }
}

class BridgeDropdownOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  const BridgeDropdownOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

class BridgeDropdown<T> extends StatelessWidget {
  final String? label;
  final T value;
  final List<BridgeDropdownOption<T>> options;
  final ValueChanged<T>? onChanged;
  final bool compact;
  final bool enabled;

  const BridgeDropdown({
    super.key,
    this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.compact = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final active = enabled && onChanged != null;
    final child = LbDropdown<T>(
      label: label,
      value: value,
      compact: compact,
      options: [
        for (final o in options)
          LbDropdownOption<T>(value: o.value, label: o.label, icon: o.icon),
      ],
      onChanged: (v) {
        if (active) onChanged!(v);
      },
    );
    if (active) return child;
    return IgnorePointer(
      child: DefaultTextStyle.merge(
        style: TextStyle(color: LbTokens.of(context).inkFaint),
        child: child,
      ),
    );
  }
}

class BridgeEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool compact;

  const BridgeEmptyState({
    super.key,
    this.icon = PhosphorIconsRegular.shieldCheck,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return LbEmptyState(
      icon: icon,
      title: title,
      subtitle: subtitle,
      actions: actions,
    );
  }
}

class BridgeIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? color;
  final double size;
  final double iconSize;

  const BridgeIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
    this.size = 34,
    this.iconSize = 17,
  });

  @override
  Widget build(BuildContext context) {
    return LbIconButton(
      icon: icon,
      onTap: onTap,
      tooltip: tooltip,
      color: color,
      size: size,
      iconSize: iconSize,
    );
  }
}

class BridgeChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const BridgeChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return LbChip(
      label: label,
      color: selected ? t.accent : null,
      onTap: onTap,
    );
  }
}

class BridgeSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const BridgeSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => LbSwitch(value: value, onChanged: onChanged);
}

class BridgeSpinner extends StatelessWidget {
  final double size;
  final double strokeWidth;
  final Color? color;

  const BridgeSpinner({
    super.key,
    this.size = 16,
    this.strokeWidth = 2.0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final t = LbTokens.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        valueColor: AlwaysStoppedAnimation<Color>(color ?? t.accent),
      ),
    );
  }
}
