import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

enum ScanResult { clean, rejected, unavailable }

Future<ScanResult> scanWithDefender(File file) async {
  if (!Platform.isWindows) return ScanResult.unavailable;
  final roots = [
    p.join(
      Platform.environment['ProgramData'] ?? r'C:\ProgramData',
      'Microsoft',
      'Windows Defender',
      'Platform',
      'CurrentVersion',
      'MpCmdRun.exe',
    ),
    p.join(
      Platform.environment['ProgramFiles'] ?? r'C:\Program Files',
      'Windows Defender',
      'MpCmdRun.exe',
    ),
  ];
  try {
    for (final executable in roots) {
      if (!await File(executable).exists()) continue;
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return ScanResult.rejected;
      }
      final before = await file.stat();
      final process = await Process.start(executable, [
        '-Scan',
        '-ScanType',
        '3',
        '-File',
        file.absolute.path,
        '-DisableRemediation',
      ], runInShell: false);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      final code = await process.exitCode.timeout(
        const Duration(minutes: 2),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
      if (code == 0) {
        final after = await file.stat();
        if (after.type == FileSystemEntityType.file &&
            before.size == after.size &&
            before.modified == after.modified &&
            await FileSystemEntity.type(file.path, followLinks: false) ==
                FileSystemEntityType.file) {
          return ScanResult.clean;
        }
        return ScanResult.unavailable;
      }
      return code == 2 ? ScanResult.rejected : ScanResult.unavailable;
    }
  } on FileSystemException {
    return ScanResult.unavailable;
  } on ProcessException {
    return ScanResult.unavailable;
  }
  return ScanResult.unavailable;
}

String get scannerName => Platform.isLinux ? 'ClamAV' : 'Microsoft Defender';

Future<ScanResult> scanIncomingFile(File file) =>
    Platform.isLinux ? scanWithClamAV(file) : scanWithDefender(file);

/// Only a completed, clean scan of a regular file permits publication.
Future<ScanResult> scanWithClamAV(File file) async {
  const executable = '/usr/bin/clamscan';
  try {
    if (!await File(executable).exists()) return ScanResult.unavailable;
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return ScanResult.rejected;
    }
    final before = await file.stat();
    final process = await Process.start(executable, [
      '--no-summary',
      '--infected',
      '--alert-exceeds-max=yes',
      '--follow-file-symlinks=0',
      file.absolute.path,
    ], runInShell: false);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final code = await process.exitCode.timeout(
      const Duration(minutes: 2),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    if (code == 1) return ScanResult.rejected;
    final after = await file.stat();
    if (code != 0 ||
        after.type != FileSystemEntityType.file ||
        before.size != after.size ||
        before.changed != after.changed) {
      return ScanResult.unavailable;
    }
    return ScanResult.clean;
  } on IOException {
    return ScanResult.unavailable;
  }
}
