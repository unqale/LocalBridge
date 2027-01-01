import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BridgeScrollBehavior extends MaterialScrollBehavior {
  const BridgeScrollBehavior();
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final controller = details.controller;
    if (controller == null ||
        axisDirectionToAxis(details.direction) != Axis.vertical ||
        MediaQuery.disableAnimationsOf(context) ||
        ![
          TargetPlatform.windows,
          TargetPlatform.linux,
          TargetPlatform.macOS,
        ].contains(getPlatform(context))) {
      return super.buildOverscrollIndicator(context, child, details);
    }
    return _Wheel(controller: controller, child: child);
  }
}

class _Wheel extends StatefulWidget {
  const _Wheel({required this.controller, required this.child});
  final ScrollController controller;
  final Widget child;
  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  double? target;
  int scrollId = 0;
  void signal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dy == 0 ||
        HardwareKeyboard.instance.isShiftPressed ||
        widget.controller.positions.length != 1) {
      return;
    }
    final p = widget.controller.position;
    if (!p.hasContentDimensions ||
        !p.physics.shouldAcceptUserOffset(p) ||
        p.maxScrollExtent <= p.minScrollExtent) {
      return;
    }
    final delta =
        event.scrollDelta.dy.clamp(-48.0, 48.0) *
        (p.axisDirection == AxisDirection.up ? -1 : 1);
    final last = target ?? p.pixels;
    final start = (last - p.pixels) * delta < 0 ? p.pixels : last;
    final end = (start + delta)
        .clamp(p.minScrollExtent, p.maxScrollExtent)
        .toDouble();
    if (end == p.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final id = ++scrollId;
      target = end;
      p
          .animateTo(
            end,
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted && scrollId == id) target = null;
          });
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      widget.child,
      Positioned.fill(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: signal,
        ),
      ),
    ],
  );
}

/// Resolve the wheel before the sidebar's own scrollable, even in short
/// windows. Clicks and touch drags still reach the navigation items.
class SidebarWheel extends StatefulWidget {
  const SidebarWheel({
    super.key,
    required this.tabs,
    required this.current,
    required this.select,
    required this.child,
  });
  final List<int> tabs;
  final int current;
  final ValueChanged<int> select;
  final Widget child;
  @override
  State<SidebarWheel> createState() => _SidebarWheelState();
}

class _SidebarWheelState extends State<SidebarWheel> {
  // Multiple notches can arrive before the parent rebuilds.
  int? pending;

  @override
  void didUpdateWidget(SidebarWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    pending = null;
  }

  void signal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0 ||
        event.kind != PointerDeviceKind.mouse) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final index = widget.tabs.indexOf(pending ?? widget.current);
      if (index < 0) return;
      final next = index + event.scrollDelta.dy.sign.toInt();
      if (next < 0 || next >= widget.tabs.length) return;
      pending = widget.tabs[next];
      widget.select(widget.tabs[next]);
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      widget.child,
      Positioned.fill(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: signal,
        ),
      ),
    ],
  );
}
