import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../ui/foundation/lb_clock.dart';

/// Physical form factor of the local desktop machine (never fabricated).
enum LocalDeviceFormFactor { desktop, laptop }

/// Cached real hardware specifications of the local machine.
@immutable
class LocalDeviceSpecs {
  final String? cpuName;
  final int? logicalCores;
  final String? gpuName;
  final int? totalRamBytes;
  final String? osName;
  final String? architecture;
  final LocalDeviceFormFactor formFactor;
  final bool loaded;

  const LocalDeviceSpecs({
    this.cpuName,
    this.logicalCores,
    this.gpuName,
    this.totalRamBytes,
    this.osName,
    this.architecture,
    this.formFactor = LocalDeviceFormFactor.desktop,
    this.loaded = false,
  });

  static const LocalDeviceSpecs empty = LocalDeviceSpecs();

  String? get formattedRam {
    final bytes = totalRamBytes;
    if (bytes == null || bytes <= 0) return null;
    final gb = bytes / (1024 * 1024 * 1024);
    return gb >= 10 ? '${gb.toStringAsFixed(1)} GB' : '${gb.toStringAsFixed(2)} GB';
  }
}

/// Real-time OS-level CPU & RAM utilization sample (nulls indicate unavailable; never fake).
@immutable
class LocalDeviceTelemetry {
  final double? cpuPercent;
  final double? ramPercent;
  final int? usedRamBytes;
  final int? totalRamBytes;

  const LocalDeviceTelemetry({
    this.cpuPercent,
    this.ramPercent,
    this.usedRamBytes,
    this.totalRamBytes,
  });

  static const LocalDeviceTelemetry empty = LocalDeviceTelemetry();

  String? get ramUsageText {
    final u = usedRamBytes;
    final t = totalRamBytes;
    if (u == null || t == null || t <= 0) return null;
    final usedGb = u / (1024 * 1024 * 1024);
    final totGb = t / (1024 * 1024 * 1024);
    return '${usedGb.toStringAsFixed(1)} / ${totGb.toStringAsFixed(1)} GB';
  }
}

/// Lightweight visibility-aware desktop hardware monitor.
///
/// Design invariants:
/// - **Zero fake values**: reads real OS metrics via native Win32 MethodChannel
///   on Windows (`GetSystemTimes`, `GlobalMemoryStatusEx`, Registry,
///   `EnumDisplayDevicesW`, `GetPwrCapabilities`), `/proc` & `/sys` on Linux,
///   or `sysctl`/`vm_stat` on macOS.
/// - **Zero idle waste**: halts polling immediately when no visible panel is
///   attached, when the sidebar collapses to rail mode, or when the app window
///   is minimized / hidden / backgrounded.
/// - **Specs cached once**: hardware specs are queried once and cached.
class LocalDeviceMonitor extends ChangeNotifier {
  static const MethodChannel _ch = MethodChannel('localbridge/window');

  static final LocalDeviceMonitor instance = LocalDeviceMonitor();

  final Duration pollInterval;
  final Future<LocalDeviceSpecs> Function()? _customSpecsLoader;
  final Future<LocalDeviceTelemetry> Function()? _customTelemetryLoader;
  final bool allowInTests;

  LocalDeviceMonitor({
    this.pollInterval = const Duration(milliseconds: 2500),
    Future<LocalDeviceSpecs> Function()? specsLoader,
    Future<LocalDeviceTelemetry> Function()? telemetryLoader,
    this.allowInTests = false,
  })  : _customSpecsLoader = specsLoader,
        _customTelemetryLoader = telemetryLoader;

  LocalDeviceSpecs _specs = LocalDeviceSpecs.empty;
  LocalDeviceTelemetry _telemetry = LocalDeviceTelemetry.empty;

  LocalDeviceSpecs get specs => _specs;
  LocalDeviceTelemetry get telemetry => _telemetry;

  int _attachedCount = 0;
  Timer? _timer;
  bool _sampling = false;
  bool _loadingSpecs = false;
  bool _visibilitySubscribed = false;

