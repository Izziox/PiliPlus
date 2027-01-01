import 'dart:async';

import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/tv/web_content.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {}
}

void main() {
  setUpAll(() {
    GStorage.setting = _Settings();
    GStorage.video = _Settings();
    GStorage.localCache = _Settings();
  });
  testWidgets('网页方向与确认交给正文 MENU 取消恢复正文 顶端 UP 回工具栏', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(960, 540);
    addTearDown(tester.view.reset);
    TvSettings.enabled.value = true;
    final keys = <LogicalKeyboardKey>[];
    final menu = GlobalKey<PopupMenuButtonState<int>>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Scaffold(
          appBar: AppBar(
            title: const Text('网页'),
            actions: [
              PopupMenuButton<int>(
                key: menu,
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 0, child: Text('刷新')),
                ],
              ),
            ],
          ),
          body: TvWebContent(
            onKey: (key) async {
              keys.add(key);
              return key != LogicalKeyboardKey.arrowUp;
            },
            onMenu: () => menu.currentState!.showButtonMenu(),
            child: const SizedBox.expand(key: ValueKey('body')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = find.byKey(const ValueKey('tv-focus'));
    expect(
      tester.getRect(ring),
      tester.getRect(find.byKey(const ValueKey('body'))),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(keys, [
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.select,
    ]);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.text('刷新'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring),
      tester.getRect(find.byKey(const ValueKey('body'))),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(tester.getRect(ring).bottom, lessThan(70));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring),
      tester.getRect(find.byKey(const ValueKey('body'))),
    );
  });

  testWidgets('网页异步边界返回不会覆盖新路由焦点 关闭 TV 后按键仍透传', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    final pending = Completer<bool>();
    var calls = 0;
    TvSettings.enabled.value = true;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Scaffold(
          body: TvWebContent(
            onKey: (_) {
              calls++;
              return pending.future;
            },
            onMenu: () {},
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Center(
            child: TextButton(onPressed: () {}, child: const Text('新页面')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = find.byKey(const ValueKey('tv-focus'));
    final before = tester.getRect(ring);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.getRect(ring), before);
    expect(calls, 1);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    TvSettings.enabled.value = false;
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(calls, 1);
    expect(ring, findsNothing);
  });
}
