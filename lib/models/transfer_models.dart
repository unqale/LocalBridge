import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

/// Transfer direction for active transfer tracking.
enum TransferDirection { send, receive, qrServe }

/// Live active transfer entry with real measured speed, ETA, TLS/SHA-256 badges,
/// and pause/resume continuation state.
class ActiveTransfer {
  final String id;
  final String fileName;
  final String peerName;
  final TransferDirection direction;
  final int totalBytes;
  final DateTime startedAt;
  final bool encrypted;
  final bool sha256Verified;
  final int? fileIndex;
  final int? totalFiles;
  int resumedFromBytes;
  int transferredBytes;
  double speedBytesPerSec;
  bool paused;
  bool cancelled;
  final void Function()? onCancel;
  final void Function()? onPauseToggle;

  int _lastSampleBytes = 0;
  DateTime _lastSampleAt;

  ActiveTransfer({
    required this.id,
    required this.fileName,
    required this.peerName,
    required this.direction,
    required this.totalBytes,
    this.encrypted = false,
    this.sha256Verified = false,
    this.fileIndex,
    this.totalFiles,
    this.resumedFromBytes = 0,
    this.transferredBytes = 0,
    this.speedBytesPerSec = 0,
    this.paused = false,
    this.cancelled = false,
    this.onCancel,
    this.onPauseToggle,
    DateTime? startedAt,
  })  : startedAt = startedAt ?? DateTime.now(),
        _lastSampleBytes = transferredBytes,
        _lastSampleAt = startedAt ?? DateTime.now();

  bool get canPause => onPauseToggle != null && !cancelled;

  double get progress =>
      totalBytes > 0 ? (transferredBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  int get percent => (progress * 100).round().clamp(0, 100);

  Duration? get eta {
    if (paused || totalBytes <= 0 || speedBytesPerSec <= 1) return null;
    final remaining = totalBytes - transferredBytes;
    if (remaining <= 0) return Duration.zero;
    final secs = (remaining / speedBytesPerSec).ceil();
    if (secs > 86400 * 7) return null;
    return Duration(seconds: secs);
  }

  void markPaused() {
    paused = true;
    speedBytesPerSec = 0;
  }

  void markResumed(int offsetBytes) {
    paused = false;
    resumedFromBytes = offsetBytes;
    transferredBytes = offsetBytes;
    _lastSampleBytes = offsetBytes;
    _lastSampleAt = DateTime.now();
    speedBytesPerSec = 0;
  }

  /// Updates transferred byte count and computes exponentially smoothed real speed.
  void updateProgress(int bytes) {
    transferredBytes = bytes;
    if (paused) return;
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastSampleAt).inMilliseconds;
    if (elapsedMs >= 200) {
      final deltaBytes = bytes - _lastSampleBytes;
      if (deltaBytes >= 0) {
        final instantSpeed = deltaBytes / (elapsedMs / 1000.0);
        speedBytesPerSec = speedBytesPerSec <= 0
            ? instantSpeed
            : (speedBytesPerSec * 0.45 + instantSpeed * 0.55);
      }
      _lastSampleBytes = bytes;
      _lastSampleAt = now;
    }
  }
}

/// Tracks real live Rx and Tx throughput samples (zero fake numbers).
class ThroughputTracker {
  static const int maxSamples = 24;
  final List<double> _rxHistory = List<double>.filled(maxSamples, 0.0, growable: true);
  final List<double> _txHistory = List<double>.filled(maxSamples, 0.0, growable: true);

  int _pendingRxBytes = 0;
  int _pendingTxBytes = 0;
  double currentRxBytesPerSec = 0.0;
  double currentTxBytesPerSec = 0.0;
  DateTime _lastTick = DateTime.now();

  List<double> get rxHistory => List<double>.unmodifiable(_rxHistory);
  List<double> get txHistory => List<double>.unmodifiable(_txHistory);

  void recordRx(int bytes) {
    if (bytes > 0) _pendingRxBytes += bytes;
  }

  void recordTx(int bytes) {
    if (bytes > 0) _pendingTxBytes += bytes;
  }

  /// Advances the rolling window by one tick. Returns true if values changed.
  bool tick() {
    final now = DateTime.now();
    final elapsedSec = now.difference(_lastTick).inMilliseconds / 1000.0;
    if (elapsedSec <= 0.05) return false;
    _lastTick = now;

    final rx = _pendingRxBytes / elapsedSec;
    final tx = _pendingTxBytes / elapsedSec;
    _pendingRxBytes = 0;
    _pendingTxBytes = 0;

    final hadValues = currentRxBytesPerSec > 0 || currentTxBytesPerSec > 0;
    currentRxBytesPerSec = rx;
    currentTxBytesPerSec = tx;

    if (_rxHistory.length >= maxSamples) _rxHistory.removeAt(0);
    if (_txHistory.length >= maxSamples) _txHistory.removeAt(0);
    _rxHistory.add(rx);
    _txHistory.add(tx);

    return hadValues || rx > 0 || tx > 0;
  }

