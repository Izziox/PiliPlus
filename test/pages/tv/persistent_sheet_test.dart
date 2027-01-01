import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Storage extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {}
}

void main() {
  setUpAll(() {
    GStorage.setting = _Storage();
    GStorage.video = _Storage();
    GStorage.localCache = _Storage();
  });
  testWidgets('同路由评论面板隔离背景 关闭恢复来源 菜单返回保留面板焦点', (tester) async {
    TvSettings.enabled.value = true;
    final scaffold = GlobalKey<MiniScaffoldState>();
    final menu = GlobalKey<PopupMenuButtonState<int>>();
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Scaffold(
          body: MiniScaffold(
            key: scaffold,
            body: Row(
              children: [
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: 250,
                      height: 250,
                      child: TextButton(
                        onPressed: () {},
                        child: const Text('背景视频'),
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => scaffold.currentState!.showBottomSheet(
                    (_) => SizedBox(
                      height: 200,
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () {},
                            child: const Text('楼中楼第一项'),
                          ),
                          PopupMenuButton<int>(
                            key: menu,
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: 0,
                                child: Text('本地菜单'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  child: const Text('共九条回复'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final ring = find.byKey(const ValueKey('tv-focus'));
    final origin = tester.getRect(ring);
    expect(origin.contains(tester.getCenter(find.text('共九条回复'))), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('楼中楼第一项'))),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('楼中楼第一项'))),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('本地菜单'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('楼中楼第一项'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('楼中楼第一项'), findsNothing);
    expect(tester.getRect(ring), origin);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.getRect(ring), origin);
  });

  testWidgets('嵌套面板逐层恢复 空面板按方向不会选中背景 关闭 TV 保留触摸', (tester) async {
    TvSettings.enabled.value = true;
    final outer = GlobalKey<MiniScaffoldState>();
    final inner = GlobalKey<MiniScaffoldState>();
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    var backgroundCalls = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Scaffold(
          body: MiniScaffold(
            key: outer,
            body: Center(
              child: TextButton(
                onPressed: () => outer.currentState!.showBottomSheet(
                  (_) => SizedBox(
                    height: 300,
                    child: MiniScaffold(
                      key: inner,
                      body: Center(
                        child: TextButton(
                          onPressed: () => inner.currentState!.showBottomSheet(
                            (_) => SizedBox(
                              height: 180,
                              child: ValueListenableBuilder(
                                valueListenable: loading,
                                builder: (_, value, _) => value
                                    ? const Text('加载中')
                                    : TextButton(
                                        onPressed: () {},
                                        child: const Text('重试'),
                                      ),
                              ),
                            ),
                          ),
                          child: const Text('二级入口'),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('一级入口'),
              ),
            ),
          ),
          floatingActionButton: TextButton(
            onPressed: () => backgroundCalls++,
            child: const Text('背景操作'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = find.byKey(const ValueKey('tv-focus'));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    final second = tester.getRect(ring);
    expect(second.contains(tester.getCenter(find.text('二级入口'))), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text('加载中'), findsOneWidget);
    expect(ring, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(backgroundCalls, 0);
    loading.value = false;
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('重试'))),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.getRect(ring), second);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('一级入口'))),
      isTrue,
    );
    TvSettings.enabled.value = false;
    await tester.pumpAndSettle();
    await tester.tap(find.text('一级入口'));
    await tester.pumpAndSettle();
    expect(find.text('二级入口'), findsOneWidget);
    expect(ring, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('二级入口'), findsNothing);
  });
}
