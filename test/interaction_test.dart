import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localbridge/main.dart';
import 'package:localbridge/theme/studio.dart';
import 'package:localbridge/theme/designer.dart';
import 'package:localbridge/ui/shell/wheel.dart';
import 'package:localbridge/ui/shell/lb_sidebar.dart';

class Notes extends DropService {
  Notes() : super(Settings());
  final notes = <String>[];
  @override
  void addSelfNote(String text) => notes.add(text);
}

void main() {
  testWidgets('short sidebar reveals each item on rapid notches', (
    tester,
  ) async {
    int page = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        scrollBehavior: const BridgeScrollBehavior(),
        home: Scaffold(
          body: SizedBox(
            height: 255,
            child: StatefulBuilder(
              builder: (context, refresh) => LbSidebar(
                activeTab: page,
                onSelectTab: (v) => refresh(() => page = v),
                deviceAlias: '',
                localIpPort: '',
                online: false,
                onTogglePower: () {},
                railMode: false,
                showStats: false,
                nearbyCount: 0,
                sentCount: 0,
                receivedCount: 0,
                unreadChats: 0,
                pendingQrApprovals: 0,
                tr: (s) => s,
                onOpenAbout: () {},
              ),
            ),
          ),
        ),
      ),
    );
    for (final direction in [1, -1]) {
      for (final expected
          in direction == 1 ? [2, 3, 5, 4, 6, 7, 8] : [7, 6, 4, 5, 3, 2, 0]) {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: const Offset(42, 100),
            scrollDelta: Offset(0, direction * 100.0),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump();
        expect(page, expected);
        final item = find.byKey(ValueKey('sidebar-nav-$page'));
        expect(item.hitTestable(), findsOneWidget);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('scroll wheel glides and sidebar steps pages', (tester) async {
    final c = ScrollController();
    int selected = 0;
    int changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        scrollBehavior: const BridgeScrollBehavior(),
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(
                width: 90,
                child: SidebarWheel(
                  tabs: const [0, 2, 3],
                  current: 0,
                  select: (i) {
                    selected = i;
                    changes++;
                  },
                  child: const SingleChildScrollView(
                    child: SizedBox(width: 90, height: 1500),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: c,
                  children: const [SizedBox(height: 1800)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(50, 150),
        scrollDelta: Offset(0, 100),
      ),
    );
    expect(selected, 2);
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        timeStamp: Duration(milliseconds: 160),
        position: Offset(50, 150),
        scrollDelta: Offset(0, 100),
      ),
    );
    expect(changes, 2);
    expect(selected, 3);
    for (final delta in [120.0, -1.0, -100.0, -120.0]) {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: const Offset(50, 150),
          scrollDelta: Offset(0, delta),
        ),
      );
    }
    expect(selected, 0);
    expect(changes, 4);
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(300, 150),
        scrollDelta: Offset(0, 100),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(c.offset, inExclusiveRange(0, 48));
    await tester.pumpAndSettle();
    expect(c.offset, 48);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets('two submissions keep chat focused', (tester) async {
    final service = Notes();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BridgeChatPage(
            svc: service,
            address: DropService.selfNotesChannel,
            onTargetChanged: (_) {},
            onSendFiles: (_) {},
          ),
        ),
      ),
    );
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.textInputAction == TextInputAction.send,
    );
    await tester.tap(field);
    await tester.pump();
    for (final text in ['one', 'two']) {
      tester.testTextInput.enterText(text);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, true);
    }
    expect(service.notes, ['one', 'two']);
    await tester.pumpWidget(const SizedBox());
    service.dispose();
  });
  testWidgets('theme save and roundtrip', (tester) async {
    Studio? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ThemeDesigner(
            seed: Studio.aurora,
            turkish: false,
            saved: const [],
            onSave: (v) => chosen = v,
            onDelete: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Customize'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(Studio.custom(chosen!.toJson()).toJson(), chosen!.toJson());
    expect(
      () => Studio.custom({'name': 'x', 'bg': 'broken'}),
      throwsFormatException,
    );
  });
}
