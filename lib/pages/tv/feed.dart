import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/tv/library.dart';
import 'package:PiliPlus/utils/extension/dimension_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

enum TvFeed {
  recommended('推荐'),
  popular('热门');

  const TvFeed(this.label);
  final String label;
}

Future<List<BaseVideoItemModel>> loadTvVideos(TvFeed feed, int page) async {
  if (feed == .popular) {
    return (await VideoHttp.hotVideoList(pn: page + 1, ps: 20)).data;
  }
  final source = Pref.rcmdSource;
  final videos = source == .app
      ? (await VideoHttp.rcmdVideoListApp(freshIdx: page)).data
      : (await VideoHttp.rcmdVideoList(
          freshIdx: page,
          ps: source == .desktop ? 30 : 20,
          desktop: source == .desktop,
        )).data;
  return videos.where((video) => video.goto == 'av').toList();
}

Future<void> openTvVideo(
  BuildContext context,
  BaseVideoItemModel video,
  ValueGetter<bool> isActive,
) async {
  bool current() =>
      context.mounted && isActive() && ModalRoute.isCurrentOf(context) == true;
  final entry = video is TvEntry ? video : null;
  if (entry?.roomId case final room?) {
    await PageUtils.toLiveRoom(room);
    return;
  }
  if (entry != null && (entry.episodeId != null || entry.seasonId != null)) {
    final data = (await SearchHttp.pgcInfo(
      epId: entry.episodeId,
      seasonId: entry.seasonId,
    )).data;
    if (!current()) return;
    final (episode, section) = data.findEpisode(entry.episodeId);
    if (episode?.cid == null || episode?.bvid == null) {
      throw StateError('未找到可播放的分集');
    }
    await PageUtils.toVideoPage(
      videoType: .pgc,
      bvid: episode!.bvid,
      cid: episode.cid!,
      seasonId: data.seasonId,
      epId: episode.epId ?? episode.id,
      cover: episode.cover,
      title: episode.showTitle ?? episode.title,
      progress: entry.resumeMs,
      extraArguments: {
        'pgcItem': data,
        'sectionIndex': ?section,
        if (entry.later) 'viewLater': true,
      },
    );
    return;
  }
  var cid = video.cid;
  final bvid = video.bvid?.isNotEmpty == true
      ? video.bvid!
      : IdUtils.av2bv(video.aid!);
  var dimension = switch (video) {
    HorizontalVideoModel() => video.dimension,
    BaseRcmdVideoItemModel() => video.uri?.dimension,
    _ => null,
  };
  if (cid == null || cid <= 0) {
    final info = await SearchHttp.ab2cWithDimension(
      aid: video.aid,
      bvid: bvid,
      part: entry?.part,
    );
    if (!current()) return;
    if (info == null) throw StateError('未找到可播放的分集');
    cid = info.cid;
    dimension ??= info.dimension;
  }
  await PageUtils.toVideoPage(
    aid: video.aid,
    bvid: bvid,
    cid: cid,
    cover: video.cover,
    title: video.title,
    dimension: dimension,
    progress: entry?.resumeMs,
    extraArguments: entry?.later == true ? const {'viewLater': true} : null,
  );
}
