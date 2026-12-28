import 'dart:ui' as ui;

import 'package:canvas_danmaku/models/danmaku_content_item.dart';
import 'package:flutter/painting.dart';

/// Owns only the frames of this on-screen item. ImageProvider shares downloads
/// and decoding across items, including the live chat panel.
final class DanmakuImages {
  final List<DanmakuImage> spans;
  final _listeners = <ImageProvider, (ImageStream, ImageStreamListener)>{};
  final _frames = <ImageProvider, ImageInfo>{};
  final _placements = <(ImageProvider, Rect)>[];
  static final _paint = Paint()..filterQuality = FilterQuality.low;

  bool get hasFrames => _frames.isNotEmpty;

  DanmakuImages(this.spans, VoidCallback invalidate, VoidCallback repaint) {
    for (final span in spans) {
      final provider = span.provider;
      if (_listeners.containsKey(provider)) continue;
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener(
        (frame, synchronous) {
          if (!_listeners.containsKey(provider)) {
            frame.dispose();
            return;
          }
          final old = _frames[provider];
          _frames[provider] = frame;
          // Only the first frame changes text layout. Animated frames are
          // drawn separately so they never rasterize the text again.
          if (old == null) invalidate();
          old?.dispose();
          if (!synchronous) repaint();
        },
        // Keep the original text if the image could not be decoded.
        onError: (_, _) {},
      );
      _listeners[provider] = (stream, listener);
      stream.addListener(listener);
    }
  }

  void addTo(ui.ParagraphBuilder builder, String text, double fontSize) {
    var offset = 0;
    for (final span in spans) {
      final image = _frames[span.provider]?.image;
      if (image == null) continue;
      if (offset < span.start) {
        builder.addText(text.substring(offset, span.start));
      }
      final ratio = (image.width / image.height).clamp(0.25, 4.0);
      builder.addPlaceholder(
        fontSize * ratio,
        fontSize,
        ui.PlaceholderAlignment.middle,
      );
      offset = span.end;
    }
    if (offset < text.length) builder.addText(text.substring(offset));
  }

  void layout(ui.Paragraph paragraph, Offset offset) {
    _placements.clear();
    final boxes = paragraph.getBoxesForPlaceholders();
    for (final span in spans) {
      if (_placements.length == boxes.length) break;
      if (_frames.containsKey(span.provider)) {
        final rect = boxes[_placements.length].toRect().shift(offset);
        _placements.add((span.provider, rect));
      }
    }
  }

  void paint(Canvas canvas, Offset offset) {
    for (final (provider, rect) in _placements) {
      final image = _frames[provider]!.image;
      final src = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      canvas.drawImageRect(image, src, rect.shift(offset), _paint);
    }
  }

  void dispose() {
    for (final (stream, listener) in _listeners.values) {
      stream.removeListener(listener);
    }
    _listeners.clear();
    for (final frame in _frames.values) {
      frame.dispose();
    }
    _frames.clear();
    _placements.clear();
  }
}
