import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/tv/episodes.dart';
import 'package:PiliPlus/pages/tv/player.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class TvPlayback extends StatelessWidget {
  const TvPlayback.video({
    super.key,
    required VideoDetailController this.video,
    required this.child,
  }) : live = null;
  const TvPlayback.live({
    super.key,
    required LiveRoomController this.live,
    required this.child,
  }) : video = null;

  final VideoDetailController? video;
  final LiveRoomController? live;
  final Widget child;

  List<BaseQuality> _qualities() {
    if (live case final room?) return room.acceptQnList;
    final detail = video!;
    final available = detail.data.dash?.video?.availableVideoQualities;
    if (available == null || available.isEmpty) {
      return [?detail.currentVideoQa.value];
    }
    return [for (final code in available) VideoQuality.fromCode(code)];
  }

  void _apply(BaseQuality quality) {
    switch (quality) {
      case LiveQuality():
        live!.changeQn(quality);
      case VideoQuality():
        video!
          ..plPlayerController.cacheVideoQa = quality.code
          ..currentVideoQa.value = quality
          ..updatePlayer();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = video;
    if (detail == null || detail.isFileSource) return _player();
    return Obx(() {
      final cid = detail.cid.value;
      final intro = detail.isUgc ? detail.ugcIntroCtr : detail.pgcIntroCtr;
      final data = intro.videoDetail.value;
      final episodes = detail.isUgc
          ? TvEpisodes.ugc(data, cid)
          : TvEpisodes(detail.pgcIntroCtr.episodes, cid);
      return _player(episodes: episodes, videoTitle: data.title);
    });
  }

  Widget _player({TvEpisodes? episodes, String? videoTitle}) {
    final controller = video?.plPlayerController ?? live!.plPlayerController;
    return Obx(() {
      final status = (video?.tvDataStatus ?? live!.tvDataStatus).value;
      final ready =
          status == .loaded &&
          controller.videoController != null &&
          (video?.videoState.value ?? live!.isLoaded.value);
      final player = controller.videoPlayerController;
      final qualities = ready ? _qualities() : const <BaseQuality>[];
      final current = video != null
          ? video!.currentVideoQa.value
          : live!.currentQn.value;
      final title =
          live?.title.value ??
          videoTitle ??
          (video?.args['title'] as String?) ??
          'PiliPlus';
      final danmaku = controller.enableShowDanmakuAdaptive.value;
      final position = controller.position.value;
      final duration = controller.duration.value;
      final speed = controller.playbackSpeed;
      return StreamBuilder<bool>(
        stream: player?.stream.playing,
        builder: (context, snapshot) => TvPlayer(
          title: title,
          episodes: episodes,
          onEpisode: (item) {
            final detail = video!;
            if (detail.isClosed ||
                detail.isQuerying ||
                item.cid == detail.cid.value) {
              return;
            }
            if (detail.isUgc) {
              detail.ugcIntroCtr.onChangeEpisode(item);
            } else {
              detail.pgcIntroCtr.onChangeEpisode(item);
            }
          },
          live: live != null,
          ready: ready,
          failed: status == .error,
          playing: player?.state.playing ?? false,
          danmaku: danmaku,
          qualities: [
            for (final item in qualities)
              item is VideoQuality ? item.shortDesc : item.desc,
          ],
          quality: current == null
              ? 0
              : qualities.indexOf(current).clamp(0, qualities.length),
          onQuality: (index) => _apply(qualities[index]),
          position: player?.state.position ?? Duration(seconds: position),
          duration: player != null && player.state.duration > Duration.zero
              ? player.state.duration
              : Duration(seconds: duration),
          step: controller.fastForBackwardDuration,
          speed: speed,
          speeds: controller.speedList,
          onToggle: controller.onDoubleTapCenter,
          onDanmaku: controller.toggleDanmaku,
          onSeek: controller.seekTo,
          onSpeed: controller.setPlaybackSpeed,
          onRetry: () {
            if (video case final detail?) {
              detail.queryVideoUrl();
            } else {
              live!.queryLiveUrl();
            }
          },
          onExit: () => controller.onPopInvokedWithResult(true, null),
          child: child,
        ),
      );
    });
  }
}
