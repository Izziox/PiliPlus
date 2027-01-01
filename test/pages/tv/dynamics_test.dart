import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/tv_card.dart';
import 'package:PiliPlus/pages/dynamics/widgets/tv_grid.dart';
import 'package:PiliPlus/pages/tv/card.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:PiliPlus/utils/waterfall.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings extends Fake implements Box<dynamic> {
  final _values = <dynamic, dynamic>{};
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values[key] ?? defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) {
    _values[key] = value;
    return Future.value();
  }
}

DynamicItemModel post(int index, {String type = 'DYNAMIC_TYPE_WORD'}) {
  final item = DynamicItemModel.fromJson({'id_str': '$index', 'type': type});
  item.modules
    ..moduleAuthor = ModuleAuthorModel.fromJson({
      'mid': index + 1,
      'name': '创作者 $index',
      'face': '',
      'pub_time': '刚刚',
    })
    ..moduleDynamic = ModuleDynamicModel(
      desc: DynamicDescModel(text: '动态 $index：分享今天的见闻，遥控器按卡片浏览，确定查看完整内容。'),
      major: type == 'DYNAMIC_TYPE_AV'
          ? DynamicMajorModel(
              archive: DynamicArchiveModel(
                title: '视频 $index：一次新的发现',
                durationText: '12:34',
              ),
            )
          : null,
    )
    ..moduleStat = ModuleStatModel(
      comment: DynamicStat(count: 12),
      forward: DynamicStat(count: 3),
      like: DynamicStat(count: 88, status: false),
    );
  return item;
}

class _Feed extends StatelessWidget with DynMixin {
  _Feed(this.items, {this.onLoadMore});
  final List<DynamicItemModel> items;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      buildPage(
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (_, i) => DynamicPanel(item: items[i]),
        ),
        tvChild: TvDynamicGrid(
          items: items,
          onLoadMore: () => onLoadMore?.call(),
          itemBuilder: (_, i) {
            if (i == items.length - 1) onLoadMore?.call();
            return DynamicPanel(item: items[i], tvCard: true);
          },
        ),
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ring = find.byKey(const ValueKey('tv-focus'));

  setUpAll(() async {
    GStorage.setting = _Settings();
    GStorage.video = _Settings();
    GStorage.localCache = _Settings();
    const fontPath = String.fromEnvironment('TV_PREVIEW_FONT');
    if (fontPath.isNotEmpty) {
      final data = await File(fontPath).readAsBytes();
      await (FontLoader(
        'TVPreview',
      )..addFont(Future.value(data.buffer.asByteData()))).load();
    }
  });
  tearDown(Get.reset);

  Future<void> key(WidgetTester tester, LogicalKeyboardKey value) async {
    await tester.sendKeyEvent(value);
    await tester.pumpAndSettle();
  }