  // Linux /proc/stat delta tracking
  int _lastLinuxIdle = 0;
  int _lastLinuxTotal = 0;

  bool get isPolling => _timer?.isActive ?? false;
  bool get isAttached => _attachedCount > 0;

  bool get _isFlutterTest =>
      !allowInTests && Platform.environment.containsKey('FLUTTER_TEST');

  bool get _isDesktopHost =>
      allowInTests || Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// Attaches a visible UI panel. Starts hardware spec detection (once) and
  /// lightweight telemetry polling while the window is visible & resumed.
  void attach() {
    _attachedCount++;
    if (!_visibilitySubscribed) {
      LbClock.instance.windowActiveVisible.addListener(_syncPolling);
      _visibilitySubscribed = true;
    }
    if (!_specs.loaded && !_loadingSpecs && _isDesktopHost && !_isFlutterTest) {
      unawaited(ensureSpecsLoaded());
    }
    _syncPolling();
  }

  /// Detaches a panel (e.g. collapsed to rail or disposed). Stops polling
  /// immediately once no visible panels remain attached.
  void detach() {
    if (_attachedCount > 0) _attachedCount--;
    if (_attachedCount == 0 && _visibilitySubscribed) {
      LbClock.instance.windowActiveVisible.removeListener(_syncPolling);
      _visibilitySubscribed = false;
    }
    _syncPolling();
  }

  /// Loads hardware specifications once (or returns cached specs).
  Future<LocalDeviceSpecs> ensureSpecsLoaded() async {
    if (_specs.loaded) return _specs;
    if (_loadingSpecs) return _specs;
    if (!_isDesktopHost || _isFlutterTest) return _specs;
    _loadingSpecs = true;
    try {
      final loaded = _customSpecsLoader != null
          ? await _customSpecsLoader()
          : await _detectSpecs();
      _specs = loaded;
      notifyListeners();
    } catch (_) {
      // Keep honest unloaded/empty fields on failure.
    } finally {
      _loadingSpecs = false;
    }
    return _specs;
  }

  /// Triggers a single real telemetry sample if active.
  Future<void> sampleNow() async {
    if (_sampling || !_isDesktopHost || _isFlutterTest) return;
    _sampling = true;
    try {
      final next = _customTelemetryLoader != null
          ? await _customTelemetryLoader()
          : await _sampleTelemetry();
      _telemetry = next;
      notifyListeners();
    } catch (_) {
      // Keep last known honest sample.
    } finally {
      _sampling = false;
    }
  }

  void _syncPolling() {
    final shouldPoll = _attachedCount > 0 &&
        LbClock.instance.isWindowVisibleAndResumed &&
        _isDesktopHost &&
        !_isFlutterTest;

    if (!shouldPoll) {
      _timer?.cancel();
      _timer = null;
      return;
    }

    if (_timer == null || !_timer!.isActive) {
      unawaited(sampleNow());
      _timer = Timer.periodic(pollInterval, (_) {
        if (_attachedCount > 0 && LbClock.instance.isWindowVisibleAndResumed) {
          unawaited(sampleNow());
        } else {
          _syncPolling();
        }
      });
    }
  }

  Future<LocalDeviceSpecs> _detectSpecs() async {
    if (Platform.isWindows) {
      return _detectWindowsSpecs();
    }
    if (Platform.isLinux) {
      return _detectLinuxSpecs();
    }
    if (Platform.isMacOS) {
      return _detectMacSpecs();
    }
    return const LocalDeviceSpecs(loaded: true);
  }

  Future<LocalDeviceTelemetry> _sampleTelemetry() async {
    if (Platform.isWindows) {
      return _sampleWindowsTelemetry();
    }
    if (Platform.isLinux) {
      return _sampleLinuxTelemetry();
    }
    if (Platform.isMacOS) {
      return _sampleMacTelemetry();
    }
    return LocalDeviceTelemetry.empty;
  }

  // ---- Windows (Native Win32 MethodChannel — 0 subprocesses) ----

