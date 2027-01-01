import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Single application-wide hybrid animation clock (§7.1).
///
/// Guarantees:
/// - **0 frames when unfocused/minimized/hidden/idle**: immediately cancels both
///   the VSync [Ticker] and ambient [Timer] whenever there are zero subscribers,
///   on window blur/minimize, or when Lite Mode / reduced motion is active.
/// - **30 fps ambient, 60 fps active (§7.1)**:
///   - When [active] has subscribers (active file transfer, handshake modal,
///     loading button, peer entrance burst), drives smoothly on display VSync
///     via a single [Ticker] (~60 fps).
///   - When only [ambient] or [slowAmbient] have subscribers (focused idle:
///     radar sweep, online pulse, logo halo, 60s Aurora drift), uses a single
///     lightweight 33ms [Timer.periodic] (~30 fps) instead of a continuous
///     144Hz VSync [Ticker], preventing Windows ANGLE SwapBuffers CPU spin
///     while keeping radar & ambient motion completely smooth.
class LbClock {
  LbClock._();

  static final LbClock instance = LbClock._();

  /// Interval for smooth ~30fps ambient motion (§7.1).
  static const Duration ambientInterval = Duration(milliseconds: 33);

  /// Gentle ~15fps channel for ultra-slow 60s Aurora transform drift & empty float.
  final LbClockChannel slowAmbient = LbClockChannel._(minIntervalUs: 66000);

  /// Smooth 30fps channel for radar sweep, logo breathing halo, online pulse, sparkline.
  final LbClockChannel ambient = LbClockChannel._(minIntervalUs: 32000);

  /// Full 60fps VSync channel for active transfers, progress band, loading, handshake.
  final LbClockChannel active = LbClockChannel._(minIntervalUs: 0);

  Ticker? _ticker;
  Timer? _ambientTimer;
  Duration _interval = ambientInterval;
  Duration _elapsed = Duration.zero;
  Duration _lastTick = Duration.zero;
  bool _windowVisible = true;
  bool _windowFocused = true;
  bool _appResumed = true;
  bool _effectsDisabled = false;

  /// Broadcasts true only while the app window is both visible and resumed
  /// (used by lightweight telemetry monitors to halt completely when hidden/minimized).
  final ValueNotifier<bool> windowActiveVisible = ValueNotifier<bool>(true);

  bool get isWindowVisibleAndResumed => _windowVisible && _appResumed;

  /// Current monotonically increasing clock time in seconds (pauses when halted).
  double get seconds => _elapsed.inMicroseconds / 1000000.0;

  bool get isRunning =>
      (_ticker?.isActive ?? false) || (_ambientTimer?.isActive ?? false);

  bool get _hasActiveListeners => active._activeListeners > 0;

  bool get _hasAnyListeners =>
      slowAmbient._activeListeners > 0 ||
      ambient._activeListeners > 0 ||
      active._activeListeners > 0;

  bool get _shouldRun =>
      !_effectsDisabled &&
      _windowVisible &&
      _windowFocused &&
      _appResumed &&
      _hasAnyListeners;

  void setWindowVisible(bool visible) {
    if (_windowVisible == visible) return;
    _windowVisible = visible;
    windowActiveVisible.value = _windowVisible && _appResumed;
    _syncDriver();
  }

  void setWindowFocused(bool focused) {
    if (_windowFocused == focused) return;
    _windowFocused = focused;
    _syncDriver();
  }

  void setAppLifecycle(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    windowActiveVisible.value = _windowVisible && _appResumed;
    _syncDriver();
  }

  void setEffectsDisabled(bool disabled) {
    if (_effectsDisabled == disabled) return;
    _effectsDisabled = disabled;
    _syncDriver();
  }

  void _onChannelSubscriptionChanged() => _syncDriver();

  void _syncDriver() {
    if (!_shouldRun) {
      _stopTicker();
      _stopAmbientTimer();
      return;
    }

    if (_hasActiveListeners) {
      // Full 60fps display VSync when active transfers / springs / dialogs run.
      _stopAmbientTimer();
      _ticker ??= Ticker(_onVSyncTick);
      if (!_ticker!.isActive) {
        _lastTick = Duration.zero;
        _ticker!.start();
      }
    } else {
      // Smooth ~30fps timer for ambient radar sweep & Aurora drift (zero VSync spin).
      _stopTicker();
      final interval = ambient._activeListeners == 0
          ? const Duration(milliseconds: 66)
          : ambientInterval;
      if (_interval != interval) {
        _stopAmbientTimer();
        _interval = interval;
      }
      _ambientTimer ??= Timer.periodic(_interval, _onAmbientTick);
    }
  }

  void _stopTicker() {
    if (_ticker != null) {
      if (_ticker!.isActive) _ticker!.stop();
      _ticker!.dispose();
      _ticker = null;
    }
    _lastTick = Duration.zero;
  }

  void _stopAmbientTimer() {
    _ambientTimer?.cancel();
    _ambientTimer = null;
  }

  void _onVSyncTick(Duration rawElapsed) {
    final dt =
        _lastTick == Duration.zero ? Duration.zero : (rawElapsed - _lastTick);
    _lastTick = rawElapsed;
    if (dt > Duration.zero && dt < const Duration(milliseconds: 250)) {
      _elapsed += dt;
    }
    _dispatchAll();
  }

  void _onAmbientTick(Timer _) {
    if (!_shouldRun || _hasActiveListeners) {
      _syncDriver();
      return;
    }
    _elapsed += _interval;
    _dispatchAll();
  }

  void _dispatchAll() {
    final nowUs = _elapsed.inMicroseconds;
    active._maybeDispatch(nowUs);
    ambient._maybeDispatch(nowUs);
    slowAmbient._maybeDispatch(nowUs);
    if (!_shouldRun) _syncDriver();
  }

  /// Stops the clock and releases resources (used in tests / app exit).
  void dispose() {
    _stopTicker();
    _stopAmbientTimer();
    slowAmbient._reset();
    ambient._reset();
    active._reset();
  }
}

class LbClockChannel extends ChangeNotifier {
  final int minIntervalUs;
  int _activeListeners = 0;
  int _lastDispatchUs = -1000000;

  LbClockChannel._({required this.minIntervalUs});

  void _maybeDispatch(int nowUs) {
    if (_activeListeners <= 0) return;
    if (minIntervalUs == 0 || (nowUs - _lastDispatchUs) >= minIntervalUs) {
      _lastDispatchUs = nowUs;
      notifyListeners();
    }
  }

  void _reset() {
    _lastDispatchUs = -1000000;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _activeListeners++;
    LbClock.instance._onChannelSubscriptionChanged();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_activeListeners > 0) _activeListeners--;
    LbClock.instance._onChannelSubscriptionChanged();
  }
}
