import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/utils/global_data.dart';

class DanmakuMsg {
  final String name;
  final String text;
  final Map<String, BaseEmote>? emots;
  final BaseEmote? uemote;
  final Owner? reply;
  final LiveDanmaku extra;
  final UinfoMedal? medalInfo;

  const DanmakuMsg({
    required this.name,
    required this.text,
    this.emots,
    this.uemote,
    this.reply,
    required this.extra,
    this.medalInfo,
  });

  /// Ranges are in the original message, so selection, copy and reports keep
  /// the server text even when a token is displayed as an image.
  Iterable<({int start, int end, BaseEmote emote})> get emoteRanges sync* {
    if (uemote case final emote?) {
      yield (start: 0, end: text.length, emote: emote);
      return;
    }
    final map = emots;
    if (map == null || map.isEmpty) return;
    final keys = map.keys.where((key) => key.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    if (keys.isEmpty) return;
    final pattern = RegExp(keys.map(RegExp.escape).join('|'));
    for (final match in pattern.allMatches(text)) {
      yield (start: match.start, end: match.end, emote: map[match[0]]!);
    }
  }

  factory DanmakuMsg.fromPrefetch(Map<String, dynamic> obj) {
    final user = obj['user'];
    final checkInfo = obj['check_info'];
    Owner? reply;
    if (obj['reply'] case final Map map) {
      final replyMid = map['reply_mid'];
      if (replyMid != null && replyMid != 0) {
        reply = Owner(
          mid: replyMid,
          name: map['reply_uname'],
        );
      }
    }
    return DanmakuMsg(
      name: user['base']['name'],
      text: obj['text'],
      emots: BaseEmote.parseMap(obj['emots']),
      uemote: BaseEmote.tryParse(obj['emoticon']),
      reply: reply,
      extra: LiveDanmaku(
        id: obj['id_str'],
        mid: user['uid'],
        dmType: obj['dm_type'],
        ts: checkInfo['ts'],
        ct: checkInfo['ct'],
      ),
      medalInfo: GlobalData().showMedal
          ? UinfoMedal.lightMedal(user['medal'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'text': text,
    'emots': ?emots,
    'uemote': ?uemote?.toJson(),
    'reply': ?reply?.toJson(),
    'extra': extra.toJson(),
    'medal': ?medalInfo?.toJson(),
  };
}