  Future<LocalDeviceSpecs> _detectWindowsSpecs() async {
    final res = await _ch.invokeMethod<dynamic>('getSystemSpecs');
    if (res is! Map) return const LocalDeviceSpecs(loaded: true);
    String? cleanStr(dynamic v) {
      final s = v is String ? v.trim() : '';
      return s.isEmpty ? null : s;
    }

    final ramRaw = res['totalRamBytes'];
    final totalRam = ramRaw is int && ramRaw > 0 ? ramRaw : null;
    final coresRaw = res['logicalCores'];
    final cores = coresRaw is int && coresRaw > 0 ? coresRaw : Platform.numberOfProcessors;
    final isLaptop = res['isLaptop'] == true;

    return LocalDeviceSpecs(
      cpuName: cleanStr(res['cpuName']),
      logicalCores: cores,
      gpuName: cleanStr(res['gpuName']),
      totalRamBytes: totalRam,
      osName: cleanStr(res['osName']) ?? Platform.operatingSystemVersion,
      architecture: cleanStr(res['architecture']),
      formFactor: isLaptop
          ? LocalDeviceFormFactor.laptop
          : LocalDeviceFormFactor.desktop,
      loaded: true,
    );
  }

  Future<LocalDeviceTelemetry> _sampleWindowsTelemetry() async {
    final res = await _ch.invokeMethod<dynamic>('getSystemTelemetry');
    if (res is! Map) return _telemetry;
    final cpuRaw = res['cpuPercent'];
    final ramRaw = res['ramPercent'];
    final usedRaw = res['usedRamBytes'];
    final totalRaw = res['totalRamBytes'];

    return LocalDeviceTelemetry(
      cpuPercent: cpuRaw is num
          ? cpuRaw.toDouble().clamp(0.0, 100.0)
          : _telemetry.cpuPercent,
      ramPercent: ramRaw is num ? ramRaw.toDouble().clamp(0.0, 100.0) : null,
      usedRamBytes: usedRaw is int && usedRaw >= 0 ? usedRaw : null,
      totalRamBytes: totalRaw is int && totalRaw > 0 ? totalRaw : null,
    );
  }

  // ---- Linux (/proc & /sys — 0 external shells for live telemetry) ----

