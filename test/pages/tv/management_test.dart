import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/member/tags.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/fav/video/controller.dart';
import 'package:PiliPlus/pages/fav_detail/controller.dart';
import 'package:PiliPlus/pages/fav_folder_sort/view.dart';
import 'package:PiliPlus/pages/fav_sort/view.dart';
import 'package:PiliPlus/pages/follow/controller.dart';
import 'package:PiliPlus/pages/follow_tag_sort/view.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/tv/sort_item.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  final data = <dynamic, dynamic>{};
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {
    data[key] = value;
  }
}

class _Selection extends Fake implements MultiSelectBase<HistoryItemModel> {
  @override
  final enableMultiSelect = false.obs;
  final selected = <HistoryItemModel>{};
  @override
  int get checkedCount => selected.length;
  @override
  void onSelect(HistoryItemModel item) {
    item.checked = !item.checked;
    item.checked ? selected.add(item) : selected.remove(item);
    enableMultiSelect.value = selected.isNotEmpty;
  }

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {
    for (final item in selected) {
      item.checked = false;
    }
    selected.clear();
    enableMultiSelect.value = false;
  }
}

class _Follow extends FollowController {
  _Follow() : super('sort-test');
  var tabUpdates = 0;
  @override
  void onInitTab() => tabUpdates++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <({String path, Map<String, dynamic> data})>[];
  final ring = find.byKey(const ValueKey('tv-focus'));

