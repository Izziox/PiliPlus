import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/pages/tv/episodes.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class TvPlayer extends StatefulWidget {
  const TvPlayer({
    super.key,
    required this.child,
    required this.title,
    required this.ready,
    required this.failed,
    required this.playing,
    required this.danmaku,
    required this.qualities,
    required this.quality,
    required this.onQuality,
    required this.onToggle,
    required this.onDanmaku,
    required this.onRetry,
    required this.onExit,
    this.live = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.step = const Duration(seconds: 10),
    this.onSeek,
    this.speed = 1,
    this.speeds = const [],
    this.onSpeed,
    this.episodes,
    this.onEpisode,
  });

  final Widget child;
  final String title;
  final bool ready, failed, playing, danmaku, live;
  final Duration position, duration, step;
  final List<String> qualities;
  final int quality;
  final List<double> speeds;
  final double speed;
  final ValueChanged<int> onQuality;
  final ValueChanged<double>? onSpeed;
  final ValueChanged<Duration>? onSeek;
  final TvEpisodes? episodes;
  final ValueChanged<BaseEpisodeItem>? onEpisode;
  final VoidCallback onToggle, onDanmaku, onRetry, onExit;

  @override
  State<TvPlayer> createState() => _TvPlayerState();
}

class _TvPlayerState extends State<TvPlayer> implements PopEntry<Object?> {
  ModalRoute<dynamic>? _route;
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(true);
  bool _controls = false;
  int _button = 0;
  Duration? _preview;
  LogicalKeyboardKey? _held;

