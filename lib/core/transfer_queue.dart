import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/transfer_models.dart';
import 'platform_bridge.dart';

/// Current LocalBridge wire protocol version (backward compatible with v1..v3).
const int kLocalBridgeProtocolVersion = 3;
const int kLocalBridgeMinProtocolVersion = 1;

/// Current persisted settings schema version for smooth migrations from v3.0.x.
const int kLocalBridgeSettingsVersion = 3;

/// Complete 13-state transfer lifecycle model for transparent queue & inspector tracking.
enum TransferLifecycleState {
  preparing,
  waitingForReceiver,
  waitingForApproval,
  queued,
  transferring,
  paused,
  interrupted,
  reconnecting,
  recovering,
  verifying,
  completed,
  failed,
  cancelled,
}

/// File collision resolution policy when a file with the same name exists.
enum TransferConflictPolicy { rename, overwrite, skip }

/// Optional post-transfer action upon job completion.
enum TransferPostAction { none, notifyOnly, openFolder }

/// Structured chronological event entry displayed in the Transfer Inspector.
class TransferEvent {
  final DateTime timestamp;
  final String level; // info | success | warning | error
  final String message;

  const TransferEvent({
    required this.timestamp,
    required this.level,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'ts': timestamp.toIso8601String(),
        'level': level,
        'msg': message,
      };

  static TransferEvent fromJson(Map<String, dynamic> json) => TransferEvent(
        timestamp: DateTime.tryParse(json['ts'] as String? ?? '') ?? DateTime.now(),
        level: (json['level'] as String? ?? 'info'),
        message: (json['msg'] as String? ?? ''),
      );
}

/// Per-file tracking record inside a [TransferJob].
class TransferFileRecord {
  final String id;
  final String name;
  final String? localPath;
  final int totalBytes;
  int transferredBytes;
  int resumedFromBytes;
  String? sha256Hex;
  bool digestConfirmed;
  int? sourceModifiedMs;
  TransferLifecycleState status;
  String? errorReason;
  int retryCount;

  TransferFileRecord({
    required this.id,
    required this.name,
    this.localPath,
    required this.totalBytes,
    this.transferredBytes = 0,
    this.resumedFromBytes = 0,
    this.sha256Hex,
    this.digestConfirmed = false,
    this.sourceModifiedMs,
    this.status = TransferLifecycleState.queued,
    this.errorReason,
    this.retryCount = 0,
  });

  double get progress =>
      totalBytes > 0 ? (transferredBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  bool get isCompleted => status == TransferLifecycleState.completed;

  bool get isRecoverable =>
      !isCompleted && localPath != null && localPath!.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'localPath': localPath,
        'totalBytes': totalBytes,
        'transferredBytes': transferredBytes,
        'resumedFromBytes': resumedFromBytes,
        'sha256Hex': sha256Hex,
        'digestConfirmed': digestConfirmed,
        'sourceModifiedMs': sourceModifiedMs,
        'status': status.name,
        'errorReason': errorReason,
        'retryCount': retryCount,
      };

