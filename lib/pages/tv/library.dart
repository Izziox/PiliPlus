import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/utils/accounts.dart';

enum TvDestination {
  home('首页'),
  refresh('刷新'),
  settings('电视模式'),
  search('搜索'),
  history('观看历史'),
  favorites('收藏夹'),
  later('稍后再看'),
  live('直播'),
  login('扫码登录');

  const TvDestination(this.label);
  final String label;
}

bool tvNeedsLogin(TvDestination destination) => switch (destination) {
  .history => !Accounts.history.isLogin,
  .favorites || .later => !Accounts.main.isLogin,
  _ => false,
};

class TvQuery {
  const TvQuery(this.destination, {this.keyword, this.folder});
  final TvDestination destination;
  final String? keyword;
  final TvEntry? folder;

  String get label => switch (destination) {
    .search => '搜索 · $keyword',
    .favorites when folder != null => '收藏夹 · ${folder!.title}',
    _ => destination.label,
  };
}

typedef TvCursor = ({int? max, int? viewAt});

class TvPage {
  const TvPage(this.items, {this.more = true, this.cursor});
  final List<BaseVideoItemModel> items;
  final bool more;
  final TvCursor? cursor;
}

class TvEntry extends HorizontalVideoModel {
  TvEntry({
    required String? name,
    String? image,
    int? seconds,
    this.folderId,
    this.episodeId,
    this.part,
    this.resumeMs,
    this.later = false,
  }) {
    title = name ?? '未命名';
    cover = image?.isEmpty == true ? null : image;
    duration = seconds ?? -1;
  }

  final int? folderId, episodeId, part, resumeMs;
  final bool later;

  static TvEntry? history(HistoryItemModel item) {
    final source = item.history;
    if (source.business == 'live' && item.liveStatus == 1) {
      return TvEntry(name: item.title, image: item.cover)..roomId = source.oid;
    }
    if (source.business == 'pgc') {
      return TvEntry(
        name: item.title,
        image: item.cover,
        seconds: item.duration,
        episodeId: source.epid,
        resumeMs: item.playbackProgress,
      );
    }
    if (source.business != 'archive') return null;
    return TvEntry(
        name: item.title,
        image: item.cover,
        seconds: item.duration,
        part: source.page,
        resumeMs: item.playbackProgress,
      )
      ..aid = source.oid
      ..bvid = source.bvid
      ..cid = source.cid;
  }

  static TvEntry? favorite(FavDetailItemModel item) {
    if (item.attr == 1 || item.attr == 9 || item.type == 12) return null;
    if (item.type == 24) {
      return TvEntry(
        name: item.title,
        image: item.cover,
        seconds: item.duration,
        episodeId: item.id,
      )..seasonId = item.ogv?.seasonId;
    }
    return TvEntry(name: item.title, image: item.cover, seconds: item.duration)
      ..aid = item.id
      ..bvid = item.bvid
      ..cid = item.ugc?.firstCid;
  }

  static TvEntry? watchLater(LaterItemModel item) {
    if (item.isPugv == true) return null;
    final progress = item.progress;
    final resume = progress == null
        ? null
        : progress < 0
        ? 0
        : progress * 1000;
    if (item.isPgc == true) {
      final match = RegExp(r'(ep|ss)([0-9]+)')
          .firstMatch(item.redirectUrl ?? '');
      final id = int.tryParse(match?[2] ?? '');
      return TvEntry(
        name: item.title,
        image: item.pic,
        seconds: item.duration,
        episodeId: item.bangumi?.epId ?? (match?[1] == 'ep' ? id : null),
        resumeMs: resume,
        later: true,
      )..seasonId = match?[1] == 'ss' ? id : null;
    }
    return TvEntry(
        name: item.title,
        image: item.pic,
        seconds: item.duration,
        resumeMs: resume,
        later: true,
      )
      ..aid = item.aid
      ..bvid = item.bvid
      ..cid = item.cid
      ..dimension = item.dimension;
  }
}

String? tvItemId(BaseVideoItemModel video) {
  if (video is TvEntry) {
    if (video.folderId case final folder? when folder > 0) {
      return 'folder$folder';
    }
    if (video.roomId case final room? when room > 0) return 'live$room';
    if (video.episodeId case final episode? when episode > 0) {
      return 'ep$episode';
    }
    if (video.seasonId case final season? when season > 0) return 'ss$season';
  }
  final id = video.bvid?.isNotEmpty == true
      ? video.bvid
      : (video.aid ?? 0) > 0
      ? 'av${video.aid}'
      : null;
  if (id != null && video is TvEntry && (video.cid ?? video.part) != null) {
    return '$id-${video.cid ?? video.part}';
  }
  return id;
}

Future<TvPage> loadTvLibrary(TvQuery query, int page, TvCursor? cursor) async {
  const size = 20;
  final number = page + 1;
  switch (query.destination) {
    case .search:
      final data = (await SearchHttp.searchByType<SearchVideoData>(
        searchType: .video,
        keyword: query.keyword!,
        page: number,
        onSuccess: (_) {},
      )).data;
      return TvPage(
        [
          for (final video in data.list ?? <SearchVideoItemModel>[])
            if (video.isLive == true)
              TvEntry(name: video.title, image: video.cover)
                ..roomId = video.roomId
            else if (video.isPugv != true)
              video,
        ],
        more: data.numResults == null
            ? data.list?.isNotEmpty == true
            : number * size < data.numResults!,
      );
    case .history:
      final data = (await UserHttp.historyList(
        type: 'all',
        max: cursor?.max,
        viewAt: cursor?.viewAt,
        account: Accounts.history,
      )).data;
      final last = data.list?.lastOrNull;
      final next = last == null
          ? null
          : (max: last.history.oid, viewAt: last.viewAt);
      return TvPage(
        [
          for (final item in data.list ?? <HistoryItemModel>[])
            ?TvEntry.history(item),
        ],
        cursor: next,
        more: next != null && next != cursor,
      );
    case .favorites:
      if (query.folder case final folder?) {
        final data = (await FavHttp.userFavFolderDetail(
          mediaId: folder.folderId!,
          pn: number,
          ps: size,
        )).data;
        return TvPage([
          for (final item in data.medias ?? <FavDetailItemModel>[])
            ?TvEntry.favorite(item),
        ], more: data.hasMore ?? number * size < (data.info?.mediaCount ?? 0));
      }
      final data = (await FavHttp.userfavFolder(
        pn: number,
        ps: size,
        mid: Accounts.main.mid,
      )).data;
      return TvPage(
        data.list
                ?.map(
                  (item) => TvEntry(
                    name: item.title,
                    image: item.cover,
                    folderId: item.id,
                  ),
                )
                .toList() ??
            [],
        more: data.hasMore ?? number * size < (data.count ?? 0),
      );
    case .later:
      final data = (await UserHttp.seeYouLater(page: number, ps: size)).data;
      return TvPage([
        for (final item in data.list ?? <LaterItemModel>[])
          ?TvEntry.watchLater(item),
      ], more: number * size < (data.count ?? 0));
    case .live:
      final data = (await LiveHttp.liveFeedIndex(pn: number)).data;
      return TvPage([
        if (data.cardList case final cards?)
          for (final item in cards)
            if (item.cardData?.smallCardV1 case final room?)
              TvEntry(name: room.title ?? room.uname, image: room.systemCover)
                ..roomId = room.roomid,
      ], more: data.hasMore != 0 && data.cardList?.isNotEmpty == true);
    default:
      throw ArgumentError.value(query.destination);
  }
}
