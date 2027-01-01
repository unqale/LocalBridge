// Run from the project root as a separate Windows profile build.
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:localbridge/main.dart' as lb;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final out = Directory('screenshots_review/windows');
  await out.create(recursive: true);
  final profile = await Directory('build').createTemp('review-profile-');
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  final settings = lb.Settings()
    ..port = port
    ..defaultStorageDirectory = profile
    ..deviceName = 'LocalBridge PC'
    ..language = lb.AppLang.turkish
    ..startOnline = true
    ..autoScan = false
    ..bootAnim = 0;
  final root = GlobalKey();
  runApp(RepaintBoundary(key: root, child: lb.LocalBridgeApp(settings: settings)));
  await Future<void>.delayed(const Duration(seconds: 2));
  const names = ['home','devices','sharing','qr-share','global-connect','transfers','chat','history','settings'];
  const physical = [PhysicalKeyboardKey.digit1,PhysicalKeyboardKey.digit2,PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4,PhysicalKeyboardKey.digit5,PhysicalKeyboardKey.digit6,
    PhysicalKeyboardKey.digit7,PhysicalKeyboardKey.digit8,PhysicalKeyboardKey.digit9];
  const logical = [LogicalKeyboardKey.digit1,LogicalKeyboardKey.digit2,LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,LogicalKeyboardKey.digit5,LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,LogicalKeyboardKey.digit8,LogicalKeyboardKey.digit9];
  final clock = Stopwatch()..start();
  void key(PhysicalKeyboardKey p, LogicalKeyboardKey l, bool down) {
    HardwareKeyboard.instance.handleKeyEvent(down
      ? KeyDownEvent(physicalKey:p,logicalKey:l,timeStamp:clock.elapsed)
      : KeyUpEvent(physicalKey:p,logicalKey:l,timeStamp:clock.elapsed));
  }
  Future<void> capture(String name) async {
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    final boundary = root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: 1.5);
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('${out.path}/$name.png').writeAsBytes(data!.buffer.asUint8List(),flush:true);
    } finally {img.dispose();}
  }
  Future<void> navigate(int index) async {
    key(PhysicalKeyboardKey.controlLeft,LogicalKeyboardKey.controlLeft,true);
    key(physical[index],logical[index],true);
    key(physical[index],logical[index],false);
    key(PhysicalKeyboardKey.controlLeft,LogicalKeyboardKey.controlLeft,false);
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }
  for (final index in [1,5,3,0,2,4,6,7,8]) {
    await navigate(index);
    await capture(names[index]);
  }
  await navigate(1);
  lb.DropService? service;
  void visit(Element e) {
    final w = e.widget;
    if (w is lb.DevicesPage) service = w.svc;
    e.visitChildren(visit);
  }
  (root.currentContext! as Element).visitChildren(visit);
  final svc = service!;
  const ch = MethodChannel('localbridge/window');
  final samples = <Map<String,dynamic>>[];
  for(var i=0;i<7;i++) {
    await Future<void>.delayed(const Duration(seconds:2));
    final sample = await ch.invokeMapMethod<String,dynamic>('getPerfStats');
    if(i>0 && sample != null) samples.add(sample);
  }
  await File('build/review-perf.json').writeAsString(jsonEncode(samples));
  // The following peer view is an explicitly named visual fixture.
  final phone = lb.Device('Android · Test', '192.0.2.14','android');
  final laptop = lb.Device('Dizüstü · Test','192.0.2.21','windows');
  svc.devices[svc.addressOf(phone)] = phone;
  settings.update(() {});
  await Future<void>.delayed(const Duration(milliseconds:350));
  await capture('fixture-single-device');
  svc.devices[svc.addressOf(laptop)] = laptop;
  settings.update(() => settings.themeMode = ThemeMode.light);
  await Future<void>.delayed(const Duration(milliseconds:400));
  await capture('fixture-multiple-light');
  settings.update(() {settings.themeMode = ThemeMode.dark;settings.amoled=true;});
  await Future<void>.delayed(const Duration(milliseconds:400));
  await capture('fixture-multiple-amoled');
  svc.devices.remove(svc.addressOf(phone));
  svc.devices.remove(svc.addressOf(laptop));
  settings.update(() => settings.amoled=false);
  final source = File('${profile.path}/LocalBridge-inceleme-notlari.txt');
  await source.writeAsString('LocalBridge Windows / browser review. Test file.');
  final size = await source.length();
  final bind = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final rxPort = bind.port; await bind.close();
  final rx = lb.DropService(lb.Settings()..deviceName='Loopback'..port=rxPort..autoAccept=true
    ..autoScan=false..bootAnim=0..saveDir='${profile.path}/inbox',storageDirectory:Directory('${profile.path}/receiver'));
  try {
    await rx.start();
    final peer = lb.Device('Loopback','127.0.0.1','windows',port:rxPort,tlsPort:rx.tlsPort,certFingerprint:rx.certFingerprint);
    final ok = await svc.sendStagedFiles(peer,[lb.StagedFileItem(id:'review-file',name:'LocalBridge-inceleme-notlari.txt',size:size,path:source.path)]);
    if (!ok) throw StateError('Review transfer failed');
    await navigate(5);
    await capture('loopback-completed-inspector');
  } finally {rx.dispose();}
  await svc.startQrShare(items:[lb.QrShareItem(id:'review',name:'LocalBridge-inceleme-notlari.txt',
    relativePath:'LocalBridge-inceleme-notlari.txt',size:size,localPath:source.path)],mode:lb.QrShareMode.private,
    requireApproval:true,pin:'482619',expireMinutes:5);
  await navigate(3);
  await capture('loopback-qr-live');
  if(const bool.fromEnvironment('REVIEW_BROWSER')) {
    final urlFile = File('build/review-browser-url.txt');
    final done = File('build/review-browser-done');
    if(await done.exists()) await done.delete();
    await urlFile.writeAsString('http://127.0.0.1:$port/s/${svc.share!.token}',flush:true);
    final began = Stopwatch()..start();
    while (began.elapsed < const Duration(minutes:2) && !await done.exists()) {
      if(svc.share!.pendingApprovals.isNotEmpty) {
        final approval=svc.share!.pendingApprovals.first;
        await capture('loopback-download-request');
        await Future<void>.delayed(const Duration(seconds:2));
        svc.resolveQrApproval(approval.id,true);
      }
      await Future<void>.delayed(const Duration(milliseconds:200));
    }
    await urlFile.delete();
  }
  svc.stopShare();
  runApp(const SizedBox.shrink());
  await WidgetsBinding.instance.endOfFrame;
  exit(0);
}
