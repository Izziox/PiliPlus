import 'package:PiliPlus/utils/extension/string_ext.dart';

class BaseEmote {
  final String url;
  final String emoticonUnique;
  final double width;
  final double height;
  bool get isOfficial => emoticonUnique.startsWith('official_');

  const BaseEmote._(this.url, this.emoticonUnique, this.width, this.height);

  // A malformed or empty emote must not drop the entire live message.
  static BaseEmote? tryParse(Object? json) {
    if (json is! Map || json['url'] is! String) return null;
    final url = (json['url'] as String).trim().http2https;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    double dimension(Object? value, double fallback) =>
        value is num && value.isFinite && value > 0
        ? value.toDouble()
        : fallback;
    final width = dimension(json['width'], 24);
    final id = json['emoticon_unique'];
    return BaseEmote._(
      url,
      id is String ? id : '',
      width,
      dimension(json['height'], width),
    );
  }

  static Map<String, BaseEmote>? parseMap(Object? raw) {
    if (raw is! Map || raw.isEmpty) return null;
    final result = <String, BaseEmote>{};
    for (final entry in raw.entries) {
      final token = entry.key;
      if (token is! String || token.isEmpty) continue;
      if (tryParse(entry.value) case final emote?) result[token] = emote;
    }
    return result.isEmpty ? null : result;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    'emoticon_unique': emoticonUnique,
    'width': width,
    'height': height,
  };
}

// class Emote extends BaseEmote {
//   late int count;
//   late String descript;
//   late String emoji;
//   late int emoticonId;
// }

/*
{
  "bulge_display": 1,
  "emoticon_unique": "upower_[{{emote}}]",
  "height": {{height}},
  "in_player_area": 1,
  "is_dynamic": 0, // 0 or 1
  "url": "{{url}}",
  "width": {{width}}
}

{
  "bulge_display": 1,
  "emoticon_unique": "room_{{room_id}}_{{int}}",
  "height": {{height}},
  "in_player_area": 1,
  "is_dynamic": 1,
  "url": "{{url}}",
  "width": {{width}}
}

*/
// class Uemote extends BaseEmote {
//   late int bulgeDisplay;
//   late int inPlayerArea;
//   late int isDynamic;
// }
