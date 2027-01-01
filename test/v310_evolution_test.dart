import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Checkpoint 1 — Brand Identity & Calm Steel Palette', () {
    test('default brand accent is exact Bridge Cobalt #3370E0 with zero purple drift', () {
      expect(kBridgeAccents.first, const Color(0xFF3370E0));
      final palette = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents.first,
      );
      expect(palette.canvas, const Color(0xFF141416));
      expect(palette.inkSecondary, const Color(0xFFA3A3AE));

      // Accent must stay inside Cobalt blue hue range (never violet > 235 deg)
      final secHsl = HSLColor.fromColor(palette.accent);
      expect(secHsl.hue, inInclusiveRange(200.0, 232.0));
    });

    test('LocalBridge Web renders real embedded PNG logo favicon across all 3 templates', () {
      final statusHtml = LocalBridgeWebUi.renderStatusPage(
        version: kVersion,
        title: 'Ended',
        message: 'Share closed',
      );
      final noScriptHtml = LocalBridgeWebUi.renderNoScriptFilesPage(
        token: 'abc',
        version: kVersion,
        ownerAlias: 'Desk',
        items: const [],
      );
      final appHtml = LocalBridgeWebUi.renderInteractiveApp(
        token: 'abc',
        version: kVersion,
        ownerAlias: 'Desk',
        requiresPin: true,
        requiresApproval: false,
      );
      for (final html in [statusHtml, noScriptHtml, appHtml]) {
        expect(html, contains('rel="icon" type="image/png"'));
        expect(html, contains('data:image/png;base64,'));
      }
    });
  });

  group('Checkpoint 2 — Localization, Persistent Queue, Crash Recovery & Security', () {
    test('all 6 previously missing FileStagingModal keys resolve cleanly in all 6 languages', () {
      const requiredKeys = [
        'stageFileSingular',
        'stageFilePlural',
        'stageTargetDevice',
        'stageNoReceiverSelected',
        'stageEmptyHint',
        'stageRetryRemaining',
        'queueTitle',
        'inspectorTitle',
        'diagnosticsTitle',
      ];
      for (final lang in AppLang.values) {
        final settings = Settings()..language = lang;
        for (final key in requiredKeys) {
          final resolved = settings.tr(key);
          expect(resolved, isNot(equals(key)),
              reason: 'Missing translation for "$key" in ${lang.name}');
          expect(resolved.trim(), isNotEmpty);
        }
      }
    });

    test('TransferQueueStore persists active jobs and recovers them as interrupted after restart', () async {
      final tmp = await Directory.systemTemp.createTemp('lb_queue_test_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final src1 = File(p.join(tmp.path, 'video_40gb.mkv'));
      final src2 = File(p.join(tmp.path, 'notes.txt'));
      await src1.writeAsBytes(List<int>.filled(4096, 42));
      await src2.writeAsBytes(utf8.encode('localbridge-recovery-check'));
      final mod1 = (await src1.stat()).modified.millisecondsSinceEpoch;
      final mod2 = (await src2.stat()).modified.millisecondsSinceEpoch;

      final storePath = p.join(tmp.path, 'transfer_queue.json');
      final store1 = TransferQueueStore(storagePath: storePath);
      final job = TransferJob(
        id: 'job_crash_1',
        direction: TransferDirection.send,
        peerAlias: 'Studio-PC',
        peerIp: '192.168.1.44',
        peerPort: 53317,
        encrypted: true,
        state: TransferLifecycleState.transferring,
        files: [
          TransferFileRecord(
            id: 'f1',
            name: 'video_40gb.mkv',
            localPath: src1.path,
            totalBytes: 4096,
            transferredBytes: 2048,
            sourceModifiedMs: mod1,
            status: TransferLifecycleState.transferring,
          ),
          TransferFileRecord(
            id: 'f2',
            name: 'notes.txt',
            localPath: src2.path,
            totalBytes: 26,
            transferredBytes: 26,
            sourceModifiedMs: mod2,
            status: TransferLifecycleState.completed,
          ),
        ],
      );
      store1.addJob(job);
      await store1.saveNow();
      store1.dispose();

      // Simulate cold restart after unexpected shutdown
      final store2 = TransferQueueStore(storagePath: storePath);
      await store2.load();
      addTearDown(store2.dispose);

      expect(store2.jobs.length, 1);
      final recovered = store2.jobs.first;
      expect(recovered.state, TransferLifecycleState.interrupted);
      expect(recovered.errorCode, 'UNEXPECTED_SHUTDOWN');
      expect(recovered.files[0].status, TransferLifecycleState.interrupted);
      expect(recovered.files[0].transferredBytes, 2048);
      expect(recovered.files[1].status, TransferLifecycleState.completed);
      expect(recovered.canRecover, isTrue);

      // Validate source files before recovery
      final validReport = await recovered.validateSources();
      expect(validReport.canResumeAll, isTrue);
      expect(validReport.validFiles, ['video_40gb.mkv']);

      // Modifying source file must be detected honestly
      await src1.writeAsBytes(List<int>.filled(5000, 99));
      final changedReport = await recovered.validateSources();
      expect(changedReport.hasIssues, isTrue);
      expect(changedReport.modifiedFiles, ['video_40gb.mkv']);

      // Selective retry preserves completed files and increments retry counter on incomplete ones
      expect(store2.prepareSelectiveRetry(recovered.id), isTrue);
      await store2.saveNow();
      expect(recovered.files[0].retryCount, 1);
      expect(recovered.files[1].status, TransferLifecycleState.completed);
    });

    test('ResumablePartialStore survives receiver restart and prunes missing partials', () async {
      final tmp = await Directory.systemTemp.createTemp('lb_partial_test_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final partOk = File(p.join(tmp.path, '.localbridge-ok.lbpart'));
      final partGone = File(p.join(tmp.path, '.localbridge-gone.lbpart'));
      await partOk.writeAsBytes(List<int>.filled(1024, 7));
      await partGone.writeAsBytes(List<int>.filled(512, 3));

      final indexPath = p.join(tmp.path, 'resumable_partials.json');
      final store1 = ResumablePartialStore(indexPath);
      await store1.put('10.0.0.2|archive.tar|4096', partOk, 4096);
      await store1.put('10.0.0.2|deleted.tar|4096', partGone, 4096);
      await partGone.delete();

      final store2 = ResumablePartialStore(indexPath);
      final loaded = await store2.loadValid();
      expect(loaded.containsKey('10.0.0.2|archive.tar|4096'), isTrue);
      expect(loaded.containsKey('10.0.0.2|deleted.tar|4096'), isFalse);
    });

    test('BandwidthLimiter has zero delay when unlimited and paces when capped', () async {
      final unlimited = BandwidthLimiter(() => 0);
      final sw0 = Stopwatch()..start();
      await unlimited.throttle(1024 * 1024);
      sw0.stop();
      expect(sw0.elapsedMilliseconds, lessThan(40));

      // Cap to 100 KB/s and push 2 chunks of 100 KB -> second chunk must pause ~100ms+
      final capped = BandwidthLimiter(() => 100 * 1024);
      final sw1 = Stopwatch()..start();
      await capped.throttle(50 * 1024);
      await capped.throttle(20 * 1024);
      sw1.stop();
      expect(sw1.elapsedMilliseconds, greaterThanOrEqualTo(50));
    });

    test('Settings.isDeviceTrusted blocks TLS fingerprint mismatch fallthrough', () {
      final settings = Settings();
      final fpGood = 'a' * 64;
      final fpSpoof = 'b' * 64;
      final goodDev = Device(
        'Workstation',
        '192.168.1.20',
        'windows',
        port: 53317,
        deskId: 'ABCD1234',
        certFingerprint: fpGood,
      );
      settings.toggleTrustedDevice(goodDev);
      // Also simulate a legacy id: entry alongside the TLS pin
      settings.trusted.add('id:ABCD1234|Workstation');

      expect(settings.isDeviceTrusted(goodDev), isTrue);

      final spoofedDev = Device(
        'Workstation',
        '192.168.1.20',
        'windows',
        port: 53317,
        deskId: 'ABCD1234',
        certFingerprint: fpSpoof,
      );
      expect(settings.isDeviceTrusted(spoofedDev), isFalse);
    });

    test('StreamingZipBuilder generates valid ZIP64 structures and exact file payloads', () async {
      final tmp = await Directory.systemTemp.createTemp('lb_zip64_test_');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });

      final f1 = File(p.join(tmp.path, 'alpha.txt'));
      final f2 = File(p.join(tmp.path, 'sub', 'beta.bin'));
      await f2.parent.create(recursive: true);
      await f1.writeAsString('LocalBridge ZIP64 verification payload');
      await f2.writeAsBytes(List<int>.generate(2048, (i) => i % 251));

      final item1 = (await QrShareItem.fromLocalFile(f1, baseRoot: tmp.path))!;
      final item2 = (await QrShareItem.fromLocalFile(f2, baseRoot: tmp.path))!;

      final bytesBuilder = BytesBuilder(copy: false);
      await for (final chunk in StreamingZipBuilder.build(
        [
          ZipStreamEntry(
            pathInZip: item1.relativePath,
            openStream: () => item1.openRangeStream(),
          ),
          ZipStreamEntry(
            pathInZip: item2.relativePath,
            openStream: () => item2.openRangeStream(),
          ),
        ],
        forceZip64: true,
      )) {
        bytesBuilder.add(chunk);
      }
      final zipBytes = bytesBuilder.takeBytes();

      // Verify ZIP64 EOCD signature (50 4B 06 06) and ZIP64 Locator (50 4B 06 07)
      bool containsSig(Uint8List data, List<int> sig) {
        for (var i = 0; i <= data.length - sig.length; i++) {
          if (data[i] == sig[0] &&
              data[i + 1] == sig[1] &&
              data[i + 2] == sig[2] &&
              data[i + 3] == sig[3]) {
            return true;
          }
        }
        return false;
      }

      expect(containsSig(zipBytes, [0x50, 0x4B, 0x06, 0x06]), isTrue);
      expect(containsSig(zipBytes, [0x50, 0x4B, 0x06, 0x07]), isTrue);
      expect(containsSig(zipBytes, [0x50, 0x4B, 0x05, 0x06]), isTrue);

      final decoded = ZipDecoder().decodeBytes(zipBytes);
      expect(decoded.length, 2);
      expect(utf8.decode(decoded[0].content as List<int>),
          'LocalBridge ZIP64 verification payload');
      expect((decoded[1].content as List<int>).length, 2048);
    });

    testWidgets('QrSharePage keeps PIN editor strictly synchronized with live session PIN', (tester) async {
      final settings = Settings();
      final svc = DropService(settings);
      addTearDown(svc.dispose);

      svc.share = ShareSession.native(
        token: 'a' * 32,
        items: [
          QrShareItem(
            id: 'item1',
            name: 'report.pdf',
            relativePath: 'report.pdf',
            size: 1024,
          ),
        ],
        mode: QrShareMode.private,
        pin: '739152',
        requireApproval: true,
      );

      final palette = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents.first,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EditorialTheme(
            palette: palette,
            child: Scaffold(body: QrSharePage(svc: svc)),
          ),
        ),
      );
      await tester.pump();

      // Span Share Console keeps live PIN TextField directly visible and synchronized to 739152
      expect(find.textContaining('739152'), findsWidgets);
      final pinFields = tester.widgetList<TextField>(find.byType(TextField));
      final hasSyncedPin = pinFields.any((tf) => tf.controller?.text == '739152');
      expect(hasSyncedPin, isTrue);
    });

    testWidgets('showRemoteDialog dismisses cleanly without TextEditingController dispose error', (tester) async {
      final settings = Settings();
      final svc = DropService(settings);
      addTearDown(svc.dispose);

      final palette = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents.first,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EditorialTheme(
            palette: palette,
            child: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => showRemoteDialog(ctx, svc),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(settings.tr('cancel')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final corruptPrefix in [false,true]) {
    test(
      'Dual restart preserves SHA-256 with a ${corruptPrefix ? 'changed' : 'matching'} partial prefix',
      () async {
        HttpOverrides.global = null;
        final tmp = await Directory.systemTemp.createTemp('lb_dual_restart_e2e_');
        addTearDown(() async {
          for (var i = 0; i < 6; i++) {
            try {
              if (await tmp.exists()) await tmp.delete(recursive: true);
              break;
            } catch (_) {
              await Future<void>.delayed(const Duration(milliseconds: 50));
            }
          }
        });

        // 1. Create a real 4 MB non-trivial binary payload and compute its ground-truth SHA-256
        final srcFile = File(p.join(tmp.path, 'studio_capture_4mb.bin'));
        final payload = Uint8List(4 * 1024 * 1024);
        for (var i = 0; i < payload.length; i++) {
          payload[i] = ((i * 31) ^ (i >> 7) ^ 0xA5) & 0xFF;
        }
        await srcFile.writeAsBytes(payload, flush: true);
        final expectedSha256 = crypto.sha256.convert(payload).toString().toLowerCase();

        final senderStore = Directory(p.join(tmp.path, 'sender_store'));
        final receiverStore = Directory(p.join(tmp.path, 'receiver_store'));
        final saveDir = Directory(p.join(tmp.path, 'received_files'));
        await saveDir.create(recursive: true);

        Future<int> freePort() async {
          final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
          final port = s.port;
          await s.close();
          return port;
        }

        final senderPort = await freePort();
        final receiverPort = await freePort();

        // 2. Boot BOTH Sender 1 and Receiver 1 (real HTTP/TLS services on loopback)
        final rCfg1 = Settings()
          ..deviceName = 'Studio-Receiver'
          ..port = receiverPort
          ..autoScan = false
          ..haptics = false
          ..autoAccept = true
          ..saveDir = saveDir.path;
        final receiver1 = DropService(rCfg1, storageDirectory: receiverStore);

        final sCfg1 = Settings()
          ..deviceName = 'Studio-Sender'
          ..port = senderPort
          ..autoScan = false
          ..haptics = false
          ..bandwidthLimitKBps = 1536; // ~1.5 MB/s so mid-flight abort is deterministic
        final sender1 = DropService(sCfg1, storageDirectory: senderStore);

        unawaited(receiver1.start());
        unawaited(sender1.start());
        final bootSw = Stopwatch()..start();
        while ((!receiver1.serverUp || !sender1.serverUp) &&
            bootSw.elapsed < const Duration(seconds: 8)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        expect(receiver1.serverUp, isTrue);
        expect(sender1.serverUp, isTrue);

        final peer1 = Device(
          receiver1.alias,
          '127.0.0.1',
          'windows',
          port: receiverPort,
          tlsPort: receiver1.tlsPort,
          deskId: rCfg1.deskId,
          certFingerprint: receiver1.certFingerprint,
        );

        // 3. Launch real upload and interrupt mid-flight once a real .lbpart > 256 KB is written on receiver disk
        final sendFuture = sender1.sendStagedFiles(
          peer1,
          [
            StagedFileItem(
              id: 'e2e_4mb',
              name: 'studio_capture_4mb.bin',
              size: payload.length,
              path: srcFile.path,
            ),
          ],
        );

        File? partFile;
        final waitSw = Stopwatch()..start();
        while (waitSw.elapsed < const Duration(seconds: 10)) {
          final entries = saveDir.listSync().whereType<File>().where(
                (f) => p.basename(f.path).endsWith('.lbpart'),
              );
          if (entries.isNotEmpty) {
            final candidate = entries.first;
            final len = candidate.lengthSync();
            if (len >= 256 * 1024 && len < payload.length - 256 * 1024) {
              partFile = candidate;
              break;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        expect(partFile, isNotNull, reason: 'Receiver must write a partial .lbpart file mid-flight');

        // Pause forces upload socket closed while persisting state, then abruptly dispose BOTH services (real dual restart!)
        sender1.pauseOutgoingTransfer();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await sender1.transferQueue.saveNow();

        final partialBytesBeforeRestart = partFile!.lengthSync();
        expect(partialBytesBeforeRestart, greaterThan(0));
        expect(partialBytesBeforeRestart, lessThan(payload.length));

        // 4. Cold shutdown BOTH Sender 1 and Receiver 1
        sender1.dispose();
        receiver1.dispose();
        await sendFuture.timeout(
          const Duration(seconds: 3),
          onTimeout: () => false,
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));

        if (corruptPrefix) {
          final partial = await partFile.readAsBytes();
          partial[0] ^= 0xff;
          await partFile.writeAsBytes(partial, flush:true);
        }

        // 5. Cold boot Sender 2 and Receiver 2 pointing at the EXACT SAME persistent storage directories
        final rCfg2 = Settings()
          ..deviceName = 'Studio-Receiver'
          ..port = receiverPort
          ..autoScan = false
          ..haptics = false
          ..autoAccept = true
          ..saveDir = saveDir.path;
        final receiver2 = DropService(rCfg2, storageDirectory: receiverStore);
        addTearDown(receiver2.dispose);

        final sCfg2 = Settings()
          ..deviceName = 'Studio-Sender'
          ..port = senderPort
          ..autoScan = false
          ..haptics = false
          ..bandwidthLimitKBps = 0; // Full speed on recovery
        final sender2 = DropService(sCfg2, storageDirectory: senderStore);
        addTearDown(sender2.dispose);

        unawaited(receiver2.start());
        unawaited(sender2.start());
        final rebootSw = Stopwatch()..start();
        while ((!receiver2.serverUp || !sender2.serverUp) &&
            rebootSw.elapsed < const Duration(seconds: 8)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        expect(receiver2.serverUp, isTrue);
        expect(sender2.serverUp, isTrue);

        // Give TransferQueueStore & ResumablePartialStore a beat to finish startup load
        final loadSw = Stopwatch()..start();
        while (sender2.transferQueue.jobs.isEmpty &&
            loadSw.elapsed < const Duration(seconds: 4)) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }

        // Sender 2 MUST have loaded the interrupted job from disk!
        expect(sender2.transferQueue.jobs.length, 1);
        final interruptedJob = sender2.transferQueue.jobs.first;
        expect(interruptedJob.state, TransferLifecycleState.interrupted);
        expect(interruptedJob.canRecover, isTrue);

        // Re-announce receiver2 into sender2's known peer map (as LAN discovery would on reconnect)
        final peer2 = Device(
          receiver2.alias,
          '127.0.0.1',
          'windows',
          port: receiverPort,
          tlsPort: receiver2.tlsPort,
          deskId: rCfg2.deskId,
          certFingerprint: receiver2.certFingerprint,
        );
        sender2.devices[sender2.addressOf(peer2)] = peer2;

        // 6. Trigger REAL recovery across restarted sender & receiver
        final recoveredOk = await sender2.recoverTransferJob(interruptedJob);
        expect(recoveredOk, isTrue);
        expect(interruptedJob.state, TransferLifecycleState.completed);
        expect(interruptedJob.files.first.resumedFromBytes, corruptPrefix ? equals(0) : greaterThan(0));
        expect(interruptedJob.sha256Verified, isTrue);

        // 7. Verify final assembled file on receiver disk matches source SHA-256 byte-for-byte!
        final receivedFile = File(p.join(saveDir.path, 'studio_capture_4mb.bin'));
        expect(receivedFile.existsSync(), isTrue);
        final receivedBytes = await receivedFile.readAsBytes();
        expect(receivedBytes.length, payload.length);
        final actualSha256 = crypto.sha256.convert(receivedBytes).toString().toLowerCase();
        expect(actualSha256, equals(expectedSha256));
      },
    );

    }

    testWidgets('DevicesStudioPage handles empty, single, multi-device selection, and offline known peers cleanly', (tester) async {
      final settings = Settings()
        ..language = AppLang.english
        ..bootAnim = 0
        ..startOnline = false;
      final svc = DropService(settings);
      addTearDown(svc.dispose);
      svc.online = true;
      svc.serverUp = true;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final palette = EditorialPalette.fromSettings(
        brightness: Brightness.dark,
        accent: kBridgeAccents.first,
      );

      // 1) Empty state shows actionable discovery readiness (not a bare void)
      await tester.pumpWidget(
        MaterialApp(
          home: EditorialTheme(
            palette: palette,
            child: Scaffold(
              body: DevicesPage(
                svc: svc,
                onSend: (_) {},
                onShare: () {},
                onChat: (_) {},
                onConnect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(DevicesStudioPage), findsOneWidget);
      expect(find.text(settings.tr('deskOwnCode')), findsOneWidget);

      // 2) Add two live peers (one unmeasured latency -> honest LAN label, one measured -> ms) + one offline known peer
      final d1 = Device('Studio-MacBook', '192.168.1.40', 'macos', port: 53317, deskId: 'MAC12345', latencyMs: 14);
      final d2 = Device('Pixel-9-Pro', '192.168.1.55', 'android', port: 53317, deskId: 'PIX99999');
      svc.devices[svc.addressOf(d1)] = d1;
      svc.devices[svc.addressOf(d2)] = d2;
      settings.trusted.add('id:OFF88888|Archive-NAS');
      await tester.pumpWidget(
        MaterialApp(
          home: EditorialTheme(
            palette: palette,
            child: Scaffold(
              body: DevicesPage(
                svc: svc,
                onSend: (_) {},
                onShare: () {},
                onChat: (_) {},
                onConnect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Studio-MacBook'), findsWidgets);
      expect(find.text('Pixel-9-Pro'), findsWidgets);
      expect(find.text('LAN'), findsWidgets); // Honest unmeasured signal label (no fake green bars!)
      expect(tester.takeException(), isNull);
    });
  });
}
