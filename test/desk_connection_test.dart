import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/core/defender.dart';

final class _TestFile extends PlatformFile {
  _TestFile([this.name = 'desk-test.txt']);
  @override
  final String name;
  @override
  Uri get uri => Uri.dataFromString('hello');
  @override
  Never get xFile => throw UnsupportedError('xFile is unused');
  @override
  int lengthSync() => 5;
  @override
  Future<int> length() async => lengthSync();
  @override
  Future<Uint8List> readAsBytes() async =>
      Uint8List.fromList(utf8.encode('hello'));
  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield await readAsBytes();
  }
}

// Reconnecting by address (without discovery) expects TLS on HTTP + 2.
// Keep both ports clear of the OS ephemeral client range and other fixtures.
int _nextPort = 24100;
Future<int> _freePort() async {
  while (_nextPort < 32000) {
    final port = _nextPort;
    _nextPort += 4;
    ServerSocket? http;
    ServerSocket? tls;
    try {
      http = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      tls = await ServerSocket.bind(InternetAddress.anyIPv4, port + 2);
      return port;
    } on SocketException {
      continue;
    } finally {
      await http?.close();
      await tls?.close();
    }
  }
  throw StateError('No free HTTP/TLS test port pair');
}

Future<T> _waitFor<T>(T? Function() value) async {
  final where = StackTrace.current;
  final timeout = Stopwatch()..start();
  while (timeout.elapsed < const Duration(seconds: 8)) {
    final result = value();
    if (result != null) return result;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  throw StateError('Timed out waiting for connection state at $where');
}

void main() {
  const vmPort = int.fromEnvironment('LOCALBRIDGE_TEST_VM_PORT');
  if (vmPort > 0) {
    test('send a TLS file to the isolated Linux VM', () async {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      addTearDown(() => client.close(force: true));
      final request = await client.getUrl(Uri.http('127.0.0.1:$vmPort', '/api/info'));
      final reply = await request.close();
      final info = jsonDecode(await utf8.decoder.bind(reply).join());
      expect(info['platform'], 'linux');
      expect(info['alias'], 'DebianVM');
      expect(info['tlsPort'], vmPort + 2);
      expect(info['certFingerprint'], isNotEmpty);
      final peer = Device(info['alias'], '127.0.0.1', info['platform'],
          port: vmPort, tlsPort: info['tlsPort'],
          certFingerprint: info['certFingerprint'], deskId: info['deskId']);
      final dir = await Directory.systemTemp.createTemp('localbridge-interop-');
      addTearDown(() => dir.delete(recursive: true));
      final sender = DropService(Settings()
        ..deviceName = 'Interop'
        ..autoScan = false
        ..haptics = false
        ..port = await _freePort(), storageDirectory: dir);
      addTearDown(sender.dispose);
      unawaited(sender.start());
      await _waitFor(() => sender.serverUp ? true : null);
      await sender.sendFiles(peer, [_TestFile()]);
      expect(sender.history.first.sent, isTrue);
    }, timeout: const Timeout(Duration(seconds: 60)));
  }

  test('Protect Mode blocks Linux launchers and installers', () {
    final cfg = Settings()..protectMode = true;
    for (final name in ['x.Desktop', 'x.AppImage', 'x.deb', 'x.rpm',
      'x.pkg.tar.zst', 'x.sh', 'x.run', 'x.so']) {
      expect(cfg.blocksName(name), isTrue, reason: name);
    }
    expect(cfg.blocksName('notes.tar.zst'), isFalse);
    expect(cfg.blocksName('notes.desktop.txt'), isFalse);
  });

  test(
    'Desk Code asks consent, then supports two-way chat and file transfer',
    () async {
      final destination = await Directory.systemTemp.createTemp(
        'localbridge-desk-test-',
      );
      addTearDown(() => destination.delete(recursive: true));
      var scanResult=ScanResult.clean;
      var scans=0;
      final receiver = DropService(
        Settings()
          ..deskId = 'ABCD2345'
          ..defenderScan = true
          ..clamScan = true
          ..deviceName = 'Receiving PC'
          ..port = await _freePort()
          ..haptics = false
          ..autoScan = false
          ..saveDir = destination.path,
        scanFile:(file)async{
          expect(await file.readAsString(),'hello');
          scans++;
          if (Platform.isWindows && Platform.environment['LB_TEST_DEFENDER'] == '1' && scans == 1) {
            return scanWithDefender(file);
          }
          return scanResult;
        },
        storageDirectory: Directory('${destination.path}/receiver'),
      );
      final sender = DropService(
        Settings()
          ..deskId = 'WXYZ6789'
          ..deviceName = 'Sending PC'
          ..port = await _freePort()
          ..haptics = false
          ..autoScan = false
          ..saveDir = destination.path,
        storageDirectory: Directory('${destination.path}/sender'),
      );
      addTearDown(receiver.dispose);
      addTearDown(sender.dispose);
      unawaited(receiver.start());
      await _waitFor(() => receiver.serverUp ? true : null);
      unawaited(sender.start());
      await _waitFor(() => sender.serverUp ? true : null);

      expect(receiver.httpPort, receiver.cfg.port);
      expect(receiver.tlsActive, isTrue);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      Future<int> status(String path) async {
        final request = await client.getUrl(Uri.http('127.0.0.1:${receiver.cfg.port}', path));
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      }
      receiver.cfg.requireIncomingTls = true;
      expect(await status('/api/info'), 200);
      expect(await status('/api/upload-status'), 426);
      expect(receiver.audit.first.event, SecurityEvent.tls);
      receiver.clearAudit();
      expect(receiver.audit, isEmpty);
      receiver.cfg.requireIncomingTls = false;
      expect(await status('/api/upload-status'), isNot(426));
      expect(
        (await sender.connectDesk(sender.deskCode)).error,
        'deskOwnCodeError',
      );
      final declined = sender.connectDesk(receiver.deskCode);
      final first = await _waitFor(() => receiver.pending);
      expect(first.connection, isTrue);
      receiver.resolve(first, false);
      expect((await declined).error, 'deskDeclined');

      receiver.cfg
        ..autoAccept = true
        ..autoAcceptTrusted = true
        ..protectMode = true;
      final accepted = sender.connectDesk('ABCD · 2345');
      final second = await _waitFor(() => receiver.pending);
      expect(second.from, 'Sending PC');
      receiver.resolve(second, true);
      final other = (await accepted).device!;
      expect(other.hasTls, isTrue);
      expect(receiver.secureChatCount, 1);
      expect(receiver.plainChatCount, 0);
      expect(sender.secureChatCount, 1);
      expect(other.certFingerprint, receiver.certFingerprint);
      expect(receiver.cfg.allowAuto, isFalse);
      expect(receiver.cfg.allowTrustedAuto, isFalse);
      final replyTo = receiver.sortedDevices().single;
      expect(other.alias, 'Receiving PC');
      expect(replyTo.alias, 'Sending PC');

      expect(await sender.sendChatMessage(other, 'hello there'), isTrue);
      expect(await receiver.sendChatMessage(replyTo, 'hello back'), isTrue);
      expect(
        receiver.messages.any(
          (m) =>
              !m.outgoing &&
              m.sender == 'Sending PC' &&
              m.text == 'hello there' &&
              m.peerIp == receiver.addressOf(replyTo),
        ),
        isTrue,
      );
      expect(
        sender.messages.any(
          (m) =>
              !m.outgoing &&
              m.sender == 'Receiving PC' &&
              m.text == 'hello back' &&
              m.peerIp == sender.addressOf(other),
        ),
        isTrue,
      );

      final req = await client.postUrl(Uri.parse('http://127.0.0.1:${receiver.cfg.port}/api/connect'));
      req.headers.contentType = ContentType.json;
      req.write('{}');
      final plain = await req.close();
      expect(plain.statusCode, 426);
      await plain.drain<void>();

      await sender.sendFiles(other, [_TestFile('document.pdf.EXE')])
          .timeout(const Duration(seconds: 6));
      expect(receiver.pending, isNull);
      expect(await File('${destination.path}/document.pdf.EXE').exists(), isFalse);
      final transfer = sender.sendFiles(other, [_TestFile()]);
      final file = await _waitFor(() => receiver.pending);
      expect(file.connection, isFalse);
      expect(file.from, 'Sending PC');
      receiver.resolve(file, true);
      await transfer;
      expect(
        await File('${destination.path}/desk-test.txt').readAsString(),
        'hello',
      );
      expect(receiver.history.single.peer, 'Sending PC');
      if(Platform.isWindows || Platform.isLinux){
        expect(scans,1);
        expect(HistoryItem.fromJson(receiver.history.single.toJson()).scannedBy, scannerName);
        expect(receiver.audit.any((e) => e.event == SecurityEvent.scanned), true);
        scanResult=ScanResult.unavailable;
        final denied=sender.sendFiles(other,[_TestFile('scan-unavailable.txt')]);
        receiver.resolve(await _waitFor(()=>receiver.pending),true);
        await denied;
        expect(scans,2);
        scanResult = ScanResult.rejected;
        final rejected = sender.sendFiles(other, [_TestFile('scan-rejected.txt')]);
        receiver.resolve(await _waitFor(() => receiver.pending), true);
        await rejected;
        expect(scans, 3);
        expect(await File('${destination.path}/scan-rejected.txt').exists(), false);
        expect(receiver.audit.any((e) => e.event == SecurityEvent.scanDenied), true);
        expect(await File('${destination.path}/scan-unavailable.txt').exists(),false);
        expect(receiver.audit.any((e)=>e.event==SecurityEvent.scanFailed),true);
      }

      final returnTransfer = receiver.sendFiles(replyTo, [_TestFile()]);
      final returnFile = await _waitFor(() => sender.pending);
      expect(returnFile.from, 'Receiving PC');
      sender.resolve(returnFile, true);
      await returnTransfer;
      expect(sender.history.first.sent, isFalse);

      sender.removeDevice(other);
      await _waitFor(
        () => receiver.connectedDevice(receiver.addressOf(replyTo)) == null
            ? true
            : null,
      );
      expect(await sender.sendChatMessage(other, 'stale'), isFalse);

      final chat = sender.connectChat(Device(other.alias, other.ip, other.platform,
          port: other.port));
      final chatRequest = await _waitFor(() => receiver.pending);
      receiver.resolve(chatRequest, true);
      final chatPeer = (await chat).device!;
      expect(await sender.sendChatMessage(chatPeer, 'back in chat'), isTrue);
      expect(sender.cfg.remotes, isEmpty);

      // Simulate NAT by advertising a port with no listener on the initiator.
      final originalPort = sender.cfg.port;
      sender.cfg.port = await _freePort();
      final remote = sender.connectDesk('127.0.0.1:${receiver.cfg.port}');
      final remoteRequest = await _waitFor(() => receiver.pending);
      receiver.resolve(remoteRequest, true);
      final remotePeer = (await remote).device!;
      final unreachableAddress = '127.0.0.1:${sender.cfg.port}';
      final remoteReply = receiver.connectedDevice(unreachableAddress)!;
      expect(await receiver.sendChatMessage(remoteReply, 'reply through the stream'), isTrue);
      expect(sender.messages.first.text, 'reply through the stream');
      expect(await sender.sendChatMessage(remotePeer, 'received the reply'), isTrue);
      expect(receiver.messages.first.text, 'received the reply');
      sender.cfg.port = originalPort;

      await receiver.setOnline(false);
      final address = sender.addressOf(chatPeer);
      await _waitFor(() => sender.connectedDevice(address) == null ? true : null);
      await receiver.setOnline(true);
      await sender.rescan();
      expect(sender.connectedDevice(address)?.alias, 'Receiving PC');
    },
  );
}
