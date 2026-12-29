import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';

class TvEpisodes {
  TvEpisodes(Iterable<BaseEpisodeItem> source, int cid) {
    final seen = <int>{};
    items = [
      for (final item in source)
        if (item.cid case final id? when id > 0 && seen.add(id)) item,
    ];
    index = items.indexWhere((item) => item.cid == cid);
  }

  factory TvEpisodes.ugc(VideoDetailData data, int cid) {
    final season = [
      if (data.ugcSeason?.sections case final sections?)
        for (final section in sections) ...?section.episodes,
    ];
    final pages = data.pages;
    if (season.isEmpty) return TvEpisodes(pages ?? const [], cid);
    if (!data.hasParts) return TvEpisodes(season, cid);
    final current = season.indexWhere(
      (item) =>
          (data.cid != null && item.cid == data.cid) ||
          (data.bvid != null && item.bvid == data.bvid),
    );
    if (current < 0) return TvEpisodes(pages!, cid);
    return TvEpisodes([
      ...season.take(current),
      ...pages!,
      ...season.skip(current + 1),
    ], cid);
  }

  late final List<BaseEpisodeItem> items;
  late final int index;
  bool get available => items.length > 1 && index >= 0;
  bool get hasNext => available && index + 1 < items.length;
  String label(int position) {
    final item = items[position];
    final title = switch (item) {
      Part() => item.part,
      pgc.EpisodeItem() => item.showTitle ?? item.longTitle ?? item.title,
      _ => item.title,
    };
    return '${position + 1}  ${title ?? '未命名'}';
  }
}