  void reset() {
    _pendingRxBytes = 0;
    _pendingTxBytes = 0;
    currentRxBytesPerSec = 0;
    currentTxBytesPerSec = 0;
    for (var i = 0; i < _rxHistory.length; i++) {
      _rxHistory[i] = 0;
      _txHistory[i] = 0;
    }
  }
}

/// Share presets for the Native QR Sharing Engine.
enum QrShareMode { quick, secure, private }

/// Single item registered in a LocalBridge QR / Browser share session.
/// Files remain at their original location on disk — zero cloud uploads or redundant copies.
class QrShareItem {
  final String id;
  final String name;
  final String relativePath;
  final int size;
  final String? localPath;
  final PlatformFile? platformFile;
  final DateTime? initialModified;

  QrShareItem({
    required this.id,
    required this.name,
    required this.relativePath,
    required this.size,
    this.localPath,
    this.platformFile,
    this.initialModified,
  });

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  String get folderPath {
    final normalized = relativePath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx > 0 ? normalized.substring(0, idx) : '';
  }

  /// Safe MIME type for downloads/previews. Executable or scriptable formats
  /// (HTML, SVG, JS, APK, EXE) are strictly forced to application/octet-stream.
  String get safeMimeType {
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'txt':
      case 'md':
      case 'log':
      case 'csv':
      case 'yaml':
      case 'yml':
      case 'dart':
      case 'py':
      case 'cpp':
      case 'c':
      case 'h':
      case 'rs':
      case 'go':
      case 'kt':
      case 'java':
        return 'text/plain; charset=utf-8';
      case 'json':
        return 'application/json; charset=utf-8';
      case 'pdf':
        return 'application/pdf';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      case 'm4a':
        return 'audio/mp4';
      case 'flac':
        return 'audio/flac';
      case 'mp4':
      case 'm4v':
        return 'video/mp4';
      case 'webm':
        return 'video/webm';
      case 'mov':
        return 'video/quicktime';
      default:
        return 'application/octet-stream';
    }
  }

  /// Explicit preview category for LocalBridge Web safe preview modal.
  /// Strictly excludes HTML, SVG, JS, executables, and active documents.
  String get previewKind {
    switch (extension) {
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'webp':
      case 'gif':
      case 'bmp':
        return 'image';
      case 'txt':
      case 'md':
      case 'log':
      case 'csv':
      case 'json':
      case 'yaml':
      case 'yml':
      case 'dart':
      case 'py':
      case 'cpp':
      case 'c':
      case 'h':
      case 'rs':
      case 'go':
      case 'kt':
      case 'java':
        return size <= 2 * 1024 * 1024 ? 'text' : 'none';
      case 'mp3':
      case 'wav':
      case 'ogg':
      case 'm4a':
      case 'flac':
        return 'audio';
      case 'mp4':
      case 'm4v':
      case 'webm':
        return 'video';
      case 'pdf':
        return 'pdf';
      default:
        return 'none';
    }
  }

  bool get canPreviewSafely => previewKind != 'none';

  /// Verifies the file still exists on disk and resolves its live byte size.
  /// Returns null if the source file was deleted or moved since sharing started.
  Future<int?> resolveLiveSize() async {
    final lp = localPath;
    if (lp != null && lp.isNotEmpty) {
      final f = File(lp);
      if (!await f.exists()) return null;
      try {
        return await f.length();
      } catch (_) {
        return null;
      }
    }
    final pf = platformFile;
    if (pf != null) {
      try {
        return pf.lengthSync() ?? await pf.length();
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Opens a byte stream directly from the original file (supports byte ranges for disk files).
  Stream<List<int>> openRangeStream([int? start, int? end]) {
    final lp = localPath;
    if (lp != null && lp.isNotEmpty) {
      return File(lp).openRead(start, end);
    }
    final pf = platformFile;
    if (pf != null) {
      if (start == null && end == null) {
        return pf.readAsByteStream();
      }
      // Stream slice for non-path platform files (e.g. Android SAF content URIs)
      return _sliceStream(pf.readAsByteStream(), start ?? 0, end);
    }
    throw const FileSystemException('Source file is no longer accessible');
  }

  static Stream<List<int>> _sliceStream(
    Stream<List<int>> source,
    int start,
    int? end,
  ) async* {
    var offset = 0;
    await for (final chunk in source) {
      final chunkEnd = offset + chunk.length;
      if (end != null && offset >= end) break;
      if (chunkEnd > start) {
        final sliceStart = max(0, start - offset);
        final sliceEnd = end == null ? chunk.length : min(chunk.length, end - offset);
        if (sliceEnd > sliceStart) {
          yield chunk.sublist(sliceStart, sliceEnd);
        }
      }
      offset = chunkEnd;
    }
  }

  static Future<QrShareItem?> fromLocalFile(
    File file, {
    String? baseRoot,
  }) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) return null;
      final name = p.basename(file.path);
      final rel = baseRoot != null
          ? p.relative(file.path, from: baseRoot).replaceAll('\\', '/')
          : name;
      return QrShareItem(
        id: _newItemId(),
        name: name,
        relativePath: rel,
        size: stat.size,
        localPath: file.path,
        initialModified: stat.modified,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<QrShareItem?> fromPlatformFile(PlatformFile pf) async {
    try {
      final len = pf.lengthSync() ?? await pf.length();
      if (len == null) return null;
      DateTime? mod;
      final lp = pf.path;
      if (lp != null && lp.isNotEmpty) {
        try {
          mod = (await File(lp).stat()).modified;
        } catch (_) {}
      }
      return QrShareItem(
        id: _newItemId(),
        name: pf.name,
        relativePath: pf.name,
        size: len,
        localPath: (lp != null && lp.isNotEmpty) ? lp : null,
        platformFile: pf,
        initialModified: mod,
      );
    } catch (_) {
      return null;
    }
  }

  static String _newItemId() {
    final r = Random.secure();
    return List.generate(12, (_) => r.nextInt(16).toRadixString(16)).join();
  }
}

enum ReceiverApprovalState { none, pending, approved, denied, revoked }

/// Connected browser receiver tracked by an active QR share session.
class QrShareReceiver {
  final String sessionId;
  final String ip;
  final String deviceLabel;
  final DateTime connectedAt;
  DateTime lastSeenAt;
  bool pinVerified;
  ReceiverApprovalState approvalState;
  int downloadsCount;

  QrShareReceiver({
    required this.sessionId,
    required this.ip,
    required this.deviceLabel,
    required this.connectedAt,
    DateTime? lastSeenAt,
    this.pinVerified = false,
    this.approvalState = ReceiverApprovalState.none,
    this.downloadsCount = 0,
  }) : lastSeenAt = lastSeenAt ?? connectedAt;

  static String parseDeviceLabel(String? userAgent) {
    final ua = (userAgent ?? '').toLowerCase();
    final os = ua.contains('iphone')
        ? 'iPhone'
        : ua.contains('ipad')
            ? 'iPad'
            : ua.contains('android')
                ? 'Android'
                : ua.contains('windows')
                    ? 'Windows'
                    : ua.contains('macintosh') || ua.contains('mac os')
                        ? 'macOS'
                        : ua.contains('linux')
                            ? 'Linux'
                            : 'Browser';
    final browser = ua.contains('edg/')
        ? 'Edge'
        : ua.contains('firefox')
            ? 'Firefox'
            : ua.contains('opr/') || ua.contains('opera')
                ? 'Opera'
                : ua.contains('chrome') || ua.contains('crios')
                    ? 'Chrome'
                    : ua.contains('safari')
                        ? 'Safari'
                        : '';
    return browser.isEmpty ? os : '$os · $browser';
  }
}

/// Real-time incoming approval request from a QR browser receiver.
class QrPendingApproval {
  final String id;
  final String receiverSessionId;
  final String receiverIp;
  final String receiverDevice;
  final String summary;
  final DateTime createdAt;
  final Completer<bool> decision = Completer<bool>();

  QrPendingApproval({
    required this.id,
    required this.receiverSessionId,
    required this.receiverIp,
    required this.receiverDevice,
    required this.summary,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}

/// Constant-time string comparison to avoid timing side-channels on PIN validation.
bool constantTimeEquals(String a, String b) {
  final aUnits = a.codeUnits;
  final bUnits = b.codeUnits;
  var diff = aUnits.length ^ bUnits.length;
  final maxLen = max(aUnits.length, bUnits.length);
  for (var i = 0; i < maxLen; i++) {
    final ca = i < aUnits.length ? aUnits[i] : 0;
    final cb = i < bUnits.length ? bUnits[i] : 0;
    diff |= ca ^ cb;
  }
  return diff == 0;
}

/// Generates a cryptographically secure 128-bit hex token (32 hex chars).
String generateSecureToken([int hexLength = 32]) {
  final rnd = Random.secure();
  return List.generate(hexLength, (_) => rnd.nextInt(16).toRadixString(16)).join();
}

/// Generates a cryptographically secure 6-digit numeric PIN.
String generateSecurePin([int digits = 6]) {
  final rnd = Random.secure();
  return List.generate(digits, (_) => rnd.nextInt(10).toString()).join();
}
