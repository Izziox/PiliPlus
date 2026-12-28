import 'package:PiliPlus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/painting.dart';

extension LiveDanmakuImages on DanmakuMsg {
  List<DanmakuImage>? overlayImages() {
    if (uemote == null && emots == null) return null;
    final providers = <String, ImageProvider>{};
    return [
      for (final span in emoteRanges)
        (
          start: span.start,
          end: span.end,
          provider: providers.putIfAbsent(
            span.emote.url,
            () => ResizeImage(
              CachedNetworkImageProvider(
                ImageUtils.safeThumbnailUrl(span.emote.url, quality: 10),
              ),
              width: 192,
              height: 192,
              policy: ResizeImagePolicy.fit,
            ),
          ),
        ),
    ];
  }
}
