import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

Future<bool> verifyOwner(bool tr) async {
  try {
    final auth = LocalAuthentication();
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(
      localizedReason: tr
          ? 'LocalBridge için kimliğini doğrula'
          : 'Verify your identity for LocalBridge',
    );
  } catch (_) {
    return false;
  }
}

/// Covers the navigator, including already open routes. Transfers remain active.
class AutoLockGate extends StatefulWidget {
  const AutoLockGate({
    super.key,
    required this.minutes,
    required this.turkish,
    required this.child,
    required this.onLock,
    this.verify = verifyOwner,
    this.now = DateTime.now,
  });
  final DateTime Function() now;
  final int minutes;
  final bool turkish;
  final Widget child;
  final ValueChanged<bool> onLock;
  final Future<bool> Function(bool) verify;
  @override
  State<AutoLockGate> createState() => AutoLockState();
}

class AutoLockState extends State<AutoLockGate> with WidgetsBindingObserver {
  bool locked = false, busy = false, failed = false;
  Timer? timer;
  late DateTime last;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_key);
    last = widget.now();
    locked = widget.minutes > 0;
    widget.onLock(locked);
  }

  @override
  void didUpdateWidget(AutoLockGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minutes != widget.minutes) {
      timer?.cancel();
      last = widget.now();
      if (!locked) _schedule();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_key);
    timer?.cancel();
    super.dispose();
  }

  bool _key(KeyEvent event) {
    if (event is KeyDownEvent) _activity();
    return false;
  }

  void _activity() {
    if (locked || widget.minutes == 0) return;
    if (_remaining <= Duration.zero) {
      lock();
      return;
    }
    last = widget.now();
  }

  Duration get _remaining =>
      Duration(minutes: widget.minutes) - widget.now().difference(last);
  void _schedule() {
    timer?.cancel();
    if (locked || widget.minutes == 0) return;
    final wait = _remaining;
    if (wait <= Duration.zero) {
      lock();
      return;
    }
    timer = Timer(wait, _schedule);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  void lock() {
    if (locked || widget.minutes == 0) return;
    timer?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      locked = true;
      failed = false;
    });
    widget.onLock(true);
  }

  Future<void> _unlock() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await widget.verify(widget.turkish);
    if (!mounted) return;
    setState(() {
      busy = false;
      failed = !ok;
      locked = !ok;
    });
    if (ok) {
      widget.onLock(false);
      last = widget.now();
      _schedule();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.turkish;
    return Listener(
      onPointerDown: (_) => _activity(),
      onPointerSignal: (_) => _activity(),
      onPointerHover: (_) => _activity(),
      onPointerMove: (_) => _activity(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: locked,
            child: TickerMode(
              enabled: !locked,
              child: ExcludeFocus(excluding: locked, child: widget.child),
            ),
          ),
          if (locked)
            Material(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 44),
                    const SizedBox(height: 18),
                    Text(
                      tr ? 'LocalBridge kilitli' : 'LocalBridge locked',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: busy ? null : _unlock,
                      icon: const Icon(Icons.fingerprint),
                      label: Text(tr ? 'Kilidi aç' : 'Unlock'),
                    ),
                    if (failed)
                      Text(
                        tr
                            ? 'Kimlik doğrulanamadı. Tekrar dene.'
                            : 'Verification failed. Try again.',
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