  Future<void> mount(
    WidgetTester tester,
    List<DynamicItemModel> items, {
    Size size = const Size(960, 540),
    double textScale = 1,
    VoidCallback? onLoadMore,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    TvSettings.enabled.value = true;
    Get.testMode = true;
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tvRoutes],
        theme: ThemeData.dark().copyWith(
          textTheme: ThemeData.dark().textTheme.apply(
            fontFamily: const String.fromEnvironment('TV_PREVIEW_FONT').isEmpty
                ? null
                : 'TVPreview',
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: TvRemote(child: child!),
        ),
        getPages: [
          GetPage(
            name: '/dynamicDetail',
            page: () => Scaffold(
              body: Text(
                '详情 ${(Get.arguments['item'] as DynamicItemModel).idStr}',
              ),
            ),
          ),
          GetPage(
            name: '/member',
            page: () => const Scaffold(body: Text('UP 主空间页')),
          ),
        ],
        home: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('preview'),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      TextButton(onPressed: () {}, child: const Text('首页')),
                      TextButton(onPressed: () {}, child: const Text('动态')),
                    ],
                  ),
                ),
                Expanded(child: _Feed(items, onLoadMore: onLoadMore)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void focused(WidgetTester tester, String id) {
    final card = find.byWidgetPredicate(
      (w) => w is TvDynamicCard && w.item.idStr == id,
    );
    final bounds = tester.getRect(card);
    final ringCenter = tester.getCenter(ring);
    final actual = tester
        .widgetList<TvDynamicCard>(find.byType(TvDynamicCard))
        .where(
          (candidate) =>
              tester.getRect(find.byWidget(candidate)).contains(ringCenter),
        )
        .map((candidate) => candidate.item.idStr)
        .toList();
    expect(
      bounds.contains(ringCenter),
      isTrue,
      reason:
          'focus should remain on card $id, actual visible targets: $actual',
    );
    expect(tester.getSize(ring).width, closeTo(bounds.width, .1));
  }

  testWidgets('动态按整卡横移，确认进入内容，返回仍在原卡', (tester) async {
    await mount(tester, List.generate(14, post));
    focused(tester, '0');
    await key(tester, .arrowRight);
    focused(tester, '1');
    await key(tester, .arrowDown);
    focused(tester, '5');
    await key(tester, .arrowDown);
    focused(tester, '9');
    await key(tester, .arrowUp);
    focused(tester, '5');
    await key(tester, .select);
    expect(find.text('详情 5'), findsOneWidget);
    await key(tester, .escape);
    focused(tester, '5');
    await key(tester, .arrowRight);
    focused(tester, '6');
  });

  testWidgets('菜单按键打开次要操作，关闭后继续浏览相邻动态', (tester) async {
    await mount(tester, List.generate(6, post));
    await key(tester, .arrowRight);
    focused(tester, '1');
    await key(tester, .contextMenu);
    expect(find.text('动态操作'), findsOneWidget);
    expect(find.text('查看详情与评论'), findsOneWidget);
    expect(find.text('转发'), findsOneWidget);
    await key(tester, .escape);
    focused(tester, '1');
    await key(tester, .arrowRight);
    focused(tester, '2');
  });

  testWidgets('卡片声明单一焦点，子按钮仍保留触摸操作', (tester) async {
    var opened = 0, menu = 0, touched = 0;
    TvSettings.enabled.value = true;
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Material(
          child: Center(
            child: SizedBox(
              width: 300,
              height: 240,
              child: TvCard(
                onActivate: () => opened++,
                onMenu: () => menu++,
                child: Column(
                  children: [
                    TextButton(
                      onPressed: () => touched++,
                      child: const Text('子操作'),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await key(tester, .select);
    expect(opened, 1);
    expect(touched, 0);
    await key(tester, .contextMenu);
    expect(menu, 1);
    await tester.tap(find.text('子操作'));
    await tester.pumpAndSettle();
    expect(touched, 1);
  });

  testWidgets('隐藏折叠项不占网格位置，尾部仍触发加载', (tester) async {
    final items = List.generate(6, post);
    items[1].visible = false;
    items[5].visible = false;
    var loads = 0;
    await mount(tester, items, onLoadMore: () => loads++);
    expect(find.byType(TvCard), findsNWidgets(4));
    expect(loads, greaterThan(0));
    await key(tester, .arrowRight);
    focused(tester, '2');
    await key(tester, .arrowRight);
    focused(tester, '3');
    await key(tester, .arrowRight);
    focused(tester, '4');
  });

  for (final size in [
    const Size(640, 480),
    const Size(960, 540),
    const Size(1280, 720),
    const Size(1920, 1080),
  ]) {
    testWidgets('大屏 ${size.width} 宽使用四列等高卡片', (tester) async {
      final items = List.generate(
        10,
        (i) =>
            post(i, type: i.isEven ? 'DYNAMIC_TYPE_AV' : 'DYNAMIC_TYPE_WORD'),
      );
      await mount(tester, items, size: size);
      final first = tester.getRect(find.byType(TvDynamicCard).at(0));
      final last = tester.getRect(find.byType(TvDynamicCard).at(3));
      expect(last.top, first.top);
      expect(last.right, closeTo(size.width - 16, .1));
      expect(first.width, closeTo(last.width, .1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('9 项上下往返后可横移到新列', (tester) async {
    await mount(tester, List.generate(9, post));
    await key(tester, .arrowDown);
    focused(tester, '4');
    await key(tester, .arrowDown);
    focused(tester, '8');
    await key(tester, .arrowUp);
    focused(tester, '4');
    await key(tester, .arrowRight);
    focused(tester, '5');
  });

  testWidgets('10 项短末行保持目标列并可往返', (tester) async {
    await mount(tester, List.generate(10, post));
    for (var i = 0; i < 3; i++) {
      await key(tester, .arrowRight);
    }
    focused(tester, '3');
    await key(tester, .arrowDown);
    focused(tester, '7');
    await key(tester, .arrowDown);
    focused(tester, '9');
    await key(tester, .arrowUp);
    focused(tester, '7');
    await key(tester, .arrowDown);
    focused(tester, '9');
    await key(tester, .arrowLeft);
    focused(tester, '8');
    await key(tester, .arrowUp);
    focused(tester, '4');
    await key(tester, .arrowDown);
    focused(tester, '8');
  });

  testWidgets('13 项滚动到末行后重复下键不越界且可回上一行', (tester) async {
    await mount(tester, List.generate(13, post));
    for (var i = 0; i < 3; i++) {
      await key(tester, .arrowDown);
    }
    focused(tester, '12');
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    expect(scrollable.position.pixels, greaterThan(0));
    await key(tester, .arrowDown);
    focused(tester, '12');
    await key(tester, .arrowUp);
    focused(tester, '8');
  });

  testWidgets('加大字体、长标题和转发卡片无溢出，可生成布局预览', (tester) async {
    final items = List.generate(9, post);
    items[0].type = 'DYNAMIC_TYPE_FORWARD';
    items[0].orig = post(100, type: 'DYNAMIC_TYPE_AV');
    items[1].modules.moduleDynamic!.desc!.text = List.filled(
      60,
      '很长的动态内容',
    ).join();
    items[1].modules.moduleAuthor!
      ..name = List.filled(20, '长名字').join()
      ..pubTime = '这是一个很长的发布时间说明';
    await mount(tester, items, textScale: 1.5);
    expect(find.text('视频 100：一次新的发现'), findsOneWidget);
    expect(tester.takeException(), isNull);
    const preview = String.fromEnvironment('TV_PREVIEW_DIR');
    if (preview.isNotEmpty) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('preview')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$preview/dynamics.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });

  testWidgets('关闭遥控支持立即恢复普通动态和互动按钮', (tester) async {
    await mount(tester, [post(0)]);
    expect(find.byType(TvDynamicGrid), findsOneWidget);
    TvSettings.enabled.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(TvDynamicGrid), findsNothing);
    expect(find.byType(TvCard), findsNothing);
    expect(find.byType(TextButton), findsAtLeastNWidgets(5));
    expect(tester.takeException(), isNull);
  });
}
