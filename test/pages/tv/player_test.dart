import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/section.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliPlus/pages/tv/episodes.dart';
import 'package:PiliPlus/pages/tv/home.dart';
import 'package:PiliPlus/pages/tv/library.dart';
import 'package:PiliPlus/pages/tv/player.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'home_test.dart' show clips, focused, press;
import 'library_test.dart' show browse, highlighted;

class _FakeController extends Fake implements PlPlayerController {
  @override
  bool get isLive => false;
}

class _Playback {
  var playing = true;
  var toggles = 0;
  var danmaku = true;
  var quality = 0;
  var speed = 1.0;
  var exits = 0;
  var failed = false;
  var position = const Duration(seconds: 34);
  final seeks = <Duration>[];
  final changed = <int>[];
  TvEpisodes? episodes;

  Widget player({bool live = false, int? seconds}) => StatefulBuilder(
    builder: (context, setState) => TvPlayer(
      title: '电视测试',
      ready: !failed,
      failed: failed,
      playing: playing,
      live: live,
      episodes: episodes,
      onEpisode: (item) => setState(() {
        changed.add(item.cid!);
        episodes = TvEpisodes(episodes!.items, item.cid!);
      }),
      position: position,
      duration: const Duration(seconds: 120),
      step: seconds == null
          ? const Duration(seconds: 10)
          : Duration(seconds: seconds),
      danmaku: danmaku,
      qualities: const ['720P', '1080P'],
      quality: quality,
      speed: speed,
      speeds: const [0.5, 1, 1.5, 2],
      onSeek: (target) => setState(() {
        position = target;
        seeks.add(target);
      }),
      onToggle: () => setState(() {
        toggles++;
        playing = !playing;
      }),
      onDanmaku: () => setState(() => danmaku = !danmaku),
      onQuality: (index) => setState(() => quality = index),
      onSpeed: (value) => setState(() => speed = value),
      onRetry: () => setState(() => failed = false),
      onExit: () => exits++,
      child: const SizedBox.expand(),
    ),
  );
}