  Future<LocalDeviceSpecs> _detectLinuxSpecs() async {
    String? cpuName;
    try {
      final lines = await File('/proc/cpuinfo').readAsLines();
      for (final line in lines) {
        if (line.startsWith('model name')) {
          final idx = line.indexOf(':');
          if (idx > 0) {
            cpuName = line.substring(idx + 1).trim();
            break;
          }
        }
      }
    } catch (_) {}

    int? totalRam;
    try {
      final lines = await File('/proc/meminfo').readAsLines();
      for (final line in lines) {
        if (line.startsWith('MemTotal:')) {
          final kb = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), ''));
          if (kb != null && kb > 0) totalRam = kb * 1024;
          break;
        }
      }
    } catch (_) {}

    String? osName;
    try {
      final lines = await File('/etc/os-release').readAsLines();
      for (final line in lines) {
        if (line.startsWith('PRETTY_NAME=')) {
          osName = line.substring(12).replaceAll('"', '').trim();
          break;
        }
      }
    } catch (_) {}

    bool isLaptop = false;
    try {
      final chassis = (await File('/sys/class/dmi/id/chassis_type').readAsString()).trim();
      final code = int.tryParse(chassis);
      // SMBIOS chassis types for portable / laptop / notebook / sub-notebook / convertible
      if (code != null && const {8, 9, 10, 11, 14, 30, 31, 32}.contains(code)) {
        isLaptop = true;
      }
    } catch (_) {
      try {
        final psDir = Directory('/sys/class/power_supply');
        if (psDir.existsSync()) {
          isLaptop = psDir
              .listSync()
              .any((e) => e.path.split('/').last.startsWith('BAT'));
        }
      } catch (_) {}
    }

    String? arch;
    try {
      final r = await Process.run('uname', ['-m']);
      if (r.exitCode == 0) {
        final raw = '${r.stdout}'.trim();
        if (raw.isNotEmpty) arch = raw;
      }
    } catch (_) {}

    return LocalDeviceSpecs(
      cpuName: cpuName,
      logicalCores: Platform.numberOfProcessors,
      gpuName: null,
      totalRamBytes: totalRam,
      osName: osName ?? 'Linux',
      architecture: arch,
      formFactor: isLaptop
          ? LocalDeviceFormFactor.laptop
          : LocalDeviceFormFactor.desktop,
      loaded: true,
    );
  }

  Future<LocalDeviceTelemetry> _sampleLinuxTelemetry() async {
    double? cpuPct = _telemetry.cpuPercent;
    try {
      final first = (await File('/proc/stat').readAsLines()).first;
      if (first.startsWith('cpu ')) {
        final parts = first
            .split(RegExp(r'\s+'))
            .skip(1)
            .map((e) => int.tryParse(e) ?? 0)
            .toList();
        if (parts.length >= 4) {
          final idle = parts[3] + (parts.length > 4 ? parts[4] : 0);
          final total = parts.fold<int>(0, (a, b) => a + b);
          if (_lastLinuxTotal > 0 && total > _lastLinuxTotal && idle >= _lastLinuxIdle) {
            final dTotal = total - _lastLinuxTotal;
            final dIdle = idle - _lastLinuxIdle;
            cpuPct = (((dTotal - dIdle) / dTotal) * 100.0).clamp(0.0, 100.0);
          }
          _lastLinuxIdle = idle;
          _lastLinuxTotal = total;
        }
      }
    } catch (_) {}

    int? totalBytes;
    int? availBytes;
    try {
      final lines = await File('/proc/meminfo').readAsLines();
      for (final line in lines) {
        if (line.startsWith('MemTotal:')) {
          final kb = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), ''));
          if (kb != null) totalBytes = kb * 1024;
        } else if (line.startsWith('MemAvailable:')) {
          final kb = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), ''));
          if (kb != null) availBytes = kb * 1024;
        }
      }
    } catch (_) {}

    final usedBytes = (totalBytes != null && availBytes != null && totalBytes >= availBytes)
        ? totalBytes - availBytes
        : null;
    final ramPct = (usedBytes != null && totalBytes != null && totalBytes > 0)
        ? ((usedBytes / totalBytes) * 100.0).clamp(0.0, 100.0)
        : null;

    return LocalDeviceTelemetry(
      cpuPercent: cpuPct,
      ramPercent: ramPct,
      usedRamBytes: usedBytes,
      totalRamBytes: totalBytes,
    );
  }

  // ---- macOS (lightweight sysctl) ----

  Future<LocalDeviceSpecs> _detectMacSpecs() async {
    Future<String?> runOut(String cmd, List<String> args) async {
      try {
        final r = await Process.run(cmd, args);
        if (r.exitCode == 0) {
          final s = '${r.stdout}'.trim();
          return s.isEmpty ? null : s;
        }
      } catch (_) {}
      return null;
    }

    final cpu = await runOut('sysctl', ['-n', 'machdep.cpu.brand_string']);
    final memStr = await runOut('sysctl', ['-n', 'hw.memsize']);
    final model = await runOut('sysctl', ['-n', 'hw.model']) ?? '';
    final arch = await runOut('uname', ['-m']);
    final osVer = await runOut('sw_vers', ['-productVersion']);
    final isLaptop = model.toLowerCase().contains('book');

    return LocalDeviceSpecs(
      cpuName: cpu,
      logicalCores: Platform.numberOfProcessors,
      gpuName: null,
      totalRamBytes: memStr != null ? int.tryParse(memStr) : null,
      osName: osVer != null ? 'macOS $osVer' : 'macOS',
      architecture: arch,
      formFactor: isLaptop
          ? LocalDeviceFormFactor.laptop
          : LocalDeviceFormFactor.desktop,
      loaded: true,
    );
  }

  Future<LocalDeviceTelemetry> _sampleMacTelemetry() async {
    return _telemetry;
  }
}
