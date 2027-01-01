import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/models/transfer_models.dart';
import 'package:localbridge/web/localbridge_web_ui.dart';

void main() {
  test('Rev3 Web Receiver invariants & HTML fixture export', () {
    final spaHtml = LocalBridgeWebUi.renderInteractiveApp(
      token: 'demo-token',
      version: '3.1.0',
      ownerAlias: 'Studio-Workstation',
      requiresPin: true,
      requiresApproval: true,
    );
    final statusHtml = LocalBridgeWebUi.renderStatusPage(
      version: '3.1.0',
      title: 'Share Expired',
      message: 'This session has ended.',
    );
    final noscriptHtml = LocalBridgeWebUi.renderNoScriptFilesPage(
      token: 'demo-token',
      version: '3.1.0',
      ownerAlias: 'Studio-Workstation',
      items: [
        QrShareItem(
          id: 'f1',
          name: 'Architecture_Render_Final_4K_Master_2026.png',
          relativePath: 'Architecture_Render_Final_4K_Master_2026.png',
          size: 4820412,
          localPath: 'C:/tmp/f1.png',
        ),
      ],
    );

    for (final html in [spaHtml, statusHtml, noscriptHtml]) {
      expect(html, contains('viewport-fit=cover'));
      expect(html, contains('LocalBridge · 5ratis &amp; unqale'));
      expect(html, isNot(contains('backdrop-filter')));
      expect(html, isNot(contains('clip-path: polygon')));
      expect(html, isNot(contains('eratis')));
    }

    Directory('tools').createSync(recursive: true);
    File('tools/_web_spa.html').writeAsStringSync(spaHtml);
  });
}