void main() {
  test('合集保留当前视频的分P，去掉重复和无效分集，番剧使用展示标题', () {
    final data = VideoDetailData(
      cid: 11,
      pages: [
        Part(cid: 11, part: '上'),
        Part(cid: 12, part: '下'),
      ],
      ugcSeason: UgcSeason(
        sections: [
          SectionItem(episodes: [EpisodeItem(cid: 10), EpisodeItem(cid: 11)]),
          SectionItem(
            episodes: [
              EpisodeItem(cid: 12),
              EpisodeItem(cid: 13),
              EpisodeItem(),
            ],
          ),
        ],
      ),
    );
    final episodes = TvEpisodes.ugc(data, 12);
    expect(episodes.items.map((item) => item.cid), [10, 11, 12, 13]);
    expect(episodes.index, 2);
    expect(episodes.label(2), contains('下'));
    expect(TvEpisodes.ugc(data, 99).available, isFalse);
    final pgcItems = TvEpisodes([pgc.EpisodeItem(cid: 1, showTitle: '开端')], 1);
    expect(pgcItems.label(0), contains('开端'));
    expect(pgcItems.hasNext, isFalse);
  });

  testWidgets('选集面板独占方向键，滚动到当前集，下一集不绕回', (tester) async {
    final playback = _Playback()
      ..episodes = TvEpisodes([
        for (var id = 1; id <= 30; id++) Part(cid: id, part: '第$id段'),
      ], 28);
    await tester.pumpWidget(MaterialApp(home: playback.player()));
    await tester.pumpAndSettle();
    await press(tester, .arrowDown);
    for (var step = 0; step < 3; step++) {
      await press(tester, .arrowRight);
    }
    await press(tester, .select);
    expect(tester.getRect(find.text('28  第28段')).bottom, lessThan(600));
    await press(tester, .arrowLeft);
    await press(tester, .arrowDown);
    await press(tester, .goBack);
    expect(playback.changed, isEmpty);
    expect(playback.seeks, isEmpty);
    await press(tester, .enter);
    await press(tester, .arrowDown);
    await press(tester, .select);
    expect(playback.changed, [29]);
    await press(tester, .arrowRight);
    await tester.sendKeyDownEvent(.enter);
    await tester.sendKeyRepeatEvent(.enter);
    await tester.sendKeyUpEvent(.enter);
    await tester.pumpAndSettle();
    expect(playback.changed, [29, 30]);
    expect(find.text('下一集'), findsNothing);
    expect(find.textContaining('第30段'), findsOneWidget);
    expect(
      tester.widget<TvHighlight>(find.widgetWithText(TvHighlight, '选集')).active,
      isTrue,
    );
    await press(tester, .goBack);
    expect(find.text('选集'), findsNothing);
  });

  for (final destination in [TvDestination.later, TvDestination.live]) {
    testWidgets('${destination.label}选择第二张、重试、切画质、返回原卡片', (tester) async {
      final live = destination == .live;
      final playback = _Playback()..failed = true;
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: TvHome(
            onExit: () {},
            load: (_, _) async => clips(1, 9),
            needsLogin: (_) => false,
            loadLibrary: (query, _, _) async => TvPage([
              for (var id = 1; id <= 3; id++)
                if (query.destination == .live)
                  TvEntry(name: '房间$id')..roomId = id
                else
                  TvEntry(name: '待看$id', later: true)..aid = id,
            ], more: false),
            open: (context, video, active) async {
              opened.add(tvItemId(video)!);
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      playback.player(live: (video as TvEntry).roomId != null),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, .arrowLeft);
      for (var step = 0; step < destination.index; step++) {
        await press(tester, .arrowDown);
      }
      await press(tester, .enter);
      await press(tester, .arrowRight);
      await press(tester, .select);
      final id = live ? 'live2' : 'av2';
      expect(opened, [id]);
      await press(tester, .enter);
      expect(playback.failed, isFalse);
      await press(tester, .arrowRight);
      expect(playback.seeks, hasLength(live ? 0 : 1));
      await press(tester, .arrowUp);
      await press(tester, .select);
      await press(tester, .arrowDown);
      await press(tester, .enter);
      expect(playback.quality, 1);
      await press(tester, .arrowRight);
      await press(tester, .select);
      expect(playback.danmaku, isFalse);
      await press(tester, .goBack);
      await press(tester, .goBack);
      expect(
        tester.widget<Semantics>(find.byKey(ValueKey(id))).properties.focused,
        isTrue,
      );
      expect(playback.exits, 1);
    });
  }

  testWidgets('历史中同号直播与分P点播往返，续播、禁跳与原卡片焦点互不串用', (tester) async {
    addTearDown(Get.reset);
    final live = _Playback();
    final video = _Playback();
    final history = [
      HistoryItemModel(
        history: History(business: 'live', oid: 101),
        liveStatus: 1,
      ),
      HistoryItemModel(
        history: History(business: 'archive', oid: 101, page: 2, cid: 33),
        progress: 40,
      ),
    ];
    await tester.pumpWidget(
      GetMaterialApp(
        home: TvHome(
          onExit: () {},
          load: (_, _) async => clips(1, 6),
          needsLogin: (_) => false,
          loadLibrary: (query, _, _) async {
            expect(query.destination, TvDestination.history);
            return TvPage([
              for (final item in history) ?TvEntry.history(item),
            ], more: false);
          },
        ),
        getPages: [
          GetPage(name: '/liveRoom', page: () => live.player(live: true)),
          GetPage(
            name: '/videoV',
            page: () {
              video.position = Duration(
                milliseconds: Get.arguments['progress'] as int,
              );
              return video.player();
            },
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await browse(tester, .history);
    expect(highlighted(tester, 'live101'), isTrue);
    await press(tester, .select);
    expect(Get.currentRoute, '/liveRoom');
    expect(Get.arguments, 101);
    await press(tester, .arrowRight);
    await press(tester, .goBack);
    expect(highlighted(tester, 'live101'), isTrue);
    await press(tester, .arrowRight);
    await press(tester, .enter);
    expect(Get.currentRoute, '/videoV');
    expect(Get.arguments['cid'], 33);
    await press(tester, .select);
    expect(find.text('00:40 / 02:00'), findsOneWidget);
    await press(tester, .arrowRight);
    expect(video.playing, isFalse);
    expect(find.text('00:50 / 02:00'), findsOneWidget);
    await tester.sendKeyDownEvent(.arrowLeft);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.arrowLeft);
    await tester.sendKeyUpEvent(.arrowLeft);
    await tester.pumpAndSettle();
    expect(highlighted(tester, 'av101-33'), isTrue);
    await press(tester, .arrowLeft);
    await press(tester, .select);
    expect(Get.currentRoute, '/liveRoom');
    expect(Get.arguments, 101);
    await press(tester, .arrowLeft);
    await press(tester, .arrowUp);
    expect(find.textContaining('倍速'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await press(tester, .goBack);
    expect(Get.currentRoute, '/liveRoom');
    await press(tester, .goBack);
    expect(highlighted(tester, 'live101'), isTrue);
    expect(live.seeks, isEmpty);
    expect(video.seeks, [const Duration(seconds: 50)]);
    expect((live.exits, video.exits), (2, 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final systemBack in [false, true]) {
    testWidgets('打开控制栏同帧按${systemBack ? '系统返回' : 'goBack'}只收起控制栏', (
      tester,
    ) async {
      addTearDown(Get.reset);
      final playback = _Playback();
      await tester.pumpWidget(
        GetMaterialApp(
          home: TvHome(onExit: () {}, load: (_, _) async => clips(1, 6)),
          getPages: [GetPage(name: '/videoV', page: playback.player)],
        ),
      );
      await tester.pumpAndSettle();
      await press(tester, .select);
      expect(Get.currentRoute, '/videoV');
      await tester.sendKeyEvent(.arrowUp);
      if (systemBack) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      }
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/videoV');
      expect(playback.exits, 0);
      expect(find.text('画质 720P'), findsNothing);
      await press(tester, .enter);
      expect(playback.toggles, 1);
      await tester.sendKeyDownEvent(.arrowRight);
      await press(tester, .goBack);
      expect(playback.exits, 1);
      expect(Get.currentRoute, '/');
      await tester.sendKeyRepeatEvent(.arrowRight);
      await tester.sendKeyUpEvent(.arrowRight);
      await tester.pumpAndSettle();
      expect(focused(tester, 1), isTrue);
      expect(playback.seeks, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('画质列表的旧下键不能在返回画面后重新打开控制栏', (tester) async {
    final playback = _Playback();
    await tester.pumpWidget(MaterialApp(home: playback.player()));
    await tester.pumpAndSettle();
    await press(tester, .arrowUp);
    await press(tester, .select);
    await tester.sendKeyDownEvent(.arrowDown);
    await tester.pumpAndSettle();
    await press(tester, .goBack);
    await press(tester, .goBack);
    await tester.sendKeyRepeatEvent(.arrowDown);
    await tester.sendKeyUpEvent(.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('画质 720P'), findsNothing);
    expect(playback.quality, 0);
    await press(tester, .arrowDown);
    expect(find.text('画质 720P'), findsOneWidget);
  });

  testWidgets('预览切到控制栏后旧右键不移动按钮，重新按住可连续移动', (tester) async {
    final playback = _Playback();
    await tester.pumpWidget(MaterialApp(home: playback.player()));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(.arrowRight);
    await tester.sendKeyEvent(.arrowUp);
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.sendKeyUpEvent(.arrowRight);
    await tester.pumpAndSettle();
    expect(playback.seeks, isEmpty);
    await press(tester, .select);
    expect(find.text('画质'), findsOneWidget);
    await press(tester, .goBack);
    await tester.sendKeyDownEvent(.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.sendKeyUpEvent(.arrowRight);
    await press(tester, .select);
    expect(find.text('倍速'), findsOneWidget);
    await press(tester, .goBack);
  });

  testWidgets('选片到播放，暂停跳转、画质、弹幕、倍速和逐层返回', (tester) async {
    final playback = _Playback();
    var desktop = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvHome(
          onExit: () => desktop++,
          load: (feed, page) async => clips(page * 9 + 1, 9),
          open: (context, item, isActive) async {
            await Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => playback.player()),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowRight);
    for (var row = 0; row < 12; row++) {
      await press(tester, .arrowDown);
    }
    expect(focused(tester, 38), isTrue);
    await press(tester, .enter);
    expect(
      tester.getSize(find.byType(TvPlayer)),
      tester.view.physicalSize / tester.view.devicePixelRatio,
    );
    await tester.sendKeyDownEvent(.select);
    await tester.sendKeyRepeatEvent(.select);
    await tester.sendKeyUpEvent(.select);
    await tester.pumpAndSettle();
    expect(playback.toggles, 1);
    await press(tester, .arrowRight);
    expect(playback.seeks.single.inSeconds, 44);
    expect(playback.playing, isFalse);
    expect(find.text('00:44 / 02:00'), findsOneWidget);
    await press(tester, .arrowDown);
    await press(tester, .select);
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    expect(playback.seeks, hasLength(1));
    await press(tester, .enter);
    expect(playback.quality, 1);
    expect(find.text('画质 1080P'), findsOneWidget);
    await press(tester, .arrowRight);
    await press(tester, .select);
    expect(playback.danmaku, isFalse);
    await press(tester, .arrowRight);
    await press(tester, .select);
    await press(tester, .arrowDown);
    await press(tester, .select);
    expect(playback.speed, 1.5);
    expect(playback.playing, isFalse);
    await press(tester, .enter);
    await press(tester, .arrowUp);
    await tester.sendKeyDownEvent(.goBack, physicalKey: .escape);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.goBack, physicalKey: .escape);
    await tester.sendKeyUpEvent(.goBack, physicalKey: .escape);
    await tester.pumpAndSettle();
    expect(playback.speed, 1.5);
    expect(find.text('倍速 1.5×'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('倍速 1.5×'), findsNothing);
    expect(playback.exits, 0);
    await press(tester, .enter);
    expect(playback.playing, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(playback.exits, 1);
    expect(focused(tester, 38), isTrue);
    await press(tester, .goBack);
    expect(desktop, 0);
    await press(tester, .goBack);
    expect(desktop, 1);
  });

  testWidgets('自定义步长，长按松开仅提交一次，限制在首尾', (tester) async {
    final playback = _Playback();
    await tester.pumpWidget(MaterialApp(home: playback.player(seconds: 15)));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(.arrowRight);
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.pump();
    expect(find.text('01:04 / 02:00'), findsOneWidget);
    expect(playback.seeks, isEmpty);
    await tester.sendKeyUpEvent(.arrowRight);
    await tester.pumpAndSettle();
    expect(playback.seeks.single.inSeconds, 64);
    expect(playback.playing, isTrue);
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowLeft,
    ]) {
      await tester.sendKeyDownEvent(key);
      for (var count = 0; count < 9; count++) {
        await tester.sendKeyRepeatEvent(key);
      }
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
    }
    expect(playback.seeks.map((value) => value.inSeconds), [64, 120, 0]);
  });

  testWidgets('打开控制栏和进入后台都取消未提交的跳转', (tester) async {
    final playback = _Playback();
    await tester.pumpWidget(MaterialApp(home: playback.player()));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(.arrowLeft);
    await press(tester, .arrowUp);
    await tester.sendKeyUpEvent(.arrowLeft);
    await press(tester, .goBack);
    await tester.sendKeyDownEvent(.arrowRight);
    tester.binding.handleAppLifecycleStateChanged(.inactive);
    tester.binding.handleAppLifecycleStateChanged(.resumed);
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.sendKeyUpEvent(.arrowRight);
    await tester.pumpAndSettle();
    expect(playback.seeks, isEmpty);
    await press(tester, .arrowLeft);
    expect(playback.seeks.single.inSeconds, 24);
  });

  testWidgets('直播不响应跳转，不显示进度和倍速，媒体键不被拦截', (tester) async {
    final playback = _Playback();
    var mediaEvents = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Focus(
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent && event.logicalKey == .mediaPlayPause) {
              mediaEvents++;
            }
            return .ignored;
          },
          child: playback.player(live: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(.mediaPlayPause, physicalKey: .space);
    expect(mediaEvents, 1);
    expect(playback.toggles, 0);
    await press(tester, .select);
    await press(tester, .arrowRight);
    await press(tester, .arrowLeft);
    expect(playback.seeks, isEmpty);
    await press(tester, .arrowUp);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('倍速'), findsNothing);
    expect(find.text('直播'), findsOneWidget);
    expect(playback.playing, isFalse);
  });

  testWidgets('加载失败可重试，启动弹窗优先，关闭后恢复焦点', (tester) async {
    final playback = _Playback()..failed = true;
    await tester.pumpWidget(MaterialApp(home: playback.player()));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(TvPlayer));
    final answer = showTvChoices(context, '发现新版本', ['稍后再说', '查看更新']);
    await tester.pumpAndSettle();
    await press(tester, .select);
    expect(await answer, 0);
    expect(playback.failed, isTrue);
    await press(tester, .select);
    expect(playback.failed, isFalse);
    expect(playback.toggles, 0);
    await press(tester, .enter);
    expect(playback.toggles, 1);
  });

  testWidgets('非电视原键盘回车保留跳过片段和发弹幕行为', (tester) async {
    var skip = true;
    var sent = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerFocus(
          plPlayerController: _FakeController(),
          onSendDanmaku: () => sent++,
          onSkipSegment: () => skip,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .enter);
    expect(sent, 0);
    skip = false;
    await press(tester, .enter);
    expect(sent, 1);
  });
}
