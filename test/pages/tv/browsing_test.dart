import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final ring = find.byKey(const ValueKey('tv-focus'));

  Future<void> mount(WidgetTester tester, Widget child) async {
    TvSettings.enabled.value = true;
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Material(child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey value) async {
    await tester.sendKeyEvent(value);
    await tester.pumpAndSettle();
  }

  testWidgets('搜索历史菜单键打开原长按操作，取消回到原词条', (tester) async {
    var searches = 0;
    await mount(
      tester,
      Builder(
        builder: (context) => Center(
          child: SearchText(
            text: '本地回归词条',
            onTap: (_) => searches++,
            onLongPress: (_) => showDialog<void>(
              context: context,
              builder: (_) => const SimpleDialog(title: Text('词条操作')),
            ),
          ),
        ),
      ),
    );
    final before = tester.getRect(ring);
    await key(tester, .contextMenu);
    expect(find.text('词条操作'), findsOneWidget);
    expect(searches, 0);
    await key(tester, .escape);
    expect(tester.getRect(ring), before);
    await key(tester, .select);
    expect(searches, 1);
  });

  testWidgets('菜单连发只打开一次，只有长按入口的控件也可操作', (tester) async {
    var menus = 0;
    await mount(
      tester,
      Center(
        child: GestureDetector(
          onLongPress: () => menus++,
          child: const SizedBox(width: 200, height: 100, child: Text('操作')),
        ),
      ),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.contextMenu);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.contextMenu);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(menus, 1);
    await key(tester, .select);
    expect(menus, 2);
  });

  testWidgets('整行菜单优先原更多按钮，不触发长按多选或播放', (tester) async {
    var plays = 0;
    var selections = 0;
    await mount(
      tester,
      Center(
        child: SizedBox(
          width: 360,
          height: 110,
          child: InkWell(
            onTap: () => plays++,
            onLongPress: () => selections++,
            child: Stack(
              children: [
                const Positioned.fill(child: Text('历史条目')),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: PopupMenuButton<void>(
                    itemBuilder: (_) => [
                      const PopupMenuItem(child: Text('原更多操作')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await key(tester, .contextMenu);
    expect(find.text('原更多操作'), findsOneWidget);
    expect(plays, 0);
    expect(selections, 0);
  });

  testWidgets('单行输入向下直接进入下方选项，返回输入保留光标', (tester) async {
    final text = TextEditingController(text: '搜索');
    addTearDown(text.dispose);
    await mount(
      tester,
      Column(
        children: [
          TextField(autofocus: true, controller: text),
          TextButton(onPressed: () {}, child: const Text('建议词')),
        ],
      ),
    );
    text.selection = const TextSelection.collapsed(offset: 1);
    await key(tester, .arrowDown);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('建议词'))),
      isTrue,
    );
    await key(tester, .arrowUp);
    await key(tester, .select);
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    expect(text.selection.baseOffset, 1);
    expect(ring, findsNothing);
  });

  testWidgets('搜索输入框返回键直接关闭当前搜索路由', (tester) async {
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const Material(
                child: TextField(
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                ),
              ),
            ),
          ),
          child: const Text('进入搜索'),
        ),
      ),
    );
    await tester.tap(find.text('进入搜索'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await key(tester, .escape);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('进入搜索'), findsOneWidget);
  });

  testWidgets('评论等多行输入上下移动光标，返回才退出编辑并定位输入框', (tester) async {
    final text = TextEditingController(text: '第一行\n第二行');
    final focus = FocusNode();
    addTearDown(text.dispose);
    addTearDown(focus.dispose);
    await mount(
      tester,
      Column(
        children: [
          TextField(
            autofocus: true,
            controller: text,
            focusNode: focus,
            maxLines: 3,
          ),
          TextButton(onPressed: () {}, child: const Text('发送')),
        ],
      ),
    );
    text.selection = const TextSelection.collapsed(offset: 1);
    await key(tester, .arrowDown);
    expect(focus.hasFocus, isTrue);
    expect(text.selection.baseOffset, greaterThan(3));
    expect(ring, findsNothing);
    await key(tester, .escape);
    expect(focus.hasFocus, isFalse);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.byType(TextField))),
      isTrue,
    );
  });

  testWidgets('纯文字阅读区逐屏滚动，底部不回跳，顶部可回到返回按钮', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await mount(
      tester,
      Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {},
              child: const Text('返回'),
            ),
          ),
          Expanded(
            child: ListView(
              controller: controller,
              children: [
                for (var i = 0; i < 24; i++)
                  SizedBox(height: 90, child: Text('段落 $i')),
              ],
            ),
          ),
        ],
      ),
    );
    await key(tester, .arrowDown);
    expect(controller.offset, greaterThan(0));
    for (var i = 0; i < 8; i++) {
      await key(tester, .arrowDown);
    }
    expect(controller.offset, controller.position.maxScrollExtent);
    await key(tester, .arrowDown);
    expect(controller.offset, controller.position.maxScrollExtent);
    for (var i = 0; i < 8; i++) {
      await key(tester, .arrowUp);
    }
    expect(controller.offset, 0);
    await key(tester, .arrowUp);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('返回'))),
      isTrue,
    );
  });

  testWidgets('短末行往返保持原来的列，横移后采用新的列', (tester) async {
    await mount(
      tester,
      GridView.count(
        crossAxisCount: 4,
        childAspectRatio: 1.5,
        children: [
          for (var i = 0; i < 9; i++)
            InkWell(
              onTap: () {},
              child: Center(child: Text('卡片 $i')),
            ),
        ],
      ),
    );
    for (var i = 0; i < 3; i++) {
      await key(tester, .arrowRight);
    }
    await key(tester, .arrowDown);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('卡片 7'))),
      isTrue,
    );
    await key(tester, .arrowDown);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('卡片 8'))),
      isTrue,
    );
    await key(tester, .arrowUp);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('卡片 7'))),
      isTrue,
    );
    await key(tester, .arrowLeft);
    await key(tester, .arrowUp);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('卡片 2'))),
      isTrue,
    );
  });

  testWidgets('聚焦嵌套按钮时菜单不能冒泡到整卡长按', (tester) async {
    var menus = 0;
    var taps = 0;
    await mount(
      tester,
      Center(
        child: InkWell(
          onTap: () {},
          onLongPress: () => menus++,
          child: SizedBox(
            width: 300,
            height: 160,
            child: Align(
              alignment: Alignment.bottomRight,
              child: IconButton(
                onPressed: () => taps++,
                icon: const Icon(Icons.check),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();
    await key(tester, .contextMenu);
    expect(menus, 0);
    expect(taps, 1);
  });

  testWidgets('阅读弹窗只滚动弹窗，返回恢复背景焦点与位置', (tester) async {
    final background = ScrollController();
    final dialog = ScrollController();
    addTearDown(background.dispose);
    addTearDown(dialog.dispose);
    await mount(
      tester,
      Builder(
        builder: (context) => ListView(
          controller: background,
          children: [
            SizedBox(
              height: 120,
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: const Text('阅读详情'),
                    children: [
                      SizedBox(
                        height: 220,
                        width: 320,
                        child: ListView(
                          controller: dialog,
                          children: [
                            for (var i = 0; i < 15; i++)
                              SizedBox(
                                height: 80,
                                child: Text('详情 $i'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                child: const Text('打开详情'),
              ),
            ),
            const SizedBox(height: 1800),
          ],
        ),
      ),
    );
    final before = tester.getRect(ring);
    await key(tester, .select);
    await key(tester, .arrowDown);
    expect(dialog.offset, greaterThan(0));
    expect(background.offset, 0);
    await key(tester, .escape);
    expect(tester.getRect(ring), before);
    expect(background.offset, 0);
  });
}