  TvEpisodes? get _episodes =>
      !widget.live && widget.episodes?.available == true
      ? widget.episodes
      : null;
  int get _lastButton => widget.live
      ? 1
      : _episodes == null
      ? 2
      : _episodes!.hasNext
      ? 4
      : 3;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route == route) return;
    _route?.unregisterPopEntry(this);
    _route = route?..registerPopEntry(this);
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  void _setControls(bool visible) {
    _controls = visible;
    canPopNotifier.value = !visible || !widget.ready;
  }

  @override
  void onPopInvoked(bool didPop) => onPopInvokedWithResult(didPop, null);

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      widget.onExit();
    } else if (_controls) {
      setState(() => _setControls(false));
    }
  }

  @override
  void didUpdateWidget(TvPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.ready || widget.live != oldWidget.live) {
      _held = null;
      _preview = null;
    }
    _setControls(_controls && !widget.failed);
    _button = _button.clamp(0, _lastButton);
  }

  void _cancelSeek() {
    if (_held != null && mounted) {
      setState(() {
        _held = null;
        _preview = null;
      });
    }
  }

  void _seek(KeyEvent event) {
    if (widget.live || widget.duration <= Duration.zero) return;
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      if (key != _held) return;
      final target = _preview;
      _cancelSeek();
      if (target != null && !event.synthesized) widget.onSeek?.call(target);
      return;
    }
    if (event is KeyRepeatEvent && key != _held) return;
    setState(() {
      _held = key;
      final offset = key == .arrowRight ? widget.step : -widget.step;
      final target = (_preview ?? widget.position) + offset;
      _preview = target < Duration.zero
          ? Duration.zero
          : target > widget.duration
          ? widget.duration
          : target;
    });
  }

  Future<void> _activate() async {
    switch (_button) {
      case 0:
        final choices = widget.qualities;
        if (choices.isEmpty) return;
        final index = await showTvChoices(
          context,
          '画质',
          choices,
          selected: widget.quality,
        );
        if (mounted &&
            index != null &&
            index != widget.quality &&
            index < widget.qualities.length &&
            widget.qualities[index] == choices[index]) {
          widget.onQuality(index);
        }
      case 1:
        widget.onDanmaku();
      case 2:
        final speeds = {...widget.speeds, widget.speed}.toList()..sort();
        final index = await showTvChoices(context, '倍速', [
          for (final speed in speeds) '$speed×',
        ], selected: speeds.indexOf(widget.speed));
        if (mounted && index != null) widget.onSpeed?.call(speeds[index]);
      case 3:
        final episodes = _episodes;
        if (episodes == null) return;
        final choice = await showTvChoices(
          context,
          '选集',
          List.generate(episodes.items.length, episodes.label),
          selected: episodes.index,
        );
        if (!mounted || choice == null || !widget.ready) return;
        final current = _episodes;
        if (current == null || current.index == choice) return;
        final item = current.items.elementAtOrNull(choice);
        if (item != null && item.cid == episodes.items[choice].cid) {
          widget.onEpisode?.call(item);
        }
      case 4:
        final episodes = _episodes;
        if (episodes != null && episodes.hasNext) {
          widget.onEpisode?.call(episodes.items[episodes.index + 1]);
        }
    }
  }

  void _handle(KeyEvent event) {
    final key = event.logicalKey;
    if (widget.failed) {
      if (key.isConfirm) widget.onRetry();
      return;
    }
    if (!widget.ready) return;
    if (!_controls && (key == .arrowLeft || key == .arrowRight)) {
      _seek(event);
      return;
    }
    if (event is KeyUpEvent) return;
    _cancelSeek();
    if (!_controls) {
      if (key.isConfirm) {
        widget.onToggle();
      } else {
        setState(() => _setControls(true));
      }
    } else if (key.isConfirm) {
      _activate();
    } else if (key == .arrowLeft || key == .arrowRight) {
      setState(
        () => _button = (_button + (key == .arrowRight ? 1 : -1)).clamp(
          0,
          _lastButton,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => TvRemote(
    onKey: _handle,
    repeatScope: () => (_controls, widget.ready, widget.live),
    onCancel: _cancelSeek,
    child: Material(
      color: Colors.black,
      child: Stack(
        fit: .expand,
        children: [
          IgnorePointer(child: widget.child),
          if (widget.failed)
            Center(
              child: TvHighlight(
                active: true,
                onTap: widget.onRetry,
                child: const Text('播放失败 · 确定重试'),
              ),
            )
          else if (!widget.ready)
            const Center(
              child: Text(
                '正在加载…',
                style: TextStyle(color: Colors.white, fontSize: 22),
              ),
            )
          else if (_controls || !widget.playing || _preview != null)
            Align(alignment: .bottomCenter, child: _bar()),
        ],
      ),
    ),
  );

  Widget _bar() {
    final position = _preview ?? widget.position;
    final labels = [
      '画质 ${widget.qualities.elementAtOrNull(widget.quality) ?? '默认'}',
      widget.danmaku ? '弹幕 开' : '弹幕 关',
      if (!widget.live) '倍速 ${widget.speed}×',
      if (_episodes != null) '选集',
      if (_episodes?.hasNext == true) '下一集',
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: .topCenter,
          end: .bottomCenter,
          colors: [Colors.transparent, Color(0xe6111420), Colors.black],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(36, 48, 36, 24),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 18),
          child: Column(
            mainAxisSize: .min,
            children: [
              Row(
                children: [
                  Icon(
                    widget.playing ? Icons.play_arrow : Icons.pause,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _episodes != null
                          ? '${widget.title} · ${_episodes!.label(_episodes!.index)}'
                          : widget.title,
                      maxLines: 1,
                      overflow: .ellipsis,
                    ),
                  ),
                  Text(
                    widget.live
                        ? '直播'
                        : '${DurationUtils.formatDuration(position.inSeconds)} / ${DurationUtils.formatDuration(widget.duration.inSeconds)}',
                  ),
                ],
              ),
              if (!widget.live)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                    color: const Color(0xffff89ad),
                    backgroundColor: Colors.white24,
                    value: widget.duration <= Duration.zero
                        ? 0
                        : (position.inMilliseconds /
                                  widget.duration.inMilliseconds)
                              .clamp(0, 1),
                  ),
                ),
              if (_controls)
                Row(
                  children: [
                    for (var index = 0; index < labels.length; index++)
                      Flexible(
                        child: TvHighlight(
                          active: index == _button,
                          onTap: () {
                            setState(() => _button = index);
                            _activate();
                          },
                          child: Text(labels[index]),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
