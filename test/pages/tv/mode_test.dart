import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/live_room/view.dart';
import 'package:PiliPlus/pages/tv/playback.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image_ce/cached_network_image.dart'
    show BaseCacheManager;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Cache extends Fake implements BaseCacheManager {}

class _NetworkVideo extends VideoDetailController {
  @override
  Future<bool> get networkIsWiFi async => true;
}

class _RecordingVideo extends _NetworkVideo {
  final opens =
      <({bool Function() current, Completer<void> result, bool? autoplay})>[];

  @override
  Future<void> openVideoSource({
    bool? autoplay,
    required bool autoFullScreenFlag,
    bool Function()? isCurrent,
  }) {
    final result = Completer<void>();
    opens.add((current: isCurrent!, result: result, autoplay: autoplay));
    return result.future;
  }
}

class _Room extends LiveRoomController {
  _Room(super.heroTag);

  @override
  Future<void> queryLiveUrl({bool autoFullScreenFlag = false}) async {}
}

enum _DetailTiming { beforePush, duringVideo, afterPop }

class _StreamRoom extends LiveRoomController {
  _StreamRoom(super.heroTag);

  final opens = <Completer<void>>[];

  @override
  Future<void> playerInit({
    bool autoplay = true,
    bool autoFullScreenFlag = false,
  }) {
    final open = Completer<void>();
    opens.add(open);
    return open.future;
  }
}

Map<String, dynamic> _playInfo({bool empty = false}) {
  final codec = {
    'current_qn': 10000,
    'accept_qn': [10000],
    'base_url': '/live',
    'url_info': [
      {'host': 'https://example.invalid', 'extra': ''},
    ],
  };
  final format = {
    'codec': [codec],
  };
  final stream = {
    'format': [format],
  };
  return {
    'code': 0,
    'data': {
      'room_id': 101,
      'live_status': 1,
      'playurl_info': {
        'playurl': {
          'stream': [if (!empty) stream],
        },
      },
    },
  };
}

class _VideoPage extends StatefulWidget {
  const _VideoPage();

  @override
  State<_VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<_VideoPage> {
  final player = PlPlayerController.getInstance();

  @override
  void initState() {
    super.initState();
    PlPlayerController.setPlayCallBack(
      player.play,
      playOwner: (tag: 'video', type: null),
    );
    videoPlayerServiceHandler!.onVideoDetailChange(
      Part(duration: 120),
      2,
      'video',
    );
    Future.microtask(() {
      if (mounted) player.dataStatus.value = .loaded;
    });
  }

  @override
  void dispose() {
    videoPlayerServiceHandler!.onVideoDetailDispose('video');
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: player.onPopInvokedWithResult,
    child: const SizedBox.expand(),
  );
}

enum _Source {
  history('历史'),
  later('稍后再看'),
  favorites('收藏');

  const _Source(this.label);
  final String label;
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key, physicalKey: key == .goBack ? .escape : null);
  await tester.pumpAndSettle();
}

bool highlighted(WidgetTester tester, String label) {
  final ring = find.byKey(const ValueKey('tv-focus'));
  return ring.evaluate().isNotEmpty &&
      tester.getRect(ring).contains(tester.getCenter(find.text(label)));
}

Future<int?> choices(BuildContext context, String title, List<String> values) =>
    showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final (index, label) in values.indexed)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, index),
              child: Text(label),
            ),
        ],
      ),
    );

