import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/tv/playback.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart' show VideoController;

import 'home_test.dart' show press;

class _Texture extends Fake implements VideoController {}

class _Controller extends Fake implements PlPlayerController {
  @override
  final dataStatus = DataStatus.loaded.obs;
  @override
  final videoController = _Texture();
  @override
  Never? get videoPlayerController => null;
  @override
  final enableShowDanmakuAdaptive = true.obs;
  @override
  final position = 0.obs;
  @override
  final duration = 30.obs;
  @override
  double get playbackSpeed => 1;
  @override
  List<double> get speedList => [1];
  @override
  Duration get fastForBackwardDuration => const Duration(seconds: 10);
  @override
  void toggleDanmaku() => enableShowDanmakuAdaptive.toggle();
}

class _Intro extends Fake implements UgcIntroController {
  @override
  final videoDetail = VideoDetailData(title: '分集视频').obs;
  @override
  final cid = 1.obs;
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    cid.value = episode.cid!;
    return true;
  }
}

class _Video extends Fake implements VideoDetailController {
  @override
  final plPlayerController = _Controller();
  @override
  Rx<DataStatus> get tvDataStatus => plPlayerController.dataStatus;
  @override
  final ugcIntroCtr = _Intro();
  @override
  RxInt get cid => ugcIntroCtr.cid;
  @override
  bool get isUgc => true;
  @override
  bool get isClosed => false;
  @override
  bool get isQuerying => false;
  @override
  bool get isFileSource => false;
  @override
  final videoState = true.obs;
  @override
  final currentVideoQa = Rxn<VideoQuality>();
  @override
  final data = PlayUrlModel();
}

class _Live extends Fake implements LiveRoomController {
  @override
  final plPlayerController = _Controller();
  @override
  Rx<DataStatus> get tvDataStatus => plPlayerController.dataStatus;
  @override
  final isLoaded = true.obs;
  @override
  final currentQn = Rxn<LiveQuality>(LiveQuality.smooth);
  @override
  List<LiveQuality> get acceptQnList => [
    LiveQuality.smooth,
    LiveQuality.origin,
  ];
  @override
  final title = '直播测试'.obs;
  @override
  Future<void>? changeQn(LiveQuality qn) {
    currentQn.value = qn;
    return null;
  }

  @override
  Future<void> queryLiveUrl({bool autoFullScreenFlag = false}) async {
    plPlayerController.dataStatus.value = .loaded;
  }
}

void main() {
  testWidgets('异步获取分P后更新选集，确认转交原简介控制器', (tester) async {
    final video = _Video();
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayback.video(
          video: video,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .arrowUp);
    expect(find.text('选集'), findsNothing);
    video.ugcIntroCtr.videoDetail.value = VideoDetailData(
      title: '新标题',
      pages: [
        Part(cid: 1, part: '开头'),
        Part(cid: 2, part: '结尾'),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('选集'), findsOneWidget);
    for (var step = 0; step < 4; step++) {
      await press(tester, .arrowRight);
    }
    await press(tester, .select);
    expect(video.cid.value, 2);
    expect(find.textContaining('结尾'), findsOneWidget);
    expect(find.text('下一集'), findsNothing);
  });

  testWidgets('直播错误重试、选择画质和弹幕复用房间和播放控制器', (tester) async {
    final room = _Live()..plPlayerController.dataStatus.value = .error;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayback.live(
          live: room,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .enter);
    await press(tester, .arrowDown);
    await press(tester, .select);
    await press(tester, .arrowDown);
    await press(tester, .enter);
    expect(room.currentQn.value, LiveQuality.origin);
    expect(find.text('画质 原画'), findsOneWidget);
    await press(tester, .arrowRight);
    await press(tester, .select);
    expect(room.plPlayerController.enableShowDanmakuAdaptive.value, isFalse);
    expect(find.text('选集'), findsNothing);
  });
}
