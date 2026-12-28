import 'package:PiliPlus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/live_room/danmaku_images.dart';
import 'package:flutter_test/flutter_test.dart';

const _extra = LiveDanmaku(id: 'id', mid: 1, dmType: 0, ts: 2, ct: 3);
const _emote = {'url': '//i0.hdslb.com/bfs/live/test', 'width': 48};

void main() {
  test('mixed emotes keep UTF-16 offsets and literal tokens', () {
    const text = '火🔥[a+][a+]![a+][未知]';
    final message = DanmakuMsg(
      name: '',
      text: text,
      extra: _extra,
      emots: BaseEmote.parseMap({
        '[a+]': _emote,
        '[a+]!': {'url': 'https://i0.hdslb.com/second'},
        '': _emote,
      }),
    );
    final images = message.overlayImages()!;
    expect(images.map((span) => text.substring(span.start, span.end)), [
      '[a+]',
      '[a+]!',
      '[a+]',
    ]);
    expect(identical(images.first.provider, images.last.provider), isTrue);
    expect(message.text, text);
  });

  test('standalone emote takes priority over embedded tokens', () {
    final message = DanmakuMsg(
      name: '',
      text: '[doge] test',
      extra: _extra,
      emots: BaseEmote.parseMap({'[doge]': _emote}),
      uemote: BaseEmote.tryParse({..._emote, 'emoticon_unique': 'official_1'}),
    );
    final image = message.overlayImages()!.single;
    expect(image.start, 0);
    expect(image.end, message.text.length);
    expect(message.uemote!.isOfficial, isTrue);
    expect(message.uemote!.height, 48);
    expect(message.uemote!.url, 'https://i0.hdslb.com/bfs/live/test');
  });

  test(
    'invalid metadata leaves text intact without dropping valid neighbors',
    () {
      final map = BaseEmote.parseMap({
        '': _emote,
        '[ok]': {..._emote, 'width': -1, 'height': 'bad'},
        '[bad]': {'url': 'file:///tmp/foo'},
        '[empty]': {},
        '[null]': null,
      });
      expect(map!.keys, ['[ok]']);
      expect(map['[ok]']!.width, greaterThan(0));
      expect(BaseEmote.parseMap([]), isNull);
      expect(BaseEmote.parseMap({'': _emote}), isNull);
      expect(BaseEmote.tryParse({'url': 'https://'}), isNull);
      const message = DanmakuMsg(name: '', text: '[doge]', extra: _extra);
      expect(message.overlayImages(), isNull);
    },
  );
}