// Only stub the list data. Use the normal tap actions, routes and detail pages.
Widget _grid({bool live = false, _Source? source}) {
  Widget tile(String name, VoidCallback action) => InkWell(
    onTap: action,
    child: Center(child: Text(name)),
  );
  Widget grid(List<Widget> children) =>
      Material(child: GridView.count(crossAxisCount: 4, children: children));
  Widget videos() => grid([
    if (source != null)
      tile(
        'av101-33',
        () => PageUtils.toVideoPage(
          aid: 101,
          cid: 33,
          progress: switch (source) {
            .history => 40000,
            .later => 0,
            _ => null,
          },
          extraArguments: source == .later ? const {'viewLater': true} : null,
        ),
      )
    else if (live)
      tile('live100', () => PageUtils.toLiveRoom(100))
    else
      for (final id in [101, 102])
        VideoCardV(
          videoItem: RcmdVideoItemModel.fromJson({
            'id': id,
            'bvid': 'BV$id',
            'cid': id,
            'title': 'BV$id',
            'goto': 'av',
            'pubdate': 1,
            'duration': 120,
            'owner': {'name': 'UP'},
            'stat': {'view': 42, 'danmaku': 2},
          }),
        ),
    if (live || source == .history)
      tile('live101', () => PageUtils.toLiveRoom(101)),
  ]);
  return source == .favorites
      ? grid([
          tile('folder1', () {}),
          tile('folder2', () => Get.to<void>(videos)),
        ])
      : videos();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-tv-test-');
    Hive.init(tempDir.path);
    await Accounts.init();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    await GStorage.localCache.putAll({
      LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
      LocalCacheKey.mixinKey: '',
    });
    ThemeUtils.darkTheme = ThemeData.dark();
    ThemeUtils.lightTheme = ThemeData.light();
    ThemeUtils.themeMode = .dark;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() => GStorage.setting.clear());
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(TvSettings.channel, null)
      ..setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('模拟 Android 特性，保存手动选择后重读，缺原生通道时仍能开启', () async {
    final features = <String, Object>{
      'touchscreen': false,
      'television': false,
      'leanback': false,
      'system': '测试系统',
      'abis': '测试架构',
    };
    messenger.setMockMethodCallHandler(TvSettings.channel, (call) async {
      expect(call.method, 'features');
      return features;
    });
    await TvSettings.init();
    expect(TvSettings.promptOnDirection, isTrue);
    expect(TvSettings.deviceInfo, '测试系统 · 测试架构');
    features['leanback'] = true;
    await TvSettings.init();
    expect(TvSettings.enabled.value, isTrue);
    await TvSettings.setMode(.off);
    await TvSettings.init();
    expect(TvSettings.enabled.value, isFalse);
    expect(TvSettings.promptOnDirection, isFalse);
    messenger.setMockMethodCallHandler(TvSettings.channel, null);
    await TvSettings.setMode(.on);
    await TvSettings.init();
    expect(TvSettings.enabled.value, isTrue);
    expect(TvSettings.deviceInfo, isNull);
    await TvSettings.setMode(.auto);
    expect(TvSettings.enabled.value, isFalse);
  });

  group('媒体服务', () {
    const wakelock =
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    late VideoPlayerServiceHandler handler;
    final seeks = <int>[];
    final pending = <(int, void Function(String))>[];
    final streams = <(int, void Function(Map<String, dynamic>))>[];
    final videos = <(int, void Function(Map<String, dynamic>))>[];

    setUpAll(() async {
      const client = MethodChannel(
        'com.ryanheise.audio_service.client.methods',
      );
      const platform = MethodChannel(
        'com.ryanheise.audio_service.handler.methods',
      );
      messenger
        ..setMockMethodCallHandler(client, (_) async => null)
        ..setMockMethodCallHandler(platform, (_) async => null);
      addTearDown(() {
        messenger
          ..setMockMethodCallHandler(client, null)
          ..setMockMethodCallHandler(platform, null);
        platform.setMethodCallHandler(null);
      });
      await AudioService.init(
        builder: BaseAudioHandler.new,
        config: const AudioServiceConfig(
          fastForwardInterval: Duration(seconds: 10),
          rewindInterval: Duration(seconds: 10),
        ),
        cacheManager: _Cache(),
      );
      Request();
      SmartDialog.config.toast = SmartConfigToast(
        displayType: .onlyRefresh,
        displayTime: const Duration(milliseconds: 64),
      );
    });

    setUp(() async {
      await TvSettings.setMode(.on);
      await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
      handler = VideoPlayerServiceHandler()
        ..onSeek = ((position) async => seeks.add(position.inSeconds));
      videoPlayerServiceHandler = handler;
      final stub = InterceptorsWrapper(
        onRequest: (options, request) {
          void reply(Map<String, dynamic> data) =>
              request.resolve(Response(requestOptions: options, data: data));
          if (options.path == Api.ugcUrl) {
            videos.add((int.parse('${options.queryParameters['cid']}'), reply));
            return;
          }
          if (options.path == Api.liveRoomInfo) {
            streams.add((options.queryParameters['room_id'] as int, reply));
            return;
          }
          if (options.path != Api.liveRoomInfoH5) {
            reply({'code': -1});
            return;
          }
          pending.add((
            options.queryParameters['room_id'] as int,
            (title) {
              reply({
                'code': 0,
                'data': {
                  'room_info': {'uid': 99, 'title': title},
                  'anchor_info': {
                    'base_info': {'uname': '测试主播', 'face': ''},
                  },
                  'watched_show': {'text_large': '观看人数'},
                },
              });
            },
          ));
        },
      );
      Request.dio.interceptors.insert(0, stub);
      addTearDown(() => Request.dio.interceptors.remove(stub));
      messenger.setMockMessageHandler(
        wakelock,
        (_) async => const StandardMessageCodec().encodeMessage([null]),
      );
    });

    tearDown(() async {
      PlPlayerController.instance?.dispose();
      messenger.setMockMessageHandler(wakelock, null);
      videoPlayerServiceHandler = null;
      handler.clear();
      pending.clear();
      streams.clear();
      videos.clear();
      seeks.clear();
      await TvSettings.setMode(.auto);
      await portraitUpMode();
    });

    Future<LiveRoomController> openRoom(WidgetTester tester) async {
      addTearDown(Get.reset);
      await tester.pumpWidget(
        GetMaterialApp(
          home: const SizedBox.shrink(),
          getPages: [
            GetPage(
              name: '/liveRoom',
              page: () => const SizedBox.shrink(),
              binding: BindingsBuilder<LiveRoomController>.put(
                () => _Room('room'),
                tag: 'room',
              ),
            ),
            GetPage(name: '/videoV', page: () => const SizedBox.shrink()),
          ],
        ),
      );
      Get.toNamed<void>('/liveRoom', arguments: 101);
      await tester.pumpAndSettle();
      final room = Get.find<LiveRoomController>(tag: 'room');
      PlPlayerController.setPlayCallBack(
        room.plPlayerController.play,
        playOwner: (tag: room.heroTag, type: null),
      );
      expect(pending.single.$1, 101);
      return room;
    }

    void pauseVideo() => handler.onUpdateState(
      .paused,
      false,
      false,
      position: const Duration(seconds: 40),
      speed: 1,
    );

    Future<List<int>> sendSeeks() async {
      seeks.clear();
      await handler.fastForward();
      await handler.rewind();
      await handler.seek(const Duration(seconds: 20));
      return seeks;
    }

    test('仅禁止电视直播跳转，保留播放、暂停和点播跳转', () async {
      final actions = <String>[];
      handler
        ..onPlay = (() async => actions.add('play'))
        ..onPause = (() async => actions.add('pause'))
        ..onVideoDetailChange(RoomInfoH5Data(), 1, 'live')
        ..onUpdateState(.playing, false, true, position: .zero, speed: 1);
      expect(await sendSeeks(), isEmpty);
      expect(
        handler.playbackState.value.systemActions,
        isNot(contains(MediaAction.seek)),
      );
      await handler.pause();
      await handler.play();
      expect(actions, ['pause', 'play']);
      handler.onVideoDetailChange(Part(duration: 120), 2, 'video');
      pauseVideo();
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.seek),
      );
      expect(await sendSeeks(), [50, 30, 20]);
      await TvSettings.setMode(.off);
      handler
        ..onVideoDetailChange(RoomInfoH5Data(), 3, 'other')
        ..onUpdateState(.playing, false, true, position: .zero, speed: 1);
      await handler.seek(const Duration(seconds: 5));
      expect(seeks.last, 5);
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.seek),
      );
    });

    testWidgets('退出直播后迟到的房间详情不覆盖点播媒体项和跳转', (tester) async {
      final room = await openRoom(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(room.isClosed, isTrue);
      handler.onVideoDetailDispose(room.heroTag);
      room.plPlayerController.dispose();
      expect(PlPlayerController.instance, isNull);

      Get.toNamed<void>('/videoV');
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/videoV');
      final player = PlPlayerController.getInstance();
      handler.onVideoDetailChange(Part(duration: 120), 2, 'video');
      final video = handler.mediaItem.value;
      expect(video?.id, '2video');
      expect(video?.duration, const Duration(seconds: 120));
      pauseVideo();
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.seek),
      );
      expect(await sendSeeks(), [50, 30, 20]);
      pending.single.$2('已退出的直播');
      await tester.pumpAndSettle();
      pauseVideo();
      expect(player.isLive, isFalse);
      expect(
        [
          handler.mediaItem.value?.id,
          handler.playbackState.value.systemActions.contains(MediaAction.seek),
          await sendSeeks(),
        ],
        [
          '2video',
          true,
          [50, 30, 20],
        ],
      );
      expect(handler.mediaItem.value, same(video));
      expect(room.roomInfoH5.value, isNull);
      expect(room.title.value, isEmpty);
      expect(room.watchedShow.value, isNull);
    });

    final loadingIndicator = find.byWidgetPredicate(
      (w) => w is CircularProgressIndicator && w.semanticsLabel == '正在加载…',
    );

    Future<void> finishTransition(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
    }

    Future<void> mountPages(
      WidgetTester tester, {
      required bool tv,
      required bool fromGrid,
      required LiveRoomController Function(String tag) createController,
      VideoDetailController Function()? createVideo,
      bool live = false,
      _Source? source,
    }) async {
      addTearDown(Get.reset);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = tv ? const Size(1280, 720) : const Size(440, 920);
      addTearDown(tester.view.reset);
      TvSettings.enabled.value = tv;
      handler.hasEpisodes = () => false;
      await tester.pumpWidget(
        GetMaterialApp(
          defaultTransition: Pref.pageTransition,
          builder: createVideo == null
              ? (_, child) => TvRemote(child: child!)
              : FlutterSmartDialog.init(
                  builder: (_, child) => TvRemote(child: child!),
                ),
          navigatorObservers: [
            tvRoutes,
            routeObserver,
            if (createVideo != null) FlutterSmartDialog.observer,
          ],
          home: fromGrid
              ? _grid(live: live, source: source)
              : const SizedBox.shrink(),
          getPages: [
            GetPage(
              name: '/liveRoom',
              page: () => LiveRoomPage(createController: createController),
            ),
            GetPage(
              name: '/videoV',
              page: createVideo == null
                  ? _VideoPage.new
                  : () => VideoDetailPageV(createController: createVideo),
            ),
          ],
        ),
      );
      if (fromGrid) await tester.pumpAndSettle();
    }

    Future<LiveRoomController> openLivePage(
      WidgetTester tester, {
      required bool tv,
      bool fromGrid = false,
      LiveRoomController Function(String tag) createController =
          LiveRoomController.new,
    }) async {
      await mountPages(
        tester,
        tv: tv,
        live: true,
        fromGrid: fromGrid,
        createController: createController,
      );
      if (fromGrid) {
        await press(tester, .arrowRight);
        expect(highlighted(tester, 'live101'), isTrue);
        await tester.sendKeyEvent(.enter);
      } else {
        Get.toNamed<void>('/liveRoom', arguments: 101);
      }
      await finishTransition(tester);
      final room = Get.find<LiveRoomController>(
        tag: PlPlayerController.playOwner!.tag,
      );
      expect(room.plPlayerController.isTv, tv);
      expect(pending.single.$1, 101);
      return room;
    }

    Future<void> retryStream(WidgetTester tester) async {
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.enter);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(streams.map((entry) => entry.$1), [101, 101]);
      expect(loadingIndicator, findsOneWidget);
      await tester.sendKeyEvent(.select);
      await tester.pump();
      expect(streams, hasLength(2));
    }

    Future<void> frames(WidgetTester tester, [int count = 44]) async {
      for (var frame = 0; frame < count; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    VideoDetailController currentVideo() => Get.find<VideoDetailController>(
      tag: PlPlayerController.playOwner!.tag,
    );

    testWidgets('推荐第二张的菜单只打开该视频的原菜单，返回保留焦点且不取流', (tester) async {
      await mountPages(
        tester,
        tv: true,
        fromGrid: true,
        createController: _Room.new,
        createVideo: _NetworkVideo.new,
      );
      await press(tester, .arrowRight);
      await press(tester, .contextMenu);
      expect(find.text('不感兴趣'), findsOneWidget);
      expect(find.text('BV102'), findsNWidgets(2));
      expect(find.text('BV101'), findsOneWidget);
      await press(tester, .arrowDown);
      expect(highlighted(tester, Pref.enableAi ? 'AI总结' : '访问：UP'), isTrue);
      await press(tester, .goBack);
      expect(find.text('不感兴趣'), findsNothing);
      expect(highlighted(tester, 'BV102'), isTrue);
      expect(videos, isEmpty);
    });

    Future<void> startGrid(
      WidgetTester tester, {
      bool live = false,
      VideoDetailController Function() createVideo = _NetworkVideo.new,
    }) async {
      await mountPages(
        tester,
        tv: true,
        fromGrid: true,
        createController: (tag) =>
            LiveRoomController(tag)..currentQn.value = .origin,
        live: live,
        createVideo: createVideo,
      );
      if (live) {
        await press(tester, .arrowRight);
      }
      await tester.sendKeyEvent(.enter);
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(loadingIndicator, findsOneWidget);
      if (live) {
        pending.single.$2('房间 101');
        await frames(tester, 2);
        expect(streams.single.$1, 101);
      } else {
        expect(videos.single.$1, 101);
      }
    }

    testWidgets('窗口内工具栏先消耗系统返回，第二次返回才离开详情', (tester) async {
      await startGrid(tester, createVideo: _RecordingVideo.new);
      final video = currentVideo();
      video.tvDataStatus.value = .loaded;
      await frames(tester, 3);
      final player = video.plPlayerController;
      await tester.sendKeyEvent(.contextMenu);
      await frames(tester, 3);
      expect(player.showControls.value, isTrue);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(Get.currentRoute, '/videoV');
      expect(player.showControls.value, isFalse);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(highlighted(tester, 'BV101'), isTrue);
    });

    Future<void> nextCard(
      WidgetTester tester, {
      bool live = false,
      int wait = 9,
    }) async {
      final previous = PlPlayerController.instance!.dataStatus;
      final status = previous.value;
      await tester.binding.handlePopRoute();
      await frames(tester, wait);
      await tester.sendKeyEvent(live ? .arrowLeft : .arrowRight);
      await frames(tester, 3);
      expect(highlighted(tester, live ? 'live100' : 'BV102'), isTrue);
      await tester.sendKeyEvent(.select);
      await frames(tester, 1);
      expect(tester.takeException(), isNull);
      expect(PlPlayerController.instance!.dataStatus, isNot(same(previous)));
      expect(previous.value, status);
      expect(PlPlayerController.instance!.dataStatus.value, DataStatus.loading);
      await frames(tester, 43);
      expect(tester.takeException(), isNull);
    }

    const failure = {'code': -1, 'message': '模拟取流失败'};
    const videoSource = {
      'code': 0,
      'data': {
        'quality': 80,
        'timelength': 120000,
        'durl': [
          {'url': 'https://example.invalid/video.mp4'},
        ],
      },
    };

    Future<void> coverVideo(WidgetTester tester) async {
      await PiliScheme.routePush(Uri.parse('bilibili://live/202'));
      await frames(tester);
      expect(streams.single.$1, 202);
      pending.single.$2('房间 202');
      await frames(tester, 3);
      expect(PlPlayerController.instance!.isLive, isTrue);
      expect(handler.mediaItem.value?.title, '房间 202');
    }

    Future<void> returnToVideo(
      WidgetTester tester,
      VideoDetailController video,
    ) async {
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(Get.currentRoute, '/videoV');
      expect(currentVideo(), same(video));
      expect(video.plPlayerController.isLive, isFalse);
      expect(videos, hasLength(1));
    }

    testWidgets('真实换片：101 退出后失败不污染快速进入的 102，102 自己失败可重试', (tester) async {
      await startGrid(tester);
      final first = currentVideo();
      await nextCard(tester);
      final second = currentVideo();
      expect(first.isClosed, isTrue);
      expect(second.plPlayerController, same(first.plPlayerController));
      expect(videos.map((entry) => entry.$1), [101, 102]);
      videos.first.$2(failure);
      await frames(tester, 3);
      expect(second.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      await tester.sendKeyEvent(.enter);
      await frames(tester, 3);
      expect(videos, hasLength(2));
      videos.last.$2(failure);
      await frames(tester, 3);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.enter);
      await frames(tester, 3);
      expect(videos.map((entry) => entry.$1), [101, 102, 102]);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(highlighted(tester, 'BV102'), isTrue);
    });

    testWidgets('真实换片：过渡期间 101 尚未销毁就失败，102 不闪现旧错误', (tester) async {
      await startGrid(tester);
      final first = currentVideo();
      await tester.binding.handlePopRoute();
      await frames(tester, 9);
      await tester.sendKeyEvent(.arrowRight);
      await frames(tester, 3);
      await tester.sendKeyEvent(.select);
      await frames(tester, 1);
      final second = currentVideo();
      expect(first.isClosed, isFalse);
      expect(second.cid.value, 102);
      videos.first.$2(failure);
      await frames(tester, 2);
      expect(first.isClosed, isFalse);
      expect(first.tvDataStatus.value, DataStatus.loading);
      expect(second.tvDataStatus.value, DataStatus.loading);
      expect(find.text('播放失败 · 确定重试', skipOffstage: false), findsNothing);
      expect(second.plPlayerController.dataStatus, same(second.tvDataStatus));
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(first.isClosed, isTrue);
      expect(videos.map((entry) => entry.$1), [101, 102]);
      expect(loadingIndicator, findsOneWidget);
    });

    testWidgets('真实换片：从点播返回后旧失败不污染等待中的直播', (tester) async {
      await startGrid(tester, live: true);
      await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
      await frames(tester);
      final video = currentVideo();
      expect(videos.single.$1, 33);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(video.isClosed, isTrue);
      expect(video.plPlayerController.isLive, isTrue);
      videos.single.$2(failure);
      await frames(tester, 3);
      expect(video.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      expect(streams, hasLength(1));
      streams.single.$2(failure);
      await frames(tester, 3);
      await retryStream(tester);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(highlighted(tester, 'live101'), isTrue);
    });

    for (final live in [false, true]) {
      for (final wait in [9, 44]) {
        final label = live ? '直播' : '点播';
        testWidgets('真实换片：$label 101 失败，返回 $wait 帧后移动再确定，下一页只请求一次', (
          tester,
        ) async {
          await startGrid(tester, live: live);
          final requests = live ? streams : videos;
          requests.single.$2(failure);
          await frames(tester, 3);
          expect(find.text('播放失败 · 确定重试'), findsOneWidget);
          await nextCard(tester, live: live, wait: wait);
          expect(
            find.byType(live ? LiveRoomPage : VideoDetailPageV),
            findsOneWidget,
          );
          expect(requests.map((entry) => entry.$1), [101, live ? 100 : 102]);
          expect(
            PlPlayerController.instance!.dataStatus.value,
            DataStatus.loading,
          );
          expect(loadingIndicator, findsOneWidget);
          await tester.binding.handlePopRoute();
          await frames(tester);
          expect(highlighted(tester, live ? 'live100' : 'BV102'), isTrue);
        });
      }
    }

    testWidgets('真实换片：直播 101 先失败再压入 202，返回 101 保留重试', (tester) async {
      await startGrid(tester, live: true);
      streams.single.$2(failure);
      await frames(tester, 3);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await PiliScheme.routePush(Uri.parse('bilibili://live/202'));
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(LiveRoomPage), findsOneWidget);
      expect(streams.map((entry) => entry.$1), [101, 202]);
      expect(loadingIndicator, findsOneWidget);
      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.select);
      await frames(tester, 3);
      expect(streams.map((entry) => entry.$1), [101, 202, 101]);
    });

    for (final covered in [true, false]) {
      final timing = covered ? '压入直播期间' : '从直播返回后';
      testWidgets('真实换片：$timing点播失败，保留原页重试且不重复请求', (tester) async {
        await startGrid(tester);
        final video = currentVideo();
        await coverVideo(tester);
        if (covered) {
          videos.single.$2(failure);
          await frames(tester, 3);
          expect(video.tvDataStatus.value, DataStatus.error);
          expect(video.plPlayerController.dataStatus.value, DataStatus.loading);
          expect(loadingIndicator, findsOneWidget);
          expect(find.text('模拟取流失败'), findsNothing);
        }
        await returnToVideo(tester, video);
        if (!covered) {
          expect(loadingIndicator, findsOneWidget);
          videos.single.$2(failure);
          await frames(tester, 3);
        }
        expect(find.text('播放失败 · 确定重试'), findsOneWidget);
        await tester.sendKeyEvent(.select);
        await frames(tester, 3);
        await tester.sendKeyEvent(.enter);
        await frames(tester);
        expect(videos.map((entry) => entry.$1), [101, 101]);
        expect(loadingIndicator, findsOneWidget);
      });
    }

    testWidgets('真实换片：叠开点播，旧页解析异常不影响新页，遥控返回后可重试', (tester) async {
      await startGrid(tester);
      final first = currentVideo();
      await PiliScheme.routePush(Uri.parse('bilibili://video/102?cid=102'));
      await frames(tester);
      final second = currentVideo();
      expect(second.plPlayerController, same(first.plPlayerController));
      expect(videos.map((entry) => entry.$1), [101, 102]);
      videos.first.$2({
        'code': 0,
        'data': {'durl': <Object>[]},
      });
      await frames(tester, 3);
      expect(first.isClosed, isFalse);
      expect(first.tvDataStatus.value, DataStatus.error);
      expect(second.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await frames(tester);
      expect(currentVideo(), same(first));
      expect(second.isClosed, isTrue);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.enter);
      await frames(tester, 3);
      expect(videos.map((entry) => entry.$1), [101, 102, 101]);
      expect(loadingIndicator, findsOneWidget);
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await frames(tester);
      expect(highlighted(tester, 'BV101'), isTrue);
    });

    testWidgets('真实换片：点播在直播下成功只缓存，返回才打开，打开异常可重试', (tester) async {
      await startGrid(tester, createVideo: _RecordingVideo.new);
      final video = currentVideo() as _RecordingVideo;
      await coverVideo(tester);
      final live = NetworkSource(videoSource: 'live', audioSource: null);
      final player = video.plPlayerController..dataSource = live;
      videos.single.$2(videoSource);
      await frames(tester, 3);
      expect(video.videoUrl, 'https://example.invalid/video.mp4');
      await video.playerInit();
      expect(video.opens, isEmpty);
      expect(player.dataSource, same(live));
      expect(player.isLive, isTrue);
      expect(player.dataStatus.value, DataStatus.loading);
      await returnToVideo(tester, video);
      expect(video.opens.single.current(), isTrue);
      expect(video.opens.single.autoplay, isTrue);
      video.opens.single.result.completeError(StateError('模拟打开异常'));
      await frames(tester, 3);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.enter);
      await frames(tester, 3);
      expect(videos.map((entry) => entry.$1), [101, 101]);
      expect(video.opens.single.current(), isFalse);
    });

    testWidgets('真实换片：返回点播重开只认新打开，旧打开迟到异常不改状态', (tester) async {
      await startGrid(tester, createVideo: _RecordingVideo.new);
      final video = currentVideo() as _RecordingVideo;
      videos.single.$2(videoSource);
      await frames(tester, 3);
      final first = video.opens.single;
      expect(first.current(), isTrue);
      await coverVideo(tester);
      expect(first.current(), isFalse);
      await returnToVideo(tester, video);
      expect(video.opens, hasLength(2));
      expect(first.current(), isFalse);
      expect(video.opens.last.current(), isTrue);
      first.result.completeError(StateError('旧打开异常'));
      await frames(tester, 3);
      expect(video.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      video.opens.last.result.completeError(StateError('当前打开异常'));
      await frames(tester, 3);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
    });

    testWidgets('真实换片：退出 101 后迟到成功不换源、不写回已关闭的页面', (tester) async {
      await startGrid(tester, createVideo: _RecordingVideo.new);
      final video = currentVideo() as _RecordingVideo;
      await nextCard(tester);
      final next = currentVideo() as _RecordingVideo;
      videos.first.$2(videoSource);
      await frames(tester, 3);
      expect(video.isClosed, isTrue);
      expect(video.videoUrl, isNull);
      expect(video.opens, isEmpty);
      expect(next.opens, isEmpty);
      expect(next.isQuerying, isTrue);
      expect(next.plPlayerController.dataStatus.value, DataStatus.loading);
    });

    testWidgets('真实换片：同页切集后旧成功不换源，也不解除新请求的防重复', (tester) async {
      await startGrid(tester, createVideo: _RecordingVideo.new);
      final video = currentVideo() as _RecordingVideo
        ..onReset()
        ..cid.value = 33
        ..queryVideoUrl();
      await frames(tester, 3);
      videos.first.$2(videoSource);
      await frames(tester, 3);
      expect(video.videoUrl, isNull);
      expect(video.opens, isEmpty);
      expect(video.isQuerying, isTrue);
      await video.queryVideoUrl();
      expect(videos.map((entry) => entry.$1), [101, 33]);
      videos.last.$2(failure);
      await frames(tester);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
    });

    group('日常列表', () {
      final intros = <void Function(Map<String, dynamic>)>[];

      setUp(() {
        final stub = InterceptorsWrapper(
          onRequest: (options, request) {
            if (options.path != Api.videoIntro) return request.next(options);
            intros.add(
              (data) => request.resolve(
                Response(
                  requestOptions: options,
                  data: {'code': 0, 'data': data},
                ),
              ),
            );
          },
        );
        Request.dio.interceptors.insert(0, stub);
        addTearDown(() {
          Request.dio.interceptors.remove(stub);
          intros.clear();
        });
      });

      const details = {
        'title': '分集视频',
        'cid': 32,
        'pages': [
          {'cid': 32, 'part': '第一段', 'duration': 90},
          {'cid': 33, 'part': '第二段', 'duration': 120},
        ],
      };
      const source = {
        'code': 0,
        'data': {
          'quality': 80,
          'timelength': 120000,
          'last_play_time': 76000,
          'durl': [
            {'url': 'https://example.invalid/video.mp4'},
          ],
        },
      };

      Future<_RecordingVideo> openLibrary(
        WidgetTester tester,
        _Source destination,
      ) async {
        await mountPages(
          tester,
          tv: true,
          fromGrid: true,
          createController: (tag) =>
              LiveRoomController(tag)..currentQn.value = .origin,
          createVideo: _RecordingVideo.new,
          source: destination,
        );
        if (destination == .favorites) {
          await press(tester, .arrowRight);
          await press(tester, .select);
        }
        expect(highlighted(tester, 'av101-33'), isTrue);
        await tester.sendKeyEvent(.enter);
        await frames(tester);
        expect(videos.single.$1, 33);
        expect(intros, hasLength(1));
        return currentVideo() as _RecordingVideo;
      }

      for (final destination in [_Source.history, _Source.later]) {
        testWidgets('${destination.label}：首次打开失败后重试保留起点，切集不沿用', (tester) async {
          final video = await openLibrary(tester, destination);
          final later = destination == .later;
          final expected = Duration(seconds: later ? 0 : 40);
          expect(video.ugcIntroCtr.hasLater.value, later);
          intros.single(details);
          videos.single.$2(source);
          await frames(tester, 3);
          expect(video.defaultST, expected);
          video.opens.single.result.completeError(StateError('打开失败'));
          await frames(tester, 3);
          expect(find.text('播放失败 · 确定重试'), findsOneWidget);
          await tester.sendKeyEvent(.select);
          await frames(tester, 3);
          expect(videos.map((entry) => entry.$1), [33, 33]);
          videos.last.$2(source);
          await frames(tester, 3);
          expect(video.opens, hasLength(2));
          expect(video.defaultST, expected);
          video.tvDataStatus.value = .loaded;
          video.opens.last.result.complete();
          await frames(tester, 2);
          expect(video.args.containsKey('progress'), isFalse);
          expect(
            await video.ugcIntroCtr.onChangeEpisode(Part(cid: 32)),
            isTrue,
          );
          await frames(tester, 3);
          expect(videos.last.$1, 32);
          videos.last.$2(source);
          await frames(tester, 3);
          expect(video.defaultST, const Duration(seconds: 76));
          await tester.binding.handlePopRoute();
          await frames(tester);
          expect(highlighted(tester, 'av101-33'), isTrue);
        });
      }

      for (final closed in [false, true]) {
        final timing = closed ? '已销毁' : '退出动画中';
        testWidgets('历史快速切到同号直播，点播$timing的简介和取流不能改写直播', (tester) async {
          final first = await openLibrary(tester, .history);
          await tester.binding.handlePopRoute();
          await frames(tester, 9);
          await tester.sendKeyEvent(.arrowRight);
          await frames(tester, 3);
          expect(highlighted(tester, 'live101'), isTrue);
          await tester.sendKeyEvent(.select);
          await frames(tester, closed ? 44 : 2);
          expect(PlPlayerController.instance, same(first.plPlayerController));
          expect(pending.map((entry) => entry.$1), [101]);
          pending.single.$2('历史直播');
          await frames(tester, 1);
          expect(first.isClosed, closed);
          final live = handler.mediaItem.value;
          expect(live?.title, '历史直播');
          intros.single(details);
          videos.single.$2(failure);
          await frames(tester, 1);
          expect(first.isClosed, closed);
          expect(handler.mediaItem.value, same(live));
          await frames(tester);
          expect(first.isClosed, isTrue);
          expect(handler.mediaItem.value, same(live));
          expect(loadingIndicator, findsOneWidget);
          expect(await sendSeeks(), isEmpty);
          await tester.sendKeyEvent(.goBack, physicalKey: .escape);
          await frames(tester, 9);
          await tester.sendKeyEvent(.arrowLeft);
          await frames(tester, 3);
          await tester.sendKeyEvent(.enter);
          await frames(tester);
          streams.single.$2(failure);
          await frames(tester, 3);
          expect(currentVideo().tvDataStatus.value, DataStatus.loading);
          expect(videos.map((entry) => entry.$1), [33, 33]);
          await tester.binding.handlePopRoute();
          await frames(tester);
          expect(highlighted(tester, 'av101-33'), isTrue);
        });
      }

      testWidgets('同一视频的简介乱序到达，只应用最新分集，取流失败仍可重试', (tester) async {
        final video = await openLibrary(tester, .history);
        final refresh = video.ugcIntroCtr.queryVideoIntro();
        await frames(tester, 3);
        expect(intros, hasLength(2));
        await coverVideo(tester);
        final live = handler.mediaItem.value;
        intros.last(details);
        await refresh;
        intros.first({'title': '过期标题', 'cid': 33});
        videos.single.$2(failure);
        await frames(tester, 3);
        expect(handler.mediaItem.value, same(live));
        await returnToVideo(tester, video);
        expect(handler.mediaItem.value?.title, '第二段');
        expect(video.ugcIntroCtr.videoDetail.value.title, '分集视频');
        expect(find.text('播放失败 · 确定重试'), findsOneWidget);
        await tester.sendKeyEvent(.enter);
        await frames(tester, 3);
        expect(videos.map((entry) => entry.$1), [33, 33]);
        videos.last.$2(source);
        await frames(tester, 3);
        expect(video.defaultST, const Duration(seconds: 40));
        expect(video.opens.single.current(), isTrue);
      });

      testWidgets('历史取流未回时切分集，新分集不继承原卡续播位置', (tester) async {
        final video = await openLibrary(tester, .history);
        intros.single(details);
        await frames(tester, 3);
        expect(await video.ugcIntroCtr.onChangeEpisode(Part(cid: 32)), isTrue);
        await frames(tester, 3);
        expect(videos.map((entry) => entry.$1), [33, 32]);
        videos.first.$2(source);
        await frames(tester, 3);
        expect(video.opens, isEmpty);
        videos.last.$2(source);
        await frames(tester, 3);
        expect(video.opens.single.current(), isTrue);
        expect(video.defaultST, const Duration(seconds: 76));
      });

      testWidgets('收藏视频在直播下收到分集，返回后才发布第二段，退出回原收藏夹', (tester) async {
        final video = await openLibrary(tester, .favorites);
        await coverVideo(tester);
        final live = handler.mediaItem.value;
        intros.single(details);
        videos.single.$2(source);
        await frames(tester, 3);
        expect(handler.mediaItem.value, same(live));
        expect(video.opens, isEmpty);
        await returnToVideo(tester, video);
        expect(video.opens.single.current(), isTrue);
        expect(handler.mediaItem.value?.title, '第二段');
        expect(handler.mediaItem.value?.duration, const Duration(seconds: 120));
        expect(
          video.ugcIntroCtr.videoDetail.value.pages?.indexWhere(
            (part) => part.cid == video.cid.value,
          ),
          1,
        );
        expect(intros, hasLength(1));
        await tester.sendKeyEvent(.goBack, physicalKey: .escape);
        await frames(tester);
        expect(highlighted(tester, 'av101-33'), isTrue);
        await press(tester, .goBack);
        expect(highlighted(tester, 'folder2'), isTrue);
      });
    });

    Future<LiveRoomController> startStream(
      WidgetTester tester, {
      bool recordOpens = false,
    }) async {
      final room = await openLivePage(
        tester,
        tv: true,
        fromGrid: true,
        createController: (tag) =>
            (recordOpens ? _StreamRoom(tag) : LiveRoomController(tag))
              ..currentQn.value = .origin,
      );
      pending.single.$2('房间 101');
      await tester.pump();
      expect(streams.single.$1, 101);
      expect(loadingIndicator, findsOneWidget);
      return room;
    }

    Future<void> failFirstStream(WidgetTester tester) async {
      streams.first.$2({'code': -1, 'message': '模拟取流失败'});
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
    }

    Future<void> pushVideo(WidgetTester tester) async {
      await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
      await finishTransition(tester);
      expect(Get.currentRoute, '/videoV');
      expect(PlPlayerController.instance!.dataStatus.value, DataStatus.loaded);
    }

    testWidgets('直播取流：101 失败不影响等待中的 202，返回后恢复失败', (tester) async {
      final room = await startStream(tester);
      await PiliScheme.routePush(Uri.parse('bilibili://live/202'));
      await finishTransition(tester);
      pending.last.$2('房间 202');
      await tester.pump();
      final owner = PlPlayerController.playOwner!;
      expect(owner.tag, isNot(room.heroTag));
      expect(streams.map((entry) => entry.$1), [101, 202]);
      expect(loadingIndicator, findsOneWidget);
      await failFirstStream(tester);
      expect(PlPlayerController.playOwner, owner);
      expect(handler.mediaItem.value?.title, '房间 202');
      expect(room.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(PlPlayerController.playOwner?.tag, room.heroTag);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      streams.last.$2({'code': -1, 'message': '已退出'});
      await tester.pump();
      expect(streams, hasLength(2));
    });

    testWidgets('直播取流：点播覆盖期间的直播失败不影响已加载点播', (tester) async {
      final room = await startStream(tester);
      await pushVideo(tester);
      await failFirstStream(tester);
      expect(handler.mediaItem.value?.id, '2video');
      expect(room.plPlayerController.dataStatus.value, DataStatus.loaded);
      expect(find.text('播放失败 · 确定重试'), findsNothing);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      await retryStream(tester);
    });

    for (final cover in [false, true]) {
      final path = cover ? '从点播返回' : '不跳页';
      testWidgets('直播取流：先失败后$path，确认只重试一次', (tester) async {
        final room = await startStream(tester);
        await failFirstStream(tester);
        expect(find.text('播放失败 · 确定重试'), findsOneWidget);
        if (cover) {
          await pushVideo(tester);
          await tester.binding.handlePopRoute();
          await finishTransition(tester);
          await tester.pump(const Duration(seconds: 3));
          expect(PlPlayerController.playOwner?.tag, room.heroTag);
        }
        expect(streams, hasLength(1));
        await retryStream(tester);
      });
    }

    testWidgets('直播取流：返回等待中的直播不重复请求，已退出 202 的失败不串页', (tester) async {
      final room = await startStream(tester);
      await PiliScheme.routePush(Uri.parse('bilibili://live/202'));
      await finishTransition(tester);
      pending.last.$2('房间 202');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      streams.last.$2({'code': -1, 'message': '已退出'});
      await tester.pump(const Duration(seconds: 3));
      expect(streams.map((entry) => entry.$1), [101, 202]);
      expect(room.plPlayerController.dataStatus.value, DataStatus.loading);
      expect(loadingIndicator, findsOneWidget);
      await failFirstStream(tester);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
    });

    testWidgets('直播取流：从点播返回更新提示，长按确定关提示不能穿透重试', (tester) async {
      final room = await startStream(tester);
      final choice = choices(
        tester.element(find.byType(TvPlayback)),
        '更新提示',
        const ['稍后再说', '查看更新'],
      );
      await finishTransition(tester);
      await pushVideo(tester);
      pauseVideo();
      final video = handler.mediaItem.value;
      await failFirstStream(tester);
      expect(handler.mediaItem.value, same(video));
      expect(room.plPlayerController.dataStatus.value, DataStatus.loaded);
      expect(await sendSeeks(), [50, 30, 20]);

      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(find.text('更新提示'), findsOneWidget);
      expect(PlPlayerController.playOwner?.tag, room.heroTag);
      expect(await sendSeeks(), isEmpty);
      await tester.sendKeyDownEvent(.select);
      await finishTransition(tester);
      expect(find.text('更新提示'), findsNothing);
      expect(await choice, 0);
      await tester.sendKeyRepeatEvent(.select);
      await tester.sendKeyUpEvent(.select);
      await tester.pump();
      expect(streams, hasLength(1));
      await retryStream(tester);
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await finishTransition(tester);
      expect(highlighted(tester, 'live101'), isTrue);
    });

    testWidgets('直播取流：重试中退出再进同房，旧成功回包不接管新页面', (tester) async {
      final first = await startStream(tester, recordOpens: true) as _StreamRoom;
      await failFirstStream(tester);
      await retryStream(tester);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(first.isClosed, isTrue);
      expect(highlighted(tester, 'live101'), isTrue);

      await tester.sendKeyEvent(.select);
      await finishTransition(tester);
      final reopened = Get.find<LiveRoomController>(
        tag: PlPlayerController.playOwner!.tag,
      ) as _StreamRoom;
      expect(reopened, isNot(same(first)));
      expect(pending.map((entry) => entry.$1), [101, 101]);
      pending.last.$2('再次进入 101');
      await tester.pump();
      expect(streams.map((entry) => entry.$1), [101, 101, 101]);
      streams[1].$2(_playInfo());
      await finishTransition(tester);
      expect(first.opens, isEmpty);
      expect(reopened.opens, isEmpty);
      expect(reopened.videoUrl, isNull);
      expect(handler.mediaItem.value?.title, '再次进入 101');
      expect(loadingIndicator, findsOneWidget);

      streams.last.$2({'code': -1, 'message': '新页面取流失败'});
      await finishTransition(tester);
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
      await tester.sendKeyEvent(.select);
      await finishTransition(tester);
      expect(streams, hasLength(4));
      expect(loadingIndicator, findsOneWidget);
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await finishTransition(tester);
      expect(highlighted(tester, 'live101'), isTrue);
      await press(tester, .arrowLeft);
      expect(highlighted(tester, 'live100'), isTrue);
    });

    testWidgets('直播取流：已让出播放权的房间不能再给共享播放器换源', (tester) async {
      final room = await startStream(tester);
      await pushVideo(tester);
      final video = NetworkSource(videoSource: 'test-video', audioSource: null);
      final player = room.plPlayerController..dataSource = video;
      streams.single.$2(_playInfo());
      await finishTransition(tester);
      expect(room.videoUrl, 'https://example.invalid/live');
      await room.playerInit();
      expect(player.dataSource, same(video));
      expect(player.isLive, isFalse);
      expect(player.dataStatus.value, DataStatus.loaded);
      expect(PlPlayerController.playOwner?.tag, 'video');
    });

    testWidgets('直播取流：后台空流列表异常不改点播，返回可重试', (tester) async {
      final room = await startStream(tester);
      await pushVideo(tester);
      streams.single.$2(_playInfo(empty: true));
      await finishTransition(tester);
      expect(room.plPlayerController.dataStatus.value, DataStatus.loaded);
      expect(find.text('播放失败 · 确定重试'), findsNothing);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      await retryStream(tester);
    });

    testWidgets('直播取流：后台成功不换源，返回后只打开一次，初始化异常仍可重试', (tester) async {
      final room = await startStream(tester, recordOpens: true) as _StreamRoom;
      await pushVideo(tester);
      streams.single.$2(_playInfo());
      await finishTransition(tester);
      expect(room.videoUrl, 'https://example.invalid/live');
      expect(room.opens, isEmpty);
      expect(room.plPlayerController.isLive, isFalse);
      expect(room.plPlayerController.dataStatus.value, DataStatus.loaded);
      expect(handler.mediaItem.value?.id, '2video');
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(PlPlayerController.playOwner?.tag, room.heroTag);
      expect(streams, hasLength(1));
      expect(room.opens, hasLength(1));
      room.opens.single.completeError(StateError('模拟打开失败'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(room.plPlayerController.dataStatus.value, DataStatus.error);
      await retryStream(tester);
    });

    testWidgets('直播取流：直播初始化期间切入点播，异步异常不能影响点播', (tester) async {
      final room = await startStream(tester, recordOpens: true) as _StreamRoom;
      streams.single.$2(_playInfo());
      await finishTransition(tester);
      expect(room.opens, hasLength(1));
      await pushVideo(tester);
      room.opens.single.completeError(StateError('迟到的打开异常'));
      await tester.pump();
      expect(room.plPlayerController.dataStatus.value, DataStatus.loaded);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(room.opens, hasLength(1));
      await retryStream(tester);
    });

    testWidgets('直播取流：返回重开期间，上一次初始化异常不影响当前打开', (tester) async {
      final room = await startStream(tester, recordOpens: true) as _StreamRoom;
      streams.single.$2(_playInfo());
      await finishTransition(tester);
      await pushVideo(tester);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(room.opens, hasLength(2));
      room.opens.first.completeError(StateError('过期的打开异常'));
      await finishTransition(tester);
      expect(find.text('播放失败 · 确定重试'), findsNothing);
      expect(streams, hasLength(1));
      room.opens.last.completeError(StateError('当前打开异常'));
      await finishTransition(tester);
      await retryStream(tester);
    });

    testWidgets('直播取流：换房后旧成功响应不能抢写新请求', (tester) async {
      final room = (await startStream(tester, recordOpens: true) as _StreamRoom)
        ..roomId = 202;
      final next = room.queryLiveUrl();
      await finishTransition(tester);
      expect(streams.map((entry) => entry.$1), [101, 202]);
      streams.first.$2(_playInfo());
      await finishTransition(tester);
      expect(room.roomId, 202);
      expect(room.videoUrl, isNull);
      expect(room.opens, isEmpty);
      expect(loadingIndicator, findsOneWidget);
      streams.last.$2({'code': -1, 'message': '房间 202 取流失败'});
      await next;
      await tester.pump();
      expect(find.text('播放失败 · 确定重试'), findsOneWidget);
    });

    for (final popup in [false, true]) {
      final layer = popup ? '有更新提示' : '无弹窗';
      testWidgets('直播列表第二张：$layer时压入点播，返回恢复房间与网格焦点', (tester) async {
        final room = await openLivePage(tester, tv: true, fromGrid: true);
        expect(Get.currentRoute, '/liveRoom');
        Future<int?>? choice;
        if (popup) {
          choice = choices(
            tester.element(find.byType(TvPlayback)),
            '更新提示',
            const ['稍后再说', '查看更新'],
          );
          await finishTransition(tester);
        }
        await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
        await finishTransition(tester);
        expect(Get.currentRoute, '/videoV');
        pauseVideo();
        final video = handler.mediaItem.value;
        expect(video?.id, '2video');
        pending.single.$2('第二间的标题');
        await tester.pump();
        expect(handler.mediaItem.value, same(video));
        expect(await sendSeeks(), [50, 30, 20]);
        await tester.binding.handlePopRoute();
        await finishTransition(tester);
        if (choice != null) {
          expect(find.text('更新提示'), findsOneWidget);
          expect(PlPlayerController.playOwner?.tag, room.heroTag);
          expect(await sendSeeks(), isEmpty);
          await tester.sendKeyEvent(.arrowDown);
          await tester.sendKeyEvent(.select);
          await finishTransition(tester);
          expect(find.text('更新提示'), findsNothing);
          expect(await choice, 1);
        }
        expect(room.title.value, '第二间的标题');
        expect(PlPlayerController.playOwner?.tag, room.heroTag);
        expect(handler.mediaItem.value?.title, '第二间的标题');
        expect(handler.mediaItem.value?.isLive, isTrue);
        expect(
          handler.playbackState.value.systemActions,
          isNot(contains(MediaAction.seek)),
        );
        expect(await sendSeeks(), isEmpty);
        expect(pending, hasLength(1));
        await tester.sendKeyEvent(.goBack, physicalKey: .escape);
        await finishTransition(tester);
        expect(room.isClosed, isTrue);
        expect(PlPlayerController.instance, isNull);
        expect(highlighted(tester, 'live101'), isTrue);
        await press(tester, .arrowLeft);
        expect(highlighted(tester, 'live100'), isTrue);
      });
    }

    testWidgets('双层电视弹窗本身不切换播放权，点播返回后复用原直播项且只通知一次', (tester) async {
      final room = await openLivePage(tester, tv: true);
      pending.single.$2('原直播');
      await tester.pump();
      final original = handler.mediaItem.value;
      expect(original?.isLive, isTrue);
      final context = tester.element(find.byType(TvPlayback));
      final quality = choices(context, '画质', const ['原画', '流畅']);
      await finishTransition(tester);
      final update = choices(context, '更新提示', const ['稍后再说']);
      await finishTransition(tester);
      expect(room.isPlaying, isNull);
      expect(handler.mediaItem.value, same(original));
      await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
      await finishTransition(tester);
      expect(Get.currentRoute, '/videoV');
      expect(room.isPlaying, isFalse);
      pauseVideo();
      expect(await sendSeeks(), [50, 30, 20]);
      final restored = <MediaItem>[];
      final subscription = handler.mediaItem.listen((item) {
        if (item?.isLive == true) restored.add(item!);
      });
      addTearDown(subscription.cancel);
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(restored.single, same(original));
      expect(PlPlayerController.playOwner?.tag, room.heroTag);
      expect(await sendSeeks(), isEmpty);
      expect(
        handler.playbackState.value.systemActions,
        isNot(contains(MediaAction.seek)),
      );
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await finishTransition(tester);
      expect(find.text('更新提示'), findsNothing);
      expect(await update, isNull);
      expect(find.text('画质'), findsOneWidget);
      await tester.sendKeyEvent(.arrowDown);
      await tester.sendKeyEvent(.enter);
      await finishTransition(tester);
      expect(find.text('画质'), findsNothing);
      expect(await quality, 1);
      expect(restored.single, same(original));
      expect(pending, hasLength(1));
      expect(room.isClosed, isFalse);
      await tester.sendKeyEvent(.goBack, physicalKey: .escape);
      await finishTransition(tester);
      expect(room.isClosed, isTrue);
    });

    for (final tv in [false, true]) {
      final mode = tv ? '电视' : '普通';
      for (final timing in _DetailTiming.values) {
        final stage = switch (timing) {
          .beforePush => '进入点播前',
          .duringVideo => '被点播覆盖时',
          .afterPop => '从点播返回后',
        };
        testWidgets('$mode模式直播保栈：$stage收到详情，返回恢复直播媒体项', (tester) async {
          final room = await openLivePage(tester, tv: tv);
          Future<void> replyAt(_DetailTiming current) async {
            if (timing != current) return;
            pending.single.$2('保栈直播');
            await tester.pump();
          }

          await replyAt(.beforePush);
          await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
          await finishTransition(tester);
          expect(Get.currentRoute, '/videoV');
          expect(Get.arguments['cid'], 33);
          expect(room.plPlayerController.isLive, isFalse);
          pauseVideo();
          final video = handler.mediaItem.value;
          expect(video?.id, '2video');
          final liveUpdates = <MediaItem>[];
          final subscription = handler.mediaItem.listen((item) {
            if (item?.isLive == true) liveUpdates.add(item!);
          });
          addTearDown(subscription.cancel);
          await replyAt(.duringVideo);
          expect(handler.mediaItem.value, same(video));
          expect(liveUpdates, isEmpty);
          expect(
            handler.playbackState.value.systemActions,
            contains(MediaAction.seek),
          );
          expect(await sendSeeks(), [50, 30, 20]);

          await tester.binding.handlePopRoute();
          await finishTransition(tester);
          await replyAt(.afterPop);
          await tester.pump(const Duration(seconds: 3));
          expect(Get.currentRoute, '/liveRoom');
          expect(room.isClosed, isFalse);
          expect(room.plPlayerController.isLive, isTrue);
          expect(PlPlayerController.playOwner?.tag, room.heroTag);
          expect(pending, hasLength(1));
          expect(
            [
              room.roomInfoH5.value?.roomInfo?.title,
              room.title.value,
              handler.mediaItem.value?.id,
            ],
            ['保栈直播', '保栈直播', '101${room.heroTag}'],
          );
          expect(room.watchedShow.value, '观看人数');
          expect(handler.mediaItem.value?.artist, '测试主播');
          expect(handler.mediaItem.value?.isLive, isTrue);
          expect(liveUpdates, hasLength(1));
          if (tv) {
            expect(
              room.title.value,
              '保栈直播',
            );
            expect(await sendSeeks(), isEmpty);
            expect(
              handler.playbackState.value.systemActions,
              isNot(contains(MediaAction.seek)),
            );
            expect(
              handler.playbackState.value.controls.map(
                (control) => control.action,
              ),
              [MediaAction.custom, MediaAction.play, MediaAction.custom],
            );
          } else {
            expect(find.text('测试主播'), findsOneWidget);
            expect(
              handler.playbackState.value.systemActions,
              contains(MediaAction.seek),
            );
          }
          await PiliScheme.routePush(Uri.parse('bilibili://video/101?cid=33'));
          await finishTransition(tester);
          expect(handler.mediaItem.value?.id, '2video');
          await tester.binding.handlePopRoute();
          await finishTransition(tester);
          expect(pending, hasLength(1));
          expect(liveUpdates, hasLength(2));
          expect(handler.mediaItem.value, same(liveUpdates.first));
          await tester.binding.handlePopRoute();
          await finishTransition(tester);
          expect(room.isClosed, isTrue);
          expect(PlPlayerController.instance, isNull);
        });
      }
    }

    testWidgets('上层直播间销毁不清除已恢复的归属，原房间仍可接收迟到详情', (tester) async {
      final room = await openLivePage(tester, tv: true);
      await PiliScheme.routePush(Uri.parse('bilibili://live/202'));
      await finishTransition(tester);
      final nextTag = PlPlayerController.playOwner!.tag;
      expect(nextTag, isNot(room.heroTag));
      expect(pending.map((entry) => entry.$1), [101, 202]);
      pending.last.$2('上层直播');
      await tester.pump();
      expect(handler.mediaItem.value?.id, '202$nextTag');
      await tester.binding.handlePopRoute();
      await finishTransition(tester);
      expect(PlPlayerController.playOwner?.tag, room.heroTag);
      pending.first.$2('原房间');
      await tester.pump();
      expect(handler.mediaItem.value?.id, '101${room.heroTag}');
      expect(room.title.value, '原房间');
      expect(await sendSeeks(), isEmpty);
    });

    testWidgets('同一播放器已切换到另一直播间时旧详情不可抢回媒体项', (tester) async {
      final room = await openRoom(tester);
      PlPlayerController.setPlayCallBack(
        room.plPlayerController.play,
        playOwner: (tag: 'next', type: null),
      );
      handler.onVideoDetailChange(RoomInfoH5Data(), 202, 'next');
      pending.single.$2('上一间直播');
      await tester.pumpAndSettle();
      expect(room.isClosed, isFalse);
      expect(handler.mediaItem.value?.id, '202next');
      room.roomId = 303;
      PlPlayerController.setPlayCallBack(
        room.plPlayerController.play,
        playOwner: (tag: room.heroTag, type: null),
      );
      room.publishPendingMedia();
      expect(handler.mediaItem.value?.id, '202next');
    });

    testWidgets('房间变化和同房请求乱序时只接收当前房间的最新详情', (tester) async {
      final room = await openRoom(tester);
      room.roomId = 202;
      pending.removeAt(0).$2('上一间直播');
      await tester.pumpAndSettle();
      expect(room.roomInfoH5.value, isNull);
      expect(handler.mediaItem.value, isNull);
      final earlier = room.queryLiveInfoH5();
      final latest = room.queryLiveInfoH5();
      await tester.pumpAndSettle();
      expect(pending.map((entry) => entry.$1), [202, 202]);
      pending.last.$2('当前直播');
      await latest;
      pending.first.$2('过期标题');
      await earlier;
      expect(room.title.value, '当前直播');
      expect(handler.mediaItem.value?.id, '202room');
      expect(handler.mediaItem.value?.title, '当前直播');
      handler.onUpdateState(.playing, false, true, position: .zero, speed: 1);
      expect(
        handler.playbackState.value.systemActions,
        isNot(contains(MediaAction.seek)),
      );
      expect(await sendSeeks(), isEmpty);
    });

    test('没有播放器时仅使用当前媒体项及其播放状态判断直播', () async {
      handler
        ..onVideoDetailChange(RoomInfoH5Data(), 101, 'room')
        ..onUpdateState(.playing, false, true, position: .zero, speed: 1)
        ..onVideoDetailChange(Part(duration: 120), 2, 'video');
      await handler.seek(const Duration(seconds: 20));
      expect(seeks, [20]);
      pauseVideo();
      handler.onVideoDetailChange(RoomInfoH5Data(), 202, 'next');
      expect(await sendSeeks(), isEmpty);
    });

    test('播放器切换时当前类型优先于旧媒体项与旧状态', () async {
      final player = PlPlayerController.getInstance(isLive: true);
      handler
        ..onVideoDetailChange(RoomInfoH5Data(), 101, 'room')
        ..onUpdateState(.playing, false, true, position: .zero, speed: 1);
      player.isLive = false;
      await handler.seek(const Duration(seconds: 20));
      expect(seeks, [20]);
      pauseVideo();
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.seek),
      );
      handler.onVideoDetailChange(Part(duration: 120), 2, 'video');
      player.isLive = true;
      expect(await sendSeeks(), isEmpty);
    });
  });

  test('电视界面与竖片保持横向，关闭后恢复手机方向且保留原偏好', () async {
    final orientations = <List<dynamic>>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(call.arguments);
      }
      return null;
    });
    await GStorage.setting.put(SettingBoxKey.horizontalScreen, false);
    await TvSettings.setMode(.on);
    await fullMode();
    await portraitUpMode();
    await landscapeLeftMode();
    expect(orientations.single, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    await TvSettings.setMode(.off);
    await portraitUpMode();
    expect(orientations.last, ['DeviceOrientation.portraitUp']);
    expect(Pref.horizontalScreen, isFalse);
    expect(Pref.fastForBackwardDuration, 10);
    await GStorage.setting.put(SettingBoxKey.fastForBackwardDuration, 15);
    expect(Pref.fastForBackwardDuration, 15);
  });
}
