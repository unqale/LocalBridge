import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Unified cross-platform integration bridge for Windows, Android, and
/// future Linux/macOS/iOS runners.
class PlatformBridge {
  static const MethodChannel windowChannel = MethodChannel('localbridge/window');
  static const MethodChannel androidChannel = MethodChannel('localbridge/android');

  static bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  /// Acquires/releases Android `WifiManager.MulticastLock` so UDP discovery
  /// packets are not dropped by OEM Wi-Fi power-saving drivers.
  static Future<void> setAndroidMulticastLock(bool enabled) async {
    if (!Platform.isAndroid || _isTest) return;
    try {
      await androidChannel.invokeMethod<void>('setMulticastLock', enabled);
    } catch (_) {}
  }

  /// Starts/stops the Android foreground notification service during active
  /// file transfers or live QR sessions so Android does not suspend I/O.
  static Future<void> setAndroidForegroundService({
    required bool active,
    String title = 'LocalBridge',
    String text = 'Transfer active',
  }) async {
    if (!Platform.isAndroid || _isTest) return;
    try {
      await androidChannel.invokeMethod<void>('setForegroundTransfer', {
        'active': active,
        'title': title,
        'text': text,
      });
    } catch (_) {}
  }

  /// Keeps the Android display awake while a file transfer or QR session is active.
  static Future<void> setAndroidKeepScreenOn(bool enabled) async {
    if (!Platform.isAndroid || _isTest) return;
    try {
      await androidChannel.invokeMethod<void>('setKeepScreenOn', enabled);
    } catch (_) {}
  }

  /// Copies a received file into Android public `Downloads/LocalBridge` via
  /// MediaStore on API 29+ so files are visible in Gallery/Files and survive uninstall.
  /// Returns the public path/label if exported, or `null` on failure/other platforms.
  static Future<String?> exportToAndroidDownloads({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/octet-stream',
  }) async {
    if (!Platform.isAndroid || _isTest) return null;
    try {
      return await androidChannel.invokeMethod<String>('saveToDownloads', {
        'sourcePath': sourcePath,
        'fileName': fileName,
        'mimeType': mimeType,
      });
    } catch (_) {
      return null;
    }
  }

  /// Retrieves any files shared into LocalBridge via Android Share Sheet (`ACTION_SEND`).
  static Future<List<String>> consumeAndroidSharedFiles() async {
    if (!Platform.isAndroid || _isTest) return const [];
    try {
      final list = await androidChannel.invokeListMethod<String>('getInitialSharedFiles');
      return list ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// Reveals [filePath] in the OS file manager safely across platforms.
  ///
  /// Fixes Windows Explorer `/select,` argument handling for `/` and `,` paths
  /// and opens Android's Downloads view instead of failing silently.
  static Future<bool> revealFile(String filePath) async {
    if (filePath.trim().isEmpty) return false;
    final f = File(filePath);
    if (!await f.exists()) return false;
    try {
      if (Platform.isWindows) {
        final nativePath = p.normalize(f.path).replaceAll('/', '\\');
        // Passing `/select,` and the path cleanly handles commas and spaces safely.
        await Process.run('explorer.exe', ['/select,', nativePath]);
        return true;
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', f.path]);
        return true;
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [f.parent.path]);
        return true;
      } else if (Platform.isAndroid) {
        if (_isTest) return false;
        final ok = await androidChannel.invokeMethod<bool>('openDownloadsFolder');
        return ok ?? false;
      }
    } catch (_) {}
    return false;
  }

  /// Atomically replaces [target] with [tempFile], handling Windows' refusal
  /// to overwrite an existing destination via `File.rename()`.
  static Future<void> replaceFileAtomically(File tempFile, File target) async {
    if (Platform.isWindows && await target.exists()) {
      final backup = File('${target.path}.lbbak');
      try {
        if (await backup.exists()) await backup.delete();
        await target.rename(backup.path);
        try {
          await tempFile.rename(target.path);
          try {
            await backup.delete();
          } catch (_) {}
          return;
        } catch (_) {
          // Roll back original file if final rename failed.
          if (await backup.exists() && !await target.exists()) {
            try {
              await backup.rename(target.path);
            } catch (_) {}
          }
          rethrow;
        }
      } catch (_) {
        // Fallback if backup rename failed: delete then rename directly.
        if (await target.exists()) await target.delete();
      }
    }
    await tempFile.rename(target.path);
  }
}
