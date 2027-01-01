import 'package:PiliPlus/pages/tv/mode.dart';
import 'package:PiliPlus/pages/tv/navigation.dart';
import 'package:PiliPlus/pages/tv/playback.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

final tvRoutes = TvRouteObserver();

class TvRouteObserver extends NavigatorObserver {
  Route<dynamic>? top;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    top = topRoute;
  }
}

class TvRemote extends StatefulWidget {
  const TvRemote({super.key, required this.child});
  final Widget child;

  @override
  State<TvRemote> createState() => _TvRemoteState();
}

/// Persistent side sheets share a route with their source. Keep remote input
/// inside the sheet and restore the source when its local history closes.
class TvFocusScope extends StatefulWidget {
  const TvFocusScope({super.key, required this.child});
  final Widget child;

  @override
  State<TvFocusScope> createState() => _TvFocusScopeState();
}

class _TvFocusScopeState extends State<TvFocusScope> {
  _TvRemoteState? _remote;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_remote == null) {
      _remote = context.findAncestorStateOfType<_TvRemoteState>();
      _remote?._openScope(this);
    }
  }

  @override
  void dispose() {
    _remote?._closeScope(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

typedef _RemoteScope = ({
  _TvFocusScopeState state,
  Route<dynamic>? route,
  RemoteTarget? source,
});

class _TvRemoteState extends State<TvRemote> with WidgetsBindingObserver {
  final _scopes = <_RemoteScope>[];
  final _memory = Expando<RemoteTarget>();
  final _controlMemory = Expando<({RemoteTarget target, Object? identity})>();
  final _ring = ValueNotifier<Rect?>(null);
  Route<dynamic>? _route;
  RemoteTarget? _target;
  RemoteTarget? _toolbar;
  GridCell? _column;
  PointerDownEvent? _tap;
  TvSeek? _seek;
  LogicalKeyboardKey? _held;
  bool _prompted = false;
  bool _moved = false;
  bool _wasFull = false;
  bool _rescan = true;

  RenderBox get _root => context.findRenderObject()! as RenderBox;
  bool get _enabled => TvSettings.enabled.value;
  EditableTextState? get _editable {
    final focus = FocusManager.instance.primaryFocus?.context;
    return focus?.widget is EditableText
        ? (focus as StatefulElement).state as EditableTextState
        : focus?.findAncestorStateOfType<EditableTextState>();
  }

  bool get _editing => _editable != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addEarlyKeyEventHandler(_handle);
    TvSettings.enabled.addListener(_modeChanged);
    WidgetsBinding.instance.addPostFrameCallback(_track);
  }

  @override
  void dispose() {
    _cancel();
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeEarlyKeyEventHandler(_handle);
    TvSettings.enabled.removeListener(_modeChanged);
    _ring.dispose();
    super.dispose();
  }

  void _modeChanged() {
    _cancel();
    _rescan = true;
    if (!_enabled) _ring.value = null;
    if (GlobalData().horizontalScreen) {
      fullMode();
    } else {
      portraitUpMode();
    }
    WidgetsBinding.instance.scheduleFrame();
  }

  void _cancel() {
    _tap = null;
    _held = null;
    _seek?.finish(commit: false);
    _seek = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != .resumed) _cancel();
  }

  void _changeRoute() {
    if (tvRoutes.top == _route) return;
    _cancel();
    _toolbar = null;
    _column = null;
    _wasFull = false;
    _route = tvRoutes.top;
    _target = _route == null ? null : _memory[_route!];
    _moved = _target != null;
    _rescan = true;
  }

  void _openScope(_TvFocusScopeState scope) {
    if (!mounted) return;
    _changeRoute();
    _scopes.add((
      state: scope,
      route: ModalRoute.of(scope.context),
      source: _target,
    ));
    _target = null;
    _toolbar = null;
    _column = null;
    _moved = false;
    _rescan = true;
    WidgetsBinding.instance.scheduleFrame();
  }

  void _closeScope(_TvFocusScopeState scope) {
    final index = _scopes.indexWhere((entry) => entry.state == scope);
    if (index < 0) return;
    final last = index == _scopes.length - 1;
    final entry = _scopes.removeAt(index);
    if (entry.route != null && entry.source != null) {
      _memory[entry.route!] = entry.source;
    }
    if (!mounted || !last || _route != entry.route) return;
    _target = entry.source;
    _toolbar = null;
    _column = null;
    _moved = _target != null;
    _rescan = true;
    WidgetsBinding.instance.scheduleFrame();
  }

  List<Candidate> _items() {
    final page = _route;
    final region = _scopes
        .where((e) => e.route == page && e.state.mounted)
        .lastOrNull;
    if (region != null) return visibleTargets(region.state.context, _root);
    final scope = page is ModalRoute ? page.subtreeContext : null;
    final items = visibleTargets(scope ?? context, _root);
    // SmartDialog uses an overlay outside Navigator. A blocking mask makes
    // the route fail hit testing, so only the dialog's buttons remain.
    return items.isEmpty && scope != null
        ? visibleTargets(context, _root)
        : items;
  }

  void _select(Candidate? item) {
    if (item?.target.gridCell()?.grid != _column?.grid) _column = null;
    _target = item?.target;
    if (item != null && _route != null) _memory[_route!] = item.target;
    final player = item?.target.parentPlayer;
    if (player != null && !item!.target.timeline) {
      _controlMemory[player.controller] = (
        target: item.target,
        identity: item.target.controlIdentity,
      );
    }
    _ring.value = item?.rect.intersect(Offset.zero & _root.size);
  }

  // Observe taps without joining the gesture arena. A drag, multi-touch or
  // cancelled pointer must not move the remote's return position.
  void _touch(PointerEvent event) {
    if (!_enabled) return;
    if (event is PointerDownEvent) {
      _changeRoute();
      _tap = _tap == null && event.buttons == kPrimaryButton ? event : null;
      return;
    }
    final down = _tap;
    if (down == null || down.pointer != event.pointer) return;
    if (event is PointerCancelEvent ||
        (down.position - event.position).distance > kTouchSlop) {
      _tap = null;
    } else if (event is PointerUpEvent) {
      _tap = null;
      final item = tappedTarget(_items(), _root, down.localPosition);
      if (item == null) return;
      if (item.target.parentPlayer == null) _toolbar = null;
      _moved = true;
      _column = null;
      _select(item);
    }
  }

  Candidate? _firstControl(List<Candidate> items, Candidate surface) {
    // The lock button appears a frame before the bottom bar slides in.
    // Wait for a visible playback control unless the player is locked.
    final playback = surface.target.player!;
    final locked = playback.controller.controlsLock.value;
    final bottom = surface.rect.bottom - surface.rect.height * .2;
    final previous = _controlMemory[playback.controller];
    Candidate? first;
    for (final item in items) {
      if (item.target.parentPlayer != playback ||
          item.target.timeline ||
          !locked && item.rect.center.dy <= bottom) {
        continue;
      }
      if (previous != null &&
          (item.target.element == previous.target.element ||
              previous.identity != null &&
                  item.target.controlIdentity == previous.identity)) {
        return item;
      }
      if (first == null || item.rect.left < first.rect.left) first = item;
    }
    return first;
  }

  void _controls(Candidate surface, bool visible) {
    _held = null;
    _toolbar = visible ? surface.target : null;
    surface.target.player!.controller.controls = visible;
    _select(surface);
    _rescan = true;
  }

  void _track(Duration time) {
    if (!mounted) return;
    // Observe frames the app already paints. Do not start an idle ticker.
    WidgetsBinding.instance.addPostFrameCallback(_track);
    if (!_enabled) return;
    _changeRoute();
    if (_editing) {
      _ring.value = null;
      return;
    }
    // A loading viewport can become interactive without changing its element.
    // Switch to the newly available cards instead of outlining the whole list.
    if (_target?.element.mounted == true &&
        _target!.element.widget is Scrollable) {
      final items = _items();
      if (!items.any((e) => e.target.element == _target?.element)) {
        _select(initialTarget(items));
      }
    }
    final toolbar = _toolbar;
    if (toolbar != null &&
        (!toolbar.element.mounted ||
            toolbar.player?.controller.showControls.value != true)) {
      _toolbar = null;
      _target = toolbar;
      _rescan = true;
    }
    final rect = _target?.bounds(_root);
    final player = rect == null ? null : _target?.player;
    if (player != null &&
        player.controller.isFullScreen.value &&
        !player.controller.showControls.value &&
        !player.status.error) {
      _wasFull = true;
      _ring.value = null;
      return;
    }
    if (_wasFull) {
      _wasFull = false;
      _cancel();
      _rescan = true;
    }
    if (rect == null || _rescan || !_moved && rect.height < 84) {
      _rescan = false;
      final items = _items();
      final surface = items.where((e) => e.target.player != null).firstOrNull;
      if (surface != null &&
          (surface.target.player!.controller.isFullScreen.value ||
              _toolbar?.element == surface.target.element) &&
          !surface.target.player!.status.error) {
        final playback = surface.target.player!;
        if (playback.controller.showControls.value) {
          _toolbar = surface.target;
          _select(_firstControl(items, surface));
        } else {
          _select(surface);
          _ring.value = null;
        }
        return;
      }
      final previous = items
          .where((e) => e.target.element == _target?.element)
          .firstOrNull;
      _select(_moved && previous != null ? previous : initialTarget(items));
    } else {
      _ring.value = rect.intersect(Offset.zero & _root.size);
    }
  }

  KeyEventResult _handle(KeyEvent event) {
    final key = event.logicalKey;
    if (!_enabled) {
      if (!_prompted &&
          TvSettings.promptOnDirection &&
          key.direction &&
          event is KeyDownEvent &&
          !_editing) {
        final page = tvRoutes.top;
        if (page is ModalRoute && page.subtreeContext != null) {
          _prompted = true;
          showTvMode(page.subtreeContext!);
          return .handled;
        }
      }
      return .ignored;
    }
    _changeRoute();
    final editable = _editable;
    if (editable != null) {
      final leaveDown = key == .arrowDown && editable.widget.maxLines == 1;
      if (leaveDown || key == .goBack || key == .escape) {
        if (event is KeyDownEvent) {
          if ((key == .goBack || key == .escape) &&
              editable.widget.textInputAction == TextInputAction.search) {
            _cancel();
            _route?.navigator?.maybePop();
            return .handled;
          }
          final items = _items();
          final input = items
              .where((e) => e.target.element == editable.context)
              .firstOrNull;
          FocusManager.instance.primaryFocus?.unfocus();
          _moved = true;
          final next = leaveDown && input != null
              ? neighbor(items, input, key, _root) ?? input
              : input;
          _select(next);
          if (leaveDown) next?.target.reveal(key);
        }
        return .handled;
      }
      return .ignored;
    }
    if (key == .goBack || key == .escape) {
      if (event is KeyDownEvent && !event.synthesized) {
        final seeking = _seek != null;
        _cancel();
        if (seeking) return .handled;
        if (SmartDialog.checkExist()) {
          SmartDialog.dismiss();
        } else {
          _route?.navigator?.maybePop();
        }
      }
      return .handled;
    }
    if (!key.direction && !key.confirm && !key.menu) return .ignored;
    if (event is KeyUpEvent) {
      if (key == _held) {
        _seek?.finish(commit: !event.synthesized);
        _seek = null;
        _held = null;
      }
      return .handled;
    }
    if (event.synthesized) return .handled;
    if (event is KeyRepeatEvent) {
      if (_held != key || !key.direction) return .handled;
      if (_seek != null) {
        // TvSeek owns the repeat clock, independent of firmware key rates.
        return .handled;
      }
    } else {
      _cancel();
      if (key.direction) _held = key;
    }
    final items = _items();
    final surface = items.where((e) => e.target.player != null).firstOrNull;
    final playback = surface?.target.player;
    final focused = items
        .where((e) => e.target.element == _target?.element)
        .firstOrNull;
    final full = playback?.controller.isFullScreen.value ?? false;
    if (surface != null &&
        playback != null &&
        (full ||
            focused?.target.player == playback ||
            focused?.target.parentPlayer == playback ||
            _toolbar != null)) {
      final player = playback.controller;
      if (player.controlsLock.value && playback.status.loaded) {
        if (key.confirm && player.showControls.value) {
          player.onLockControl(false);
          _rescan = true;
        } else {
          _controls(surface, true);
        }
        return .handled;
      }
      if (key.menu) {
        if (playback.status.loaded) {
          _controls(surface, !player.showControls.value);
        }
        return .handled;
      }
      if (full && (!player.showControls.value || playback.status.error)) {
        if (key.confirm) {
          playback.activate();
        } else if (key.vertical && playback.status.loaded) {
          _controls(surface, true);
        } else if (!key.vertical &&
            !player.isLive &&
            playback.status.loaded &&
            player.duration.value > 0 &&
            event is KeyDownEvent) {
          _seek = TvSeek(playback, key);
        }
        return .handled;
      }
      if (player.showControls.value) player.hideTaskControls();
    }
    final controls =
        surface != null &&
        (full || _toolbar != null) &&
        playback!.controller.showControls.value;
    if (controls) {
      items.removeWhere((e) => e.target.parentPlayer != playback);
    }
    final current = controls
        ? (focused?.target.parentPlayer == playback
              ? focused
              : _firstControl(items, surface))
        : focused ?? initialTarget(items);
    if (current == null) return .handled;
    _moved = true;
    if (key.menu) {
      final action =
          current.target.openMenu ??
          cardMenu(items, current)?.activate ??
          current.target.secondaryAction;
      if (action != null) {
        _select(current);
        action();
      }
      return .handled;
    }
    final web = current.target.webContent;
    if (web != null) {
      _select(current);
      final route = _route;
      web.onKey(key).then((handled) {
        if (handled ||
            !mounted ||
            !_enabled ||
            _route != route ||
            _target?.element != current.target.element) {
          return;
        }
        if (key == .arrowUp) {
          _select(neighbor(_items(), current, key, _root) ?? current);
        }
      });
      return .handled;
    }
    if (key.confirm) {
      _select(current);
      (current.target.activate ?? current.target.secondaryAction)?.call();
      return .handled;
    }
    if (!key.vertical && current.target.timeline) {
      _select(current);
      if (event is KeyDownEvent) _seek = TvSeek(playback!, key);
      return .handled;
    }
    if (!key.vertical && current.target.adjustable) {
      _select(current);
      current.target.adjust(key);
      return .handled;
    }
    final reader = current.target.reader;
    if (reader != null &&
        reader.axis == (key.vertical ? Axis.vertical : Axis.horizontal) &&
        current.target.scrollPastEdge(key, current.rect)) {
      _select(current);
      return .handled;
    }
    if (key.vertical) {
      _column ??= current.target.gridCell();
    } else {
      _column = null;
    }
    final row = current.target.adjacentRow(key, column: _column?.index);
    final next = controls && current.target.timeline && key == .arrowDown
        ? _firstControl(items, surface)
        : row == null
        ? neighbor(items, current, key, _root)
        : items.where((e) => e.target.gridCell() == row.cell).firstOrNull;
    if (next != null) {
      _select(next);
      next.target.reveal(key);
    } else if (current.target.scrollPastEdge(
      key,
      current.rect,
      rowStride: row?.stride,
    )) {
      final route = _route;
      // A final scroll can expose just the bottom padding. Retain the card
      // instead of re-ranking its corner menu by the old screen position.
      final slot =
          row?.cell ?? (key.vertical ? current.target.gridCell() : null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || tvRoutes.top != route || !_enabled) return;
        final moved = _items();
        if (slot != null) {
          final card = moved
              .where((e) => e.target.gridCell() == slot)
              .firstOrNull;
          if (card != null) {
            _select(card);
            card.target.reveal(key);
          }
          return;
        }
        moved.sort(
          (a, b) =>
              (a.rect.center - current.rect.center).distanceSquared.compareTo(
                (b.rect.center - current.rect.center).distanceSquared,
              ),
        );
        _select(moved.firstOrNull);
      });
    }
    return .handled;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Listener(
        onPointerDown: _touch,
        onPointerMove: _touch,
        onPointerCancel: _touch,
        onPointerUp: _touch,
        child: widget.child,
      ),
      ValueListenableBuilder<Rect?>(
        valueListenable: _ring,
        builder: (_, rect, _) => rect == null
            ? const SizedBox.shrink()
            : Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('tv-focus'),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: const Color(0xffff5791),
                        width: 3,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x88000000),
                          blurRadius: 3,
                          blurStyle: BlurStyle.outer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    ],
  );
}
