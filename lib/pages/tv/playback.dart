import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// A remote target for the existing player inside the video or live layout.
class TvPlayback extends StatelessWidget {
  const TvPlayback({
    super.key,
    required this.controller,
    required this.status,
    required this.retry,
    required this.child,
  });

  final PlPlayerController controller;
  final Rx<DataStatus> status;
  final VoidCallback retry;
  final Widget child;

  void activate() {
    if (status.error) {
      retry();
    } else if (!controller.isFullScreen.value) {
      if (status.loaded) controller.triggerFullScreen();
    } else if (status.loaded) {
      controller.onDoubleTapCenter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = Listener(
      behavior: HitTestBehavior.opaque,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          Obx(() {
            if (status.error) {
              return Center(
                child: FilledButton.tonalIcon(
                  onPressed: retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('播放失败 · 确定重试'),
                ),
              );
            }
            if (status.loading && controller.videoController == null) {
              return const Center(
                child: CircularProgressIndicator(semanticsLabel: '正在加载…'),
              );
            }
            return const SizedBox.shrink();
          }),
        ],
      ),
    );
    // Both pages already forward pop attempts to the player. Let it close
    // the controls first even when the picture is still windowed.
    return Obx(
      () => PopScope(
        canPop: !controller.showControls.value,
        child: surface,
      ),
    );
  }
}

/// Keep the original seek preview visible while the key is held. A single
/// seek on release preserves pause and avoids a stream restart on every repeat.
class TvSeek {
  TvSeek(this.playback, this.key)
    : _source = playback.controller.dataSource,
      _fullScreen = playback.controller.isFullScreen.value {
    controller.onSeekStart(controller.position.value);
    _step(1);
    _repeat = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      if (!_active) {
        finish(commit: false);
        return;
      }
      // Preserve a precise tap and a brief hold, then accelerate long seeks.
      if (timer.tick < 3) return;
      _step(timer.tick >= 20 ? 6 : (timer.tick >= 8 ? 3 : 1));
    });
  }

  final TvPlayback playback;
  PlPlayerController get controller => playback.controller;
  final LogicalKeyboardKey key;
  final DataSource _source;
  final bool _fullScreen;
  Timer? _repeat;

  bool get _active =>
      playback.status.loaded &&
      controller.isFullScreen.value == _fullScreen &&
      (_fullScreen || controller.showControls.value) &&
      controller.duration.value > 0 &&
      !controller.controlsLock.value &&
      !controller.isLive &&
      identical(controller.dataSource, _source) &&
      controller.isSeeking.value;

  void _step(int multiplier) {
    if (!_active) return;
    final delta = controller.fastForBackwardInSeconds * multiplier;
    controller.seekPosition.value =
        (controller.seekPosition.value + (key == .arrowRight ? delta : -delta))
            .clamp(0, controller.duration.value);
  }

  void finish({required bool commit}) {
    _repeat?.cancel();
    _repeat = null;
    if (!controller.isSeeking.value) return;
    final apply = commit && _active;
    final seconds = controller.seekPosition.value.clamp(
      0,
      controller.duration.value,
    );
    // Match the original progress bar: the next tap starts at this request,
    // even before the decoder reports its new position asynchronously.
    if (apply) controller.position.value = seconds;
    controller.onSeekEnd();
    if (apply) {
      controller.seekTo(Duration(seconds: seconds));
    }
  }
}
