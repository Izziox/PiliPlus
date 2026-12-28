import 'dart:ui' as ui;

import 'package:PiliPlus/common/style.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:canvas_danmaku/utils/utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Frames extends ImageStreamCompleter {
  bool get listening => hasListeners;

  void emit(Color color) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(color, BlendMode.src);
    final picture = recorder.endRecording();
    setImage(ImageInfo(image: picture.toImageSync(32, 32)));
    picture.dispose();
  }

  void fail() => reportError(exception: Exception('unavailable'));
}

class _Provider extends ImageProvider<_Provider> {
  final frames = _Frames();
  int resolutions = 0;

  @override
  Future<_Provider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  void resolveStreamForKey(
    ImageConfiguration configuration,
    ImageStream stream,
    _Provider key,
    ImageErrorListener handleError,
  ) {
    resolutions++;
    stream.setCompleter(frames);
  }
}

const _key = ValueKey('screen');
const _red = Color(0xffff0000);
const _blue = Color(0xff0000ff);

Future<DanmakuController<void>> _screen(WidgetTester tester) async {
  late DanmakuController<void> controller;
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2),
        child: DefaultTextStyle(
          style: Style.danmaku,
          child: RepaintBoundary(
            key: _key,
            child: DanmakuScreen<void>(
              option: const DanmakuOption(fontSize: 24),
              createdController: (value) => controller = value,
            ),
          ),
        ),
      ),
    ),
  );
  return controller;
}

Future<int> _pixels(WidgetTester tester, Color color) async {
  final area = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  final image = area.toImageSync();
  final bytes = await tester.runAsync(image.toByteData);
  image.dispose();
  final rgba = color.toARGB32() << 8 & 0xffffffff | 0xff;
  var count = 0;
  for (int i = 0; i < bytes!.lengthInBytes; i += 4) {
    if (bytes.getUint32(i) == rgba) count++;
  }
  return count;
}