  static TransferFileRecord fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'queued';
    final status = TransferLifecycleState.values.firstWhere(
      (e) => e.name == statusName,
      orElse: () => TransferLifecycleState.queued,
    );
    return TransferFileRecord(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'file',
      localPath: json['localPath'] as String?,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      transferredBytes: (json['transferredBytes'] as num?)?.toInt() ?? 0,
      resumedFromBytes: (json['resumedFromBytes'] as num?)?.toInt() ?? 0,
      sha256Hex: json['sha256Hex'] as String?,
      digestConfirmed: json['digestConfirmed'] == true,
      sourceModifiedMs: (json['sourceModifiedMs'] as num?)?.toInt(),
      status: status,
      errorReason: json['errorReason'] as String?,
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Validation report produced before recovering an interrupted or failed job.
class SourceValidationReport {
  final List<String> missingFiles;
  final List<String> modifiedFiles;
  final List<String> validFiles;

  const SourceValidationReport({
    required this.missingFiles,
    required this.modifiedFiles,
    required this.validFiles,
  });

  bool get hasIssues => missingFiles.isNotEmpty || modifiedFiles.isNotEmpty;
  bool get canResumeAll => !hasIssues && validFiles.isNotEmpty;
  bool get hasAnyValid => validFiles.isNotEmpty;
}

/// Persistent transfer job supporting queue ordering, crash recovery,
/// selective failed-file retry, and rich Transfer Inspector telemetry.
class TransferJob {
  final String id;
  final TransferDirection direction;
  final String peerAlias;
  final String peerIp;
  final int peerPort;
  final String peerDeskId;
  final String peerCertFingerprint;
  final bool encrypted;
  final int protocolVersion;
  final TransferConflictPolicy conflictPolicy;
  final TransferPostAction postAction;
  final DateTime createdAt;
  DateTime? startedAt;
  DateTime updatedAt;
  DateTime? completedAt;
  int priority;
  TransferLifecycleState state;
  String? errorCode;
  String? errorMessage;
  double liveSpeedBytesPerSec;
  final List<TransferFileRecord> files;
  final List<TransferEvent> events;

  TransferJob({
    required this.id,
    required this.direction,
    required this.peerAlias,
    required this.peerIp,
    required this.peerPort,
    this.peerDeskId = '',
    this.peerCertFingerprint = '',
    this.encrypted = false,
    this.protocolVersion = kLocalBridgeProtocolVersion,
    this.conflictPolicy = TransferConflictPolicy.rename,
    this.postAction = TransferPostAction.notifyOnly,
    DateTime? createdAt,
    this.startedAt,
    DateTime? updatedAt,
    this.completedAt,
    this.priority = 0,
    this.state = TransferLifecycleState.queued,
    this.errorCode,
    this.errorMessage,
    this.liveSpeedBytesPerSec = 0,
    required this.files,
    List<TransferEvent>? events,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        events = events ?? <TransferEvent>[];

  int get totalBytes => files.fold<int>(0, (s, f) => s + f.totalBytes);

  int get transferredBytes =>
      files.fold<int>(0, (s, f) => s + f.transferredBytes.clamp(0, f.totalBytes));

  double get progress =>
      totalBytes > 0 ? (transferredBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  int get percent => (progress * 100).round().clamp(0, 100);

  int get completedFileCount =>
      files.where((f) => f.status == TransferLifecycleState.completed).length;

  int get failedFileCount =>
      files.where((f) => f.status == TransferLifecycleState.failed).length;

  int get remainingFileCount => files.length - completedFileCount;

  int get totalRetries => files.fold<int>(0, (s, f) => s + f.retryCount);

  bool get sha256Verified =>
      files.isNotEmpty &&
      files.every((f) => f.isCompleted && f.digestConfirmed);

  Duration get elapsed {
    final start = startedAt ?? createdAt;
    final end = completedAt ?? (isTerminal ? updatedAt : DateTime.now());
    final diff = end.difference(start);
    return diff.isNegative ? Duration.zero : diff;
  }

  double get averageSpeedBytesPerSec {
    final ms = elapsed.inMilliseconds;
    if (ms < 200 || transferredBytes <= 0) return liveSpeedBytesPerSec;
    return transferredBytes / (ms / 1000.0);
  }

  Duration? get eta {
    final speed = liveSpeedBytesPerSec > 1 ? liveSpeedBytesPerSec : averageSpeedBytesPerSec;
    if (!isActive || speed <= 1 || totalBytes <= transferredBytes) return null;
    final secs = ((totalBytes - transferredBytes) / speed).ceil();
    if (secs > 86400 * 7) return null;
    return Duration(seconds: secs);
  }

  bool get isActive =>
      state == TransferLifecycleState.preparing ||
      state == TransferLifecycleState.waitingForReceiver ||
      state == TransferLifecycleState.waitingForApproval ||
      state == TransferLifecycleState.transferring ||
      state == TransferLifecycleState.reconnecting ||
      state == TransferLifecycleState.recovering ||
      state == TransferLifecycleState.verifying;

  bool get isTerminal =>
      state == TransferLifecycleState.completed ||
      state == TransferLifecycleState.failed ||
      state == TransferLifecycleState.cancelled;

  bool get canRecover =>
      direction == TransferDirection.send &&
      (state == TransferLifecycleState.interrupted ||
          state == TransferLifecycleState.paused ||
          state == TransferLifecycleState.failed) &&
      files.any((f) => f.isRecoverable);

  bool get canRetryFailed =>
      direction == TransferDirection.send &&
      files.any((f) =>
          (f.status == TransferLifecycleState.failed ||
              f.status == TransferLifecycleState.interrupted) &&
          f.isRecoverable);

  void addEvent(String message, {String level = 'info'}) {
    events.add(TransferEvent(
      timestamp: DateTime.now(),
      level: level,
      message: message,
    ));
    if (events.length > 60) {
      events.removeRange(0, events.length - 60);
    }
    updatedAt = DateTime.now();
  }

  /// Validates remaining source files on disk before resuming an interrupted transfer.
  Future<SourceValidationReport> validateSources() async {
    final missing = <String>[];
    final modified = <String>[];
    final valid = <String>[];

    for (final rec in files) {
      if (rec.isCompleted) continue;
      final lp = rec.localPath;
      if (lp == null || lp.trim().isEmpty) {
        missing.add(rec.name);
        continue;
      }
      final file = File(lp);
      if (!await file.exists()) {
        missing.add(rec.name);
        continue;
      }
      try {
        final stat = await file.stat();
        final sizeChanged = stat.size != rec.totalBytes;
        final mtimeChanged = rec.sourceModifiedMs != null &&
            (stat.modified.millisecondsSinceEpoch - rec.sourceModifiedMs!).abs() > 2000;
        if (sizeChanged || mtimeChanged) {
          modified.add(rec.name);
        } else {
          valid.add(rec.name);
        }
      } catch (_) {
        missing.add(rec.name);
      }
    }

    return SourceValidationReport(
      missingFiles: missing,
      modifiedFiles: modified,
      validFiles: valid,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'direction': direction.name,
        'peerAlias': peerAlias,
        'peerIp': peerIp,
        'peerPort': peerPort,
        'peerDeskId': peerDeskId,
        'peerCertFingerprint': peerCertFingerprint,
        'encrypted': encrypted,
        'protocolVersion': protocolVersion,
        'conflictPolicy': conflictPolicy.name,
        'postAction': postAction.name,
        'createdAt': createdAt.toIso8601String(),
        'startedAt': startedAt?.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'priority': priority,
        'state': state.name,
        'errorCode': errorCode,
        'errorMessage': errorMessage,
        'files': files.map((f) => f.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
      };

  static TransferJob fromJson(Map<String, dynamic> json) {
    final dirName = json['direction'] as String? ?? 'send';
    final stateName = json['state'] as String? ?? 'interrupted';
    final conflictName = json['conflictPolicy'] as String? ?? 'rename';
    final postName = json['postAction'] as String? ?? 'notifyOnly';

    return TransferJob(
      id: json['id'] as String? ?? '',
      direction: TransferDirection.values.firstWhere(
        (e) => e.name == dirName,
        orElse: () => TransferDirection.send,
      ),
      peerAlias: json['peerAlias'] as String? ?? 'Peer',
      peerIp: json['peerIp'] as String? ?? '',
      peerPort: (json['peerPort'] as num?)?.toInt() ?? 53317,
      peerDeskId: json['peerDeskId'] as String? ?? '',
      peerCertFingerprint: json['peerCertFingerprint'] as String? ?? '',
      encrypted: json['encrypted'] == true,
      protocolVersion: (json['protocolVersion'] as num?)?.toInt() ?? 1,
      conflictPolicy: TransferConflictPolicy.values.firstWhere(
        (e) => e.name == conflictName,
        orElse: () => TransferConflictPolicy.rename,
      ),
      postAction: TransferPostAction.values.firstWhere(
        (e) => e.name == postName,
        orElse: () => TransferPostAction.notifyOnly,
      ),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      startedAt: json['startedAt'] != null
          ? DateTime.tryParse(json['startedAt'] as String)
          : null,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      completedAt: json['completedAt'] != null
          ? DateTime.tryParse(json['completedAt'] as String)
          : null,
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      state: TransferLifecycleState.values.firstWhere(
        (e) => e.name == stateName,
        orElse: () => TransferLifecycleState.interrupted,
      ),
      errorCode: json['errorCode'] as String?,
      errorMessage: json['errorMessage'] as String?,
      files: ((json['files'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => TransferFileRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      events: ((json['events'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => TransferEvent.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}

/// Persistent transfer queue manager with crash recovery, prioritization,
/// selective retry, and atomic JSON serialization.
class TransferQueueStore extends ChangeNotifier {
  final String? storagePath;
  final List<TransferJob> _jobs = <TransferJob>[];
  int maxConcurrentTransfers;
  int bandwidthLimitKBps; // 0 = unlimited
  bool _loaded = false;
  bool _disposed = false;
  Timer? _saveDebounce;
  Future<void> _writeChain = Future<void>.value();

  TransferQueueStore({
    this.storagePath,
    this.maxConcurrentTransfers = 2,
    this.bandwidthLimitKBps = 0,
  });

  List<TransferJob> get jobs => List<TransferJob>.unmodifiable(_jobs);

  List<TransferJob> get activeJobs =>
      _jobs.where((j) => j.isActive || j.state == TransferLifecycleState.paused).toList();

  List<TransferJob> get queuedJobs =>
      _jobs.where((j) => j.state == TransferLifecycleState.queued).toList();

  List<TransferJob> get interruptedJobs =>
      _jobs.where((j) => j.state == TransferLifecycleState.interrupted).toList();

  List<TransferJob> get completedJobs =>
      _jobs.where((j) => j.isTerminal).toList();

  bool get hasInterrupted => interruptedJobs.isNotEmpty;

  TransferJob? byId(String id) {
    for (final j in _jobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  /// Loads persisted jobs and converts any mid-flight jobs from a prior crash
  /// or unexpected shutdown into `interrupted` so the user can recover them.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final sp = storagePath;
    if (sp == null || sp.isEmpty) return;
    final file = File(sp);
    if (!await file.exists()) return;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final list = decoded['jobs'];
      if (list is! List) return;
      _jobs.clear();
      var recoveredAny = false;
      for (final item in list) {
        if (item is! Map) continue;
        final job = TransferJob.fromJson(Map<String, dynamic>.from(item));
        if (job.isActive || job.state == TransferLifecycleState.paused) {
          job.state = TransferLifecycleState.interrupted;
          job.errorCode = 'UNEXPECTED_SHUTDOWN';
          job.errorMessage =
              'Transfer interrupted by an unexpected close — ready to resume from last verified byte offset.';
          for (final f in job.files) {
            if (!f.isCompleted &&
                f.status != TransferLifecycleState.failed &&
                f.status != TransferLifecycleState.cancelled) {
              f.status = TransferLifecycleState.interrupted;
            }
          }
          job.addEvent(
            'Session interrupted unexpectedly — verified byte offset preserved for recovery.',
            level: 'warning',
          );
          recoveredAny = true;
        }
        _jobs.add(job);
      }
      if (recoveredAny) {
        await saveNow();
      }
      notifyListeners();
    } catch (_) {
      // Corrupt queue file never blocks startup.
    }
  }

  void addJob(TransferJob job) {
    _jobs.insert(0, job);
    if (_jobs.length > 100) {
      // Prune oldest terminal jobs first.
      for (var i = _jobs.length - 1; i >= 0 && _jobs.length > 100; i--) {
        if (_jobs[i].isTerminal) {
          _jobs.removeAt(i);
        }
      }
    }
    notifyListeners();
    _scheduleSave();
  }

  void updateJob(TransferJob job, {bool immediateSave = false}) {
    if (_disposed) return;
    job.updatedAt = DateTime.now();
    notifyListeners();
    if (immediateSave) {
      unawaited(saveNow());
    } else {
      _scheduleSave();
    }
  }

  /// Moves a queued or interrupted job higher in execution order.
  bool moveUp(String jobId) {
    final idx = _jobs.indexWhere((j) => j.id == jobId);
    if (idx <= 0) return false;
    final item = _jobs.removeAt(idx);
    _jobs.insert(idx - 1, item);
    item.priority += 1;
    notifyListeners();
    _scheduleSave();
    return true;
  }

  /// Moves a queued or interrupted job lower in execution order.
  bool moveDown(String jobId) {
    final idx = _jobs.indexWhere((j) => j.id == jobId);
    if (idx < 0 || idx >= _jobs.length - 1) return false;
    final item = _jobs.removeAt(idx);
    _jobs.insert(idx + 1, item);
    item.priority = math.max(0, item.priority - 1);
    notifyListeners();
    _scheduleSave();
    return true;
  }

  /// Resets only failed/interrupted files in [jobId] so completed files are skipped.
  bool prepareSelectiveRetry(String jobId) {
    final job = byId(jobId);
    if (job == null) return false;
    var count = 0;
    for (final f in job.files) {
      if (!f.isCompleted) {
        f.status = TransferLifecycleState.queued;
        f.errorReason = null;
        f.retryCount += 1;
        count++;
      }
    }
    if (count == 0) return false;
    job.state = TransferLifecycleState.recovering;
    job.errorCode = null;
    job.errorMessage = null;
    job.completedAt = null;
    job.addEvent('Queued $count remaining file(s) for recovery.', level: 'info');
    notifyListeners();
    unawaited(saveNow());
    return true;
  }

  void removeJob(String jobId) {
    _jobs.removeWhere((j) => j.id == jobId);
    notifyListeners();
    _scheduleSave();
  }

  void clearCompleted() {
    _jobs.removeWhere((j) => j.isTerminal);
    notifyListeners();
    _scheduleSave();
  }

  void setLimits({int? maxConcurrent, int? bandwidthKBps}) {
    if (maxConcurrent != null) {
      maxConcurrentTransfers = maxConcurrent.clamp(1, 4);
    }
    if (bandwidthKBps != null) {
      bandwidthLimitKBps = math.max(0, bandwidthKBps);
    }
    notifyListeners();
  }

  void _scheduleSave() {
    if (_disposed || storagePath == null || storagePath!.isEmpty) return;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!_disposed) unawaited(saveNow());
    });
  }

  Future<void> saveNow() {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    final sp = storagePath;
    if (_disposed || sp == null || sp.isEmpty) return Future<void>.value();
    final payload = jsonEncode({
      'version': 1,
      'savedAt': DateTime.now().toIso8601String(),
      'jobs': _jobs.map((j) => j.toJson()).toList(),
    });
    _writeChain = _writeChain.then((_) async {
      try {
        final f = File(sp);
        await f.parent.create(recursive: true);
        final tmp = File('$sp.${DateTime.now().microsecondsSinceEpoch}.tmp');
        await tmp.writeAsString(payload, flush: true);
        await PlatformBridge.replaceFileAtomically(tmp, f);
      } catch (_) {}
    });
    return _writeChain;
  }

  @override
  void dispose() {
    if (_saveDebounce?.isActive == true) unawaited(saveNow());
    _disposed = true;
    _saveDebounce?.cancel();
    super.dispose();
  }
}

/// Real asynchronous token-bucket bandwidth pacer for streaming file transfers.
/// Zero overhead when [bytesPerSecondProvider] returns <= 0 (unlimited).
class BandwidthLimiter {
  final int Function() bytesPerSecondProvider;
  double _tokens = 0;
  DateTime _lastRefill = DateTime.now();

  BandwidthLimiter(this.bytesPerSecondProvider);

  Future<void> throttle(int chunkBytes) async {
    final limit = bytesPerSecondProvider();
    if (limit <= 0 || chunkBytes <= 0) return;
    final now = DateTime.now();
    final elapsedSec = now.difference(_lastRefill).inMicroseconds / 1e6;
    _lastRefill = now;
    final maxBurst = math.max(limit.toDouble(), chunkBytes.toDouble());
    _tokens = math.min(maxBurst, _tokens + elapsedSec * limit);
    _tokens -= chunkBytes;
    if (_tokens < 0) {
      final waitMs = ((-_tokens) / limit * 1000.0).ceil();
      if (waitMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: math.min(waitMs, 1000)));
      }
      _lastRefill = DateTime.now();
      _tokens = 0;
    }
  }
}

/// Persistent receiver-side index for `.lbpart` partial upload files so a receiver
/// crash or restart still resumes large transfers from the exact verified disk offset.
class PersistedPartialEntry {
  final String key;
  final String partPath;
  final int totalSize;
  final DateTime updatedAt;

  const PersistedPartialEntry({
    required this.key,
    required this.partPath,
    required this.totalSize,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'key': key,
        'partPath': partPath,
        'totalSize': totalSize,
        'updatedAt': updatedAt.toIso8601String(),
      };

  static PersistedPartialEntry? fromJson(Map<String, dynamic> json) {
    final key = json['key'] as String? ?? '';
    final path = json['partPath'] as String? ?? '';
    final total = (json['totalSize'] as num?)?.toInt() ?? 0;
    if (key.isEmpty || path.isEmpty || total <= 0) return null;
    return PersistedPartialEntry(
      key: key,
      partPath: path,
      totalSize: total,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class ResumablePartialStore {
  final String? storagePath;
  final Map<String, PersistedPartialEntry> _entries = <String, PersistedPartialEntry>{};

  ResumablePartialStore(this.storagePath);

  /// Loads surviving `.lbpart` records and verifies each partial file still exists
  /// within [maxAge] and has a sane size `< totalSize`.
  Future<Map<String, PersistedPartialEntry>> loadValid({
    Duration maxAge = const Duration(days: 7),
  }) async {
    _entries.clear();
    final sp = storagePath;
    if (sp == null || sp.isEmpty) return const {};
    final file = File(sp);
    if (!await file.exists()) return const {};
    var dirty = false;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return const {};
      final list = decoded['partials'];
      if (list is! List) return const {};
      final now = DateTime.now();
      for (final raw in list) {
        if (raw is! Map) continue;
        final entry = PersistedPartialEntry.fromJson(Map<String, dynamic>.from(raw));
        if (entry == null) {
          dirty = true;
          continue;
        }
        final partFile = File(entry.partPath);
        final expired = now.difference(entry.updatedAt) > maxAge;
        if (expired || !await partFile.exists()) {
          dirty = true;
          if (expired && await partFile.exists()) {
            try {
              await partFile.delete();
            } catch (_) {}
          }
          continue;
        }
        final len = await partFile.length();
        if (len <= 0 || len >= entry.totalSize) {
          dirty = true;
          continue;
        }
        _entries[entry.key] = entry;
      }
      if (dirty) {
        await _persist();
      }
    } catch (_) {}
    return Map<String, PersistedPartialEntry>.unmodifiable(_entries);
  }

  Future<void> put(String key, File partFile, int totalSize) async {
    _entries[key] = PersistedPartialEntry(
      key: key,
      partPath: p.normalize(partFile.path),
      totalSize: totalSize,
      updatedAt: DateTime.now(),
    );
    await _persist();
  }

  Future<void> remove(String key) async {
    if (_entries.remove(key) != null) {
      await _persist();
    }
  }

  Future<void> _writes = Future.value();

  Future<void> _persist() {
    final sp = storagePath;
    if (sp == null || sp.isEmpty) return Future.value();
    final payload = jsonEncode({'version': 1, 'partials': _entries.values.map((e) => e.toJson()).toList()});
    return _writes = _writes.then((_) async {
      try {
        final f = File(sp);
        await f.parent.create(recursive:true);
        final tmp = File('$sp.tmp');
        await tmp.writeAsString(payload, flush:true);
        await PlatformBridge.replaceFileAtomically(tmp, f);
      } on FileSystemException {
        // A later checkpoint will retry with the current manifest.
      }
    });
  }
}