  setUpAll(() {
    GStorage.setting = _Settings();
    GStorage.video = _Settings();
    GStorage.localCache = _Settings();
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add((
              path: options.path,
              data: Map<String, dynamic>.from(options.data as Map),
            ));
            handler.resolve(
              Response(requestOptions: options, data: {'code': 0}),
            );
          },
        ),
      );
  });
  setUp(() {
    requests.clear();
    TvSettings.enabled.value = true;
    Get.testMode = true;
  });
  tearDown(Get.reset);

  Future<void> key(WidgetTester tester, LogicalKeyboardKey value) async {
    await tester.sendKeyEvent(value);
    await tester.pumpAndSettle();
  }

  Future<void> mount(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tvRoutes, FlutterSmartDialog.observer],
        builder: FlutterSmartDialog.init(
          builder: (_, child) => TvRemote(child: child!),
        ),
        home: const Scaffold(body: Text('起点')),
      ),
    );
    await tester.pumpAndSettle();
    Get.to<void>(() => page);
    await tester.pumpAndSettle();
  }

  FavController folders() => FavController()
    ..loadingState.value = Success(
      List.generate(3, (i) => FavFolderInfo(id: i, title: '收藏夹 $i')),
    );
  FavDetailController videos() => FavDetailController()
    ..mediaId = 123
    ..isEnd = true
    ..folderInfo.value = FavFolderInfo(title: '本地收藏', mediaCount: 3)
    ..loadingState.value = Success(
      List.generate(
        3,
        (i) => FavDetailItemModel(
          id: i + 1,
          type: 2,
          title: '视频 ${i + 1}',
        ),
      ),
    );
  _Follow groups() => _Follow()
    ..tabs.assignAll([
      MemberTagItemModel(tagid: 0, name: '全部关注', count: 0),
      for (var i = 1; i <= 3; i++)
        MemberTagItemModel(tagid: i, name: '分组 $i', count: 0),
    ]);

  List<int> folderOrder(FavController c) =>
      c.loadingState.value.data!.map((e) => e.id).toList();
  List<int?> videoOrder(FavDetailController c) =>
      c.loadingState.value.data!.map((e) => e.id).toList();
  List<int?> groupOrder(_Follow c) => c.tabs.map((e) => e.tagid).toList();
  void focused(WidgetTester tester, String title) => expect(
    tester.getRect(ring).contains(tester.getCenter(find.text(title).first)),
    isTrue,
    reason: '焦点应跟随 $title',
  );

  testWidgets('历史原菜单可进入多选，返回取消后回原条目且不播放或删除', (tester) async {
    final ctr = _Selection();
    final item = HistoryItemModel(
      title: '历史条目',
      history: History(business: 'live'),
      videos: 1,
      viewAt: 1,
      kid: 1,
    );
    var deletes = 0;
    await mount(
      tester,
      Obx(
        () => PopScope(
          canPop: !ctr.enableMultiSelect.value,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) ctr.handleSelect();
          },
          child: Scaffold(
            body: Center(
              child: SizedBox(
                height: 110,
                child: HistoryItem(
                  item: item,
                  ctr: ctr,
                  onDelete: (_, _) => deletes++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final before = tester.getRect(ring);
    await key(tester, .contextMenu);
    expect(find.text('多选'), findsOneWidget);
    await key(tester, .escape);
    expect(ctr.checkedCount, 0);
    expect(tester.getRect(ring), before);
    await key(tester, .contextMenu);
    await key(tester, .select);
    expect(item.checked, isTrue);
    expect(ctr.checkedCount, 1);
    await key(tester, .escape);
    expect(ctr.checkedCount, 0);
    expect(item.checked, isFalse);
    expect(tester.getRect(ring), before);
    expect(deletes, 0);
    expect(requests, isEmpty);
  });

  testWidgets('收藏夹固定默认项，菜单取消不变，移到底部后返回不保存', (tester) async {
    final c = folders();
    await mount(tester, FavFolderSortPage(favController: c));
    await key(tester, .select);
    expect(find.text('默认收藏夹位置固定'), findsOneWidget);
    expect(find.text('下移一位'), findsNothing);
    await key(tester, .escape);
    await key(tester, .arrowDown);
    focused(tester, '收藏夹 1');
    await key(tester, .contextMenu);
    expect(find.text('上移一位'), findsNothing);
    await key(tester, .escape);
    await key(tester, .select);
    await tester.tap(find.text('移到底部'));
    await tester.pumpAndSettle();
    focused(tester, '收藏夹 1');
    expect(
      tester.getTopLeft(find.text('收藏夹 2')).dy,
      lessThan(tester.getTopLeft(find.text('收藏夹 1')).dy),
    );
    expect(folderOrder(c), [0, 1, 2]);
    expect(requests, isEmpty);
    await key(tester, .escape);
    expect(find.text('起点'), findsOneWidget);
    expect(folderOrder(c), [0, 1, 2]);
    expect(requests, isEmpty);
  });

  testWidgets('收藏夹用确定下移并显式保存才提交新顺序', (tester) async {
    final c = folders();
    await mount(tester, FavFolderSortPage(favController: c));
    await key(tester, .arrowDown);
    await key(tester, .select);
    await key(tester, .select);
    focused(tester, '收藏夹 1');
    expect(folderOrder(c), [0, 1, 2]);
    expect(requests, isEmpty);
    await tester.tap(find.text('保存排序'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(requests.single.path, Api.sortFavFolder);
    expect(requests.single.data['sort'], '0,2,1');
    expect(folderOrder(c), [0, 2, 1]);
    expect(find.text('起点'), findsOneWidget);
  });

  testWidgets('收藏内容移到底部只在保存时提交原接口移动格式', (tester) async {
    final c = videos();
    await mount(tester, FavSortPage(favDetailController: c));
    await key(tester, .select);
    await tester.tap(find.text('移到底部'));
    await tester.pumpAndSettle();
    focused(tester, '视频 1');
    expect(videoOrder(c), [1, 2, 3]);
    expect(requests, isEmpty);
    await tester.tap(find.text('保存排序'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(requests.single.path, Api.sortFav);
    expect(requests.single.data['sort'], '3:2:1:2');
    expect(requests.single.data['media_id'], 123);
    expect(videoOrder(c), [2, 3, 1]);
  });

  testWidgets('收藏内容移到顶部后取消页面不提交', (tester) async {
    final c = videos();
    await mount(tester, FavSortPage(favDetailController: c));
    await key(tester, .arrowDown);
    await key(tester, .select);
    await tester.tap(find.text('移到顶部'));
    await tester.pumpAndSettle();
    focused(tester, '视频 2');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('起点'), findsOneWidget);
    expect(videoOrder(c), [1, 2, 3]);
    expect(requests, isEmpty);
  });

  testWidgets('关注分组保留固定分组，上移后保存才刷新控制器', (tester) async {
    final c = groups();
    await mount(tester, FollowTagSortPage(controller: c));
    focused(tester, '分组 1 (0)');
    await key(tester, .arrowDown);
    await key(tester, .select);
    await key(tester, .select);
    focused(tester, '分组 2 (0)');
    expect(groupOrder(c), [0, 1, 2, 3]);
    expect(c.tabUpdates, 0);
    expect(requests, isEmpty);
    await tester.tap(find.text('保存排序'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(requests.single.path, Api.sortFollowTag);
    expect(requests.single.data['tagids'], '2,1,3');
    expect(groupOrder(c), [0, 2, 1, 3]);
    expect(c.tabUpdates, 1);
  });

  testWidgets('关注分组移动后返回不改控制器，普通触屏仍用拖拽列表', (tester) async {
    final c = groups();
    await mount(tester, FollowTagSortPage(controller: c));
    await key(tester, .contextMenu);
    await tester.tap(find.text('下移一位'));
    await tester.pumpAndSettle();
    await key(tester, .escape);
    expect(groupOrder(c), [0, 1, 2, 3]);
    expect(requests, isEmpty);
    TvSettings.enabled.value = false;
    await mount(tester, FollowTagSortPage(controller: c));
    expect(find.byType(TvSortItem), findsNothing);
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(find.text('保存排序'), findsNothing);
  });

  testWidgets('加载中的阅读目标在按钮出现后自动回到内容焦点', (tester) async {
    final loaded = ValueNotifier(false);
    addTearDown(loaded.dispose);
    await mount(
      tester,
      Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: loaded,
          builder: (_, value, _) => ListView(
            children: [
              for (var i = 0; i < 10; i++)
                SizedBox(
                  height: 110,
                  child: value
                      ? TextButton(onPressed: () {}, child: Text('内容 $i'))
                      : Text('加载 $i'),
                ),
            ],
          ),
        ),
      ),
    );
    expect(tester.getSize(ring).height, greaterThan(400));
    loaded.value = true;
    await tester.pumpAndSettle();
    expect(tester.getSize(ring).height, lessThan(120));
    focused(tester, '内容 0');
    await key(tester, .arrowDown);
    focused(tester, '内容 1');
  });
}