void main() {
  testWidgets('uses bundled fallback for emoji on the canvas', (tester) async {
    final controller = await _screen(tester);
    expect(DmUtils.fontFamily, 'Noto Sans CJK SC');
    expect(DmUtils.fontFamilyFallback, contains('Noto Color Emoji'));
    await tester.runAsync(() async {
      for (final (name, file) in const [
        ('Noto Sans CJK SC', 'NotoSansSC-Regular'),
        ('Noto Color Emoji', 'NotoColorEmoji'),
      ]) {
        final data = await rootBundle.load('assets/fonts/$file.ttf');
        await ui.loadFontFromList(
          Uint8List.sublistView(data),
          fontFamily: name,
        );
      }
    });
    controller.addDanmaku(DanmakuContentItem('中文 🥺🔥😂', type: .top));
    await tester.pump();
    final image = controller.staticDanmaku.first!.image!;
    final bytes = await tester.runAsync(image.toByteData);
    var colored = 0;
    for (int i = 0; i < bytes!.lengthInBytes; i += 4) {
      if (bytes.getUint8(i) - bytes.getUint8(i + 2) > 60) colored++;
    }
    expect(colored, greaterThan(250));
  });

  testWidgets(
    'static mixed emotes repaint without re-rasterizing every frame',
    (tester) async {
      final controller = await _screen(tester);
      final source = _Provider();
      final item = DanmakuContentItem<void>(
        'A[x][x]B',
        type: .top,
        selfSend: true,
        images: [
          (start: 1, end: 4, provider: source),
          (start: 4, end: 7, provider: source),
        ],
      );
      expect(controller.addDanmaku(item), isTrue);
      await tester.pump();
      final dm = controller.staticDanmaku.first!;
      final plainWidth = dm.width;
      expect(source.resolutions, 1);
      source.frames.emit(_red);
      await tester.pump();
      expect(dm.width, lessThan(plainWidth));
      expect(await _pixels(tester, _red), greaterThan(920));
      final textLayer = dm.image;
      source.frames.emit(_blue);
      await tester.pump();
      expect(identical(dm.image, textLayer), isTrue);
      expect(await _pixels(tester, _blue), greaterThan(920));
      expect(item.text, 'A[x][x]B');
      expect(controller.findSingleDanmaku(const Offset(400, 12))!.$2, same(dm));
      controller.updateOption(const DanmakuOption(fontSize: 32));
      await tester.pump();
      expect(await _pixels(tester, _blue), greaterThan(1800));
      controller.clear();
      expect(source.frames.listening, isFalse);
      await tester.pump();
      expect(await _pixels(tester, _blue), 0);
    },
  );

  testWidgets('whole-message images scroll and dispose on track removal', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final source = _Provider();
    source.frames.emit(_red);
    expect(
      controller.addDanmaku(
        DanmakuContentItem(
          '[doge]',
          images: [(start: 0, end: 6, provider: source)],
        ),
      ),
      isTrue,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(seconds: 2));
    final dm = controller.scrollDanmaku.first.single;
    expect(dm.width, closeTo(25.5, 0.1));
    expect(await _pixels(tester, _red), greaterThan(480));
    controller.updateOption(const DanmakuOption(area: 0));
    await tester.pump();
    expect(source.frames.listening, isFalse);
    expect(controller.trackCount, 0);
    expect(
      controller.addDanmaku(DanmakuContentItem('hi', selfSend: true)),
      isFalse,
    );
  });

  testWidgets('an image with no label can load with the stroke disabled', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final source = _Provider();
    controller.updateOption(const DanmakuOption(fontSize: 24, strokeWidth: 0));
    expect(
      controller.addDanmaku(
        DanmakuContentItem(
          '',
          type: .top,
          images: [(start: 0, end: 0, provider: source)],
        ),
      ),
      isTrue,
    );
    final dm = controller.staticDanmaku.first!;
    expect(dm.width, closeTo(24, 0.1));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(await _pixels(tester, _red), 0);
    source.frames.emit(_red);
    await tester.pump();
    expect(dm.width, closeTo(24, 0.1));
    expect(await _pixels(tester, _red), greaterThan(480));
  });

  testWidgets('cached emote replaces a cleared item in the same frame', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final source = _Provider();
    source.frames.emit(_blue);
    controller.addDanmaku(DanmakuContentItem('before', type: .top));
    await tester.pump();
    controller.clear();
    controller.addDanmaku(
      DanmakuContentItem(
        '[x]',
        type: .top,
        images: [(start: 0, end: 3, provider: source)],
      ),
    );
    await tester.pump();
    expect(await _pixels(tester, _blue), greaterThan(480));
  });

  testWidgets('scrolling emote can finish loading during a pause', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final source = _Provider();
    controller.updateOption(const DanmakuOption(fontSize: 24, strokeWidth: 0));
    controller.addDanmaku(
      DanmakuContentItem(
        '\u200b',
        images: [(start: 0, end: 1, provider: source)],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    controller.pause();
    final dm = controller.scrollDanmaku.first.single;
    final x = dm.xPosition;
    expect(x, inExclusiveRange(0, 776));
    source.frames.emit(_red);
    await tester.pump(const Duration(seconds: 1));
    expect(dm.xPosition, x);
    expect(await _pixels(tester, _red), greaterThan(480));
    controller.resume();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(dm.xPosition, lessThan(x));
    controller.clear();
    expect(source.frames.listening, isFalse);
  });

  testWidgets('a failed image leaves other emotes and the text usable', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final good = _Provider();
    final bad = _Provider();
    controller.addDanmaku(
      DanmakuContentItem(
        '[x]ok[y]',
        type: .top,
        images: [
          (start: 0, end: 3, provider: bad),
          (start: 5, end: 8, provider: good),
        ],
      ),
    );
    await tester.pump();
    final dm = controller.staticDanmaku.first!;
    final width = dm.width;
    bad.frames.fail();
    good.frames.emit(_blue);
    await tester.pump();
    expect(dm.width, lessThan(width));
    expect(dm.width, greaterThan(72));
    expect(await _pixels(tester, _blue), greaterThan(480));
    await tester.pump(const Duration(seconds: 6));
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(controller.staticDanmaku.nonNulls, isEmpty);
    expect(good.frames.listening, isFalse);
    expect(bad.frames.listening, isFalse);
  });

  testWidgets('failed images retain text and hidden items never load', (
    tester,
  ) async {
    final controller = await _screen(tester);
    final source = _Provider();
    final item = DanmakuContentItem<void>(
      '[bad]',
      type: .bottom,
      images: [(start: 0, end: 5, provider: source)],
    );
    controller.updateOption(const DanmakuOption(hideBottom: true));
    expect(controller.addDanmaku(item), isFalse);
    expect(source.resolutions, 0);
    controller.updateOption(const DanmakuOption());
    expect(controller.addDanmaku(item), isTrue);
    await tester.pump();
    final dm = controller.staticDanmaku.last!;
    final layer = dm.image;
    final width = dm.width;
    expect(layer, isNotNull);
    source.frames.fail();
    await tester.pump();
    expect(dm.image, same(layer));
    expect(dm.width, width);
    expect(dm.content.text, '[bad]');
    await tester.pumpWidget(const SizedBox());
    expect(source.frames.listening, isFalse);
  });
}
