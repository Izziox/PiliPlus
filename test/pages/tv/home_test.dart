import 'dart:async';

import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/tv/home.dart';
import 'package:PiliPlus/pages/tv/mode.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class ClipItem extends BaseVideoItemModel {
  ClipItem(int number) {
    aid = cid = number;
    title = '视频 $number';
    bvid = 'BV$number';
  }
}

List<ClipItem> clips(int start, int count) =>
    List.generate(count, (index) => ClipItem(start + index));

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key, physicalKey: key == .goBack ? .escape : null);
  await tester.pumpAndSettle();
}

bool focused(WidgetTester tester, int number) => tester
    .widget<Semantics>(find.byKey(ValueKey('BV$number')))
    .properties
    .focused!;

void main() {
  test('自动模式只看电视特征，手动开关优先', () {
    expect(TvMode.auto.enabled({'television': true}), isTrue);
    expect(TvMode.auto.enabled({'leanback': true}), isTrue);
    expect(TvMode.auto.enabled({'touchscreen': false}), isFalse);
    expect(TvMode.on.enabled({}), isTrue);
    expect(TvMode.off.enabled({'leanback': true}), isFalse);
  });

  testWidgets('无触屏方向键提示可取消，手动入口和触摸仍可用', (tester) async {
    var taps = 0;
    var enabled = 0;
    var settings = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: TvShortcut(
            prompt: true,
            enable: () => enabled++,
            settings: () => settings++,
            child: TextButton(onPressed: () => taps++, child: const Text('首页')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowRight);
    expect(find.text('开启电视模式？'), findsOneWidget);
    await press(tester, .arrowDown);
    await press(tester, .select);
    expect(enabled, 0);
    await press(tester, .arrowUp);
    await press(tester, .enter);
    expect(settings, 1);
    await tester.tap(find.text('首页'));
    expect(taps, 1);
  });

  testWidgets('首次按键可启用，误报触屏可选模式', (tester) async {
    for (final prompt in [true, false]) {
      var enabled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: TvShortcut(
            key: ValueKey(prompt),
            prompt: prompt,
            enable: () => enabled = true,
            settings: () => enabled = true,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, .arrowDown);
      expect(find.text(prompt ? '开启电视模式？' : '确定 · 电视模式'), findsOneWidget);
      await press(tester, .enter);
      expect(enabled, isTrue);
    }
  });

  testWidgets('遥控开启后直接选片，模式面板关闭后方向键回到原卡片', (tester) async {
    var enabled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => enabled
              ? TvHome(onExit: () {}, load: (_, _) async => clips(1, 9))
              : TvShortcut(
                  prompt: true,
                  enable: () => setState(() => enabled = true),
                  settings: () {},
                  child: const SizedBox.expand(),
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowDown);
    await press(tester, .select);
    expect(focused(tester, 1), isTrue);
    await press(tester, .arrowRight);
    expect(focused(tester, 2), isTrue);
    await press(tester, .goBack);
    await press(tester, .arrowDown);
    await press(tester, .arrowDown);
    await press(tester, .enter);
    expect(find.text('自动'), findsOneWidget);
    await press(tester, .arrowDown);
    await press(tester, .escape);
    expect(find.text('自动'), findsNothing);
    await press(tester, .arrowRight);
    expect(focused(tester, 2), isTrue);
  });

  testWidgets('横屏尺寸变化后跨页焦点仍完整可见', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (_, page) async => clips(page * 9 + 1, 9),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var row = 0; row < 6; row++) {
      await press(tester, .arrowDown);
    }
    for (final size in const [
      Size(1280, 720),
      Size(1280, 600),
      Size(1920, 1080),
      Size(960, 540),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(GridView));
      final card = tester.getRect(find.byKey(const ValueKey('BV19')));
      expect(focused(tester, 19), isTrue);
      expect(card.top, greaterThanOrEqualTo(viewport.top - 0.01));
      expect(card.bottom, lessThanOrEqualTo(viewport.bottom + 0.01));
    }
  });

  testWidgets('弹窗和后台打断长按，同层可持续滚动，恢复时须重新按下', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(onExit: () {}, load: (_, _) async => clips(1, 18)),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(TvHome));
    showTvChoices(context, '发现新版本', ['稍后再说', '查看更新']);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(.arrowDown);
    await press(tester, .goBack);
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.sendKeyUpEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 1), isTrue);

    await tester.sendKeyDownEvent(.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 7), isTrue);
    tester.binding.handleAppLifecycleStateChanged(.inactive);
    tester.binding.handleAppLifecycleStateChanged(.resumed);
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.sendKeyUpEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 7), isTrue);

    await tester.sendKeyDownEvent(.arrowDown);
    await tester.pumpAndSettle();
    showTvChoices(context, '发现新版本', ['关闭']);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.sendKeyUpEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 10), isTrue);
  });

  testWidgets('推荐整页重复时跳到下一页，保留待移动列', (tester) async {
    final pages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (_, page) async {
            pages.add(page);
            return clips(page < 2 ? 1 : 4, 3);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    expect(pages, [0, 1, 2]);
    expect(focused(tester, 5), isTrue);
    expect(find.text('5 / 6'), findsOneWidget);
  });

  testWidgets('跳过整页重复后断网，重试只请求失败页', (tester) async {
    final pages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (_, page) async {
            pages.add(page);
            if (page == 2 && pages.length == 3) throw StateError('断网');
            return clips(page < 2 ? 1 : 4, 3);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowRight);
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .enter);
    expect(pages, [0, 1, 2, 2]);
    expect(focused(tester, 6), isTrue);
  });

  testWidgets('推荐连续无新增只取五页，手动继续从下一页开始', (tester) async {
    final pages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (_, page) async {
            pages.add(page);
            return page == 3 ? [] : clips(page < 6 ? 1 : 4, 3);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.sendKeyUpEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(pages, [0, 1, 2, 3, 4, 5]);
    expect(find.text('视频 1'), findsOneWidget);
    await press(tester, .select);
    expect(pages.last, 6);
    expect(focused(tester, 4), isTrue);
  });

  testWidgets('焦点跨过三屏和分页，长按确定只打开一次，返回原卡片、侧栏、桌面', (tester) async {
    final pages = <int>[];
    final opened = <int>[];
    var exits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () => exits++,
          load: (feed, page) async {
            pages.add(page);
            return clips(page * 12 + 1, 12);
          },
          open: (context, video, isActive) async {
            opened.add(video.aid!);
            await Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    TvRemote(onKey: (_) {}, child: const SizedBox.expand()),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(focused(tester, 1), isTrue);
    await press(tester, .arrowRight);
    for (var row = 1; row <= 15; row++) {
      await press(tester, .arrowDown);
      final number = 2 + row * 3;
      expect(focused(tester, number), isTrue);
      expect(
        tester
            .getRect(find.byType(GridView))
            .contains(tester.getCenter(find.text('视频 $number'))),
        isTrue,
      );
    }
    expect(pages, [0, 1, 2, 3]);
    final position = tester.getRect(find.text('视频 47'));
    await tester.sendKeyDownEvent(.select);
    await tester.sendKeyRepeatEvent(.select);
    await tester.sendKeyUpEvent(.select);
    await tester.pumpAndSettle();
    expect(opened, [47]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(focused(tester, 47), isTrue);
    expect(tester.getRect(find.text('视频 47')), position);
    await press(tester, .goBack);
    expect(exits, 0);
    expect(focused(tester, 47), isFalse);
    await press(tester, .goBack);
    expect(exits, 1);
  });

  testWidgets('首次空列表和分页错误能重试，末行与待加载时保留焦点', (tester) async {
    var first = true;
    var failed = false;
    final pageResult = Completer<List<ClipItem>>();
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (feed, page) async {
            if (first) {
              first = false;
              return [];
            }
            if (page == 0) return clips(1, 5);
            if (!failed) {
              failed = true;
              throw StateError('断网');
            }
            return pageResult.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .enter);
    await press(tester, .arrowRight);
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    expect(focused(tester, 5), isTrue);
    await press(tester, .arrowDown);
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .select);
    await press(tester, .goBack);
    pageResult.complete(clips(6, 5));
    await tester.pumpAndSettle();
    expect(focused(tester, 5), isFalse);
    await press(tester, .arrowRight);
    expect(focused(tester, 5), isTrue);
    await press(tester, .arrowDown);
    expect(focused(tester, 8), isTrue);
  });

  testWidgets('等待分集时返回，迟到的结果不能再启动播放', (tester) async {
    final pending = Completer<void>();
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (feed, page) async => clips(1, 4),
          open: (context, video, isActive) async {
            await pending.future;
            if (isActive()) opened = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .select);
    await press(tester, .goBack);
    await press(tester, .arrowRight);
    await press(tester, .arrowRight);
    pending.complete();
    await tester.pumpAndSettle();
    expect(opened, isFalse);
    expect(focused(tester, 2), isTrue);
  });

  testWidgets('栏目切换与刷新按标识恢复，移除后选择最近项', (tester) async {
    final popular = [
      clips(1, 6),
      [ClipItem(2), ClipItem(1), ClipItem(3)],
      [ClipItem(8)],
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () {},
          load: (feed, page) async =>
              feed == .popular ? popular.removeAt(0) : clips(30, 6),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowUp);
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    await press(tester, .arrowRight);
    expect(focused(tester, 2), isTrue);
    for (final expected in [2, 8]) {
      await press(tester, .goBack);
      await press(tester, .arrowDown);
      await press(tester, .enter);
      expect(focused(tester, expected), isTrue);
    }
  });
}
