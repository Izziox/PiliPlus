import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/pages/tv/card.dart';
import 'package:PiliPlus/pages/tv/playback.dart';
import 'package:PiliPlus/pages/tv/web_content.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

extension TvKey on LogicalKeyboardKey {
  bool get vertical => this == .arrowUp || this == .arrowDown;
  bool get direction => vertical || this == .arrowLeft || this == .arrowRight;
  bool get confirm => this == .select || this == .enter || this == .numpadEnter;
  bool get menu => this == .contextMenu || this == .tvContentsMenu;
  bool get forward => this == .arrowDown || this == .arrowRight;
}

/// Reuse the actions exposed by InkWell, buttons and GestureDetector. Keep
/// element identity across rebuilds but always read the current callback.
class RemoteTarget {
  RemoteTarget(this.element);
  final Element element;
  VoidCallback? get openMenu => switch (element.widget) {
    TvCard(:final onMenu) => onMenu,
    TvWebContent(:final onMenu) => onMenu,
    _ => null,
  };

  // Read only the nearest gesture owner: a nested button must not invoke its
  // enclosing card's long press. Existing overflow menus take priority.
  VoidCallback? get secondaryAction {
    final box = element.renderObject;
    if (box is RenderSemanticsAnnotations) return box.properties.onLongPress;
    if (box is! RenderSemanticsGestureHandler) return null;
    final owner = element.findAncestorWidgetOfExactType<GestureDetector>();
    return box.onLongPress ?? owner?.onSecondaryTap;
  }

  ScrollPosition? get reader {
    if (element.widget is! Scrollable) return null;
    final position =
        ((element as StatefulElement).state as ScrollableState).position;
    return position is! PageMetrics &&
            position.hasContentDimensions &&
            position.maxScrollExtent > position.minScrollExtent &&
            position.physics.allowUserScrolling
        ? position
        : null;
  }

  TvPlayback? get player => switch (element.widget) {
    final TvPlayback p => p,
    _ => null,
  };

  TvWebContent? get webContent => switch (element.widget) {
    final TvWebContent content => content,
    _ => null,
  };

  TvPlayback? get parentPlayer =>
      element.findAncestorWidgetOfExactType<TvPlayback>();

  bool get timeline {
    if (element.widget case ProgressBar(:final onSeek, :final total)) {
      final playback = parentPlayer;
      return onSeek != null &&
          total > 0 &&
          playback != null &&
          playback.status.loaded &&
          !playback.controller.isLive &&
          !playback.controller.controlsLock.value;
    }
    return false;
  }

  Object? get controlIdentity {
    final tooltip = element.findAncestorWidgetOfExactType<Tooltip>()?.message;
    if (tooltip != null) return ('tooltip', tooltip);
    final button = element.findAncestorWidgetOfExactType<ComBtn>();
    if (button?.key != null) return ('key', button!.key);
    final icon = button?.icon;
    return icon is Icon ? ('icon', icon.icon) : null;
  }

  bool get adjustable => switch (element.widget) {
    Slider(:final onChanged, :final min, :final max) =>
      onChanged != null && max > min,
    _ => false,
  };

  // Use the public Slider callbacks so the existing settings keep their
  // rounding, preview and persistence rules. Up/down still leave the slider.
  void adjust(LogicalKeyboardKey key) {
    if (element.widget case final Slider slider when adjustable) {
      final step = (slider.max - slider.min) / (slider.divisions ?? 20);
      final value = (slider.value + (key.forward ? step : -step)).clamp(
        slider.min,
        slider.max,
      );
      if (value == slider.value) return;
      slider.onChangeStart?.call(slider.value);
      slider.onChanged!(value);
      slider.onChangeEnd?.call(value);
    }
  }

  // Only use a real overflow button. A corner action may also be a delete,
  // follow or watch-later shortcut, which must never fire on MENU.
  bool get isOverflow {
    if (element.findAncestorStateOfType<PopupMenuButtonState>() != null) {
      return true;
    }
    final button = element.findAncestorWidgetOfExactType<IconButton>();
    final icon = button?.icon;
    return icon is Icon &&
        const [
          Icons.more_vert,
          Icons.more_vert_outlined,
          Icons.more_horiz,
          Icons.more_horiz_outlined,
        ].contains(icon.icon);
  }

  VoidCallback? get activate => switch (element.widget) {
    TvCard(:final onActivate) => onActivate,
    TvPlayback p => p.activate,
    ProgressBar() when timeline => parentPlayer!.activate,
    EditableText() =>
      ((element as StatefulElement).state as EditableTextState).requestKeyboard,
    _ => switch (element.renderObject) {
      RenderSemanticsAnnotations box => box.properties.onTap,
      RenderSemanticsGestureHandler box => box.onTap,
      _ => null,
    },
  };

  Rect? bounds(RenderBox root) {
    if (!element.mounted) return null;
    final box = element.renderObject;
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(root),
      Offset.zero & box.size,
    );
    if (!rect.isFinite || rect.shortestSide < 8) return null;
    final screen = Offset.zero & root.size;
    final visible = rect.intersect(screen);
    if (visible.isEmpty) return null;
    // A modal barrier, a hidden PageView or a clipped sliver may share exactly
    // the same screen coordinates as an active control.
    final hits = BoxHitTestResult();
    root.hitTest(hits, position: visible.center);
    return hits.path.any((e) => e.target == box) ? rect : null;
  }

  ScrollPosition? _scroll(Axis axis) {
    final own = reader;
    final position = own?.axis == axis
        ? own
        : Scrollable.maybeOf(element, axis: axis)?.position;
    // PageView has its own tab selection. Only scroll ordinary lists/grids.
    if (position == null ||
        position is PageMetrics ||
        !position.hasContentDimensions) {
      return null;
    }
    return position;
  }

  // A grid may keep the preceding row behind a toolbar, outside hit testing.
  // Identify the card by its slot, excluding small actions inside the card.
  GridCell? gridCell({bool cardOnly = true}) {
    final box = element.renderObject;
    if (box is! RenderBox) return null;
    for (RenderObject? child = box; child != null; child = child.parent) {
      final grid = child.parent;
      if (grid is! RenderSliverGrid || child is! RenderBox) continue;
      if (cardOnly &&
          (box.size.width < child.size.width * .6 ||
              box.size.height < child.size.height * .6)) {
        return null;
      }
      return (grid: grid, index: grid.indexOf(child));
    }
    return null;
  }

  ({GridCell cell, double stride})? adjacentRow(
    LogicalKeyboardKey key, {
    int? column,
  }) {
    if (!key.vertical) return null;
    final current = gridCell();
    if (current == null) return null;
    final grid = current.grid;
    if (grid.constraints.axisDirection != AxisDirection.down) return null;
    final layout = grid.gridDelegate.getLayout(grid.constraints);
    if (layout is! SliverGridRegularTileLayout) return null;
    final columns = layout.crossAxisCount;
    var index =
        (current.index ~/ columns + (key.forward ? 1 : -1)) * columns +
        (column ?? current.index) % columns;
    if (index < 0) return null;
    final count = element
        .findAncestorWidgetOfExactType<SliverGrid>()
        ?.delegate
        .estimatedChildCount;
    if (count != null && index >= count) {
      // A short final row ends at its last card. Do not wrap to a menu.
      if (index ~/ columns * columns >= count) return null;
      index = count - 1;
    }
    return (cell: (grid: grid, index: index), stride: layout.mainAxisStride);
  }

  void reveal(LogicalKeyboardKey key) {
    final position = _scroll(key.vertical ? Axis.vertical : Axis.horizontal);
    position?.ensureVisible(
      element.renderObject!,
      alignmentPolicy: key.forward
          ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
          : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  bool scrollPastEdge(LogicalKeyboardKey key, Rect rect, {double? rowStride}) {
    final p = _scroll(key.vertical ? Axis.vertical : Axis.horizontal);
    if (p == null || !p.hasPixels) return false;
    final stride = key.vertical ? rect.height : rect.width;
    final delta = rowStride ?? math.min(p.viewportDimension * .8, stride + 10);
    final offset = (p.pixels + (key.forward ? delta : -delta)).clamp(
      p.minScrollExtent,
      p.maxScrollExtent,
    );
    if ((p.pixels - offset).abs() < 1) return false;
    p.jumpTo(offset);
    return true;
  }
}

typedef Candidate = ({RemoteTarget target, Rect rect});
typedef GridCell = ({RenderSliverGrid grid, int index});

RemoteTarget? cardMenu(List<Candidate> items, Candidate current) {
  final cell = current.target.gridCell(cardOnly: false);
  for (final item in items) {
    if (cell != null
        ? item.target.gridCell(cardOnly: false) != cell
        : !current.rect.contains(item.rect.center)) {
      continue;
    }
    if (item.target.isOverflow) return item.target;
  }
  return null;
}

// Match the actual hit path, not just overlapping screen rectangles. Tapping
// a card's menu should restore the card itself when the popup closes.
Candidate? tappedTarget(List<Candidate> items, RenderBox root, Offset point) {
  final hit = BoxHitTestResult();
  root.hitTest(hit, position: point);
  for (final entry in hit.path) {
    final item = items
        .where((c) => c.target.element.renderObject == entry.target)
        .firstOrNull;
    if (item == null) continue;
    final cell = item.target.gridCell(cardOnly: false);
    if (cell != null) {
      return items.where((c) => c.target.gridCell() == cell).firstOrNull ??
          item;
    }
    return item;
  }
  return null;
}

/// Only inspect the active route when navigating. The focus ring tracks one
/// element between key presses, even when the video is rendering every frame.
List<Candidate> visibleTargets(BuildContext scope, RenderBox root) {
  final items = <Candidate>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Offstage && widget.offstage ||
        widget is IgnorePointer && widget.ignoring ||
        widget is Opacity && widget.opacity == 0) {
      return;
    }
    final surface = widget is TvPlayback;
    final card = widget is TvCard;
    final web = widget is TvWebContent;
    if (surface ||
        card ||
        web ||
        widget is ProgressBar ||
        widget is Slider ||
        widget is EditableText ||
        element is RenderObjectElement &&
            (element.renderObject is RenderSemanticsGestureHandler ||
                element.renderObject is RenderSemanticsAnnotations)) {
      final target = RemoteTarget(element);
      if (target.activate != null ||
          web ||
          target.adjustable ||
          target.secondaryAction != null) {
        final r = target.bounds(root);
        if (r != null &&
            (surface ||
                web ||
                r.width < root.size.width * .95 ||
                r.height < root.size.height * .8)) {
          items.add((target: target, rect: r));
        }
      }
      // The whole track is one target; ignore its internal gesture handlers.
      if (widget is Slider || card || web) return;
      if (widget is TvPlayback && !widget.controller.showControls.value) return;
    }
    final before = items.length;
    element.visitChildren(visit);
    // A read-only viewport is itself a navigation stop. Prefer its content
    // controls when any exist, and never treat tab/page swipes as scrolling.
    if (widget is Scrollable && items.length == before) {
      final target = RemoteTarget(element);
      if (target.reader != null) {
        final rect = target.bounds(root);
        if (rect != null) items.add((target: target, rect: rect));
      }
    }
  }

  scope.visitChildElements(visit);
  return items;
}

Candidate? initialTarget(List<Candidate> items) {
  // Prefer the picture or first content card to toolbars and overflow buttons.
  for (final item in items) {
    if (item.target.player != null) return item;
  }
  return items
          .where((e) => e.rect.height >= 84 && e.rect.width >= 110)
          .firstOrNull ??
      items.firstOrNull;
}

Candidate? neighbor(
  List<Candidate> items,
  Candidate current,
  LogicalKeyboardKey key,
  RenderBox root,
) {
  final from = current.rect;
  final grid = current.target.gridCell()?.grid;
  final vertical = key.vertical;
  // The rail's avatar may be closer than the first centered tab. Only
  // horizontal movement should leave the grid for the side rail.
  final lane = vertical && grid != null
      ? MatrixUtils.transformRect(grid.getTransformTo(root), grid.paintBounds)
      : null;
  final sign = key.forward ? 1 : -1;
  Candidate? best;
  double cost = double.infinity;
  var bestAligned = false;
  for (final item in items) {
    final r = item.rect;
    if (lane != null && (r.right <= lane.left || r.left >= lane.right)) {
      continue;
    }
    final delta = r.center - from.center;
    final along = sign * (vertical ? delta.dy : delta.dx);
    final across = (vertical ? delta.dx : delta.dy).abs();
    final extent = vertical ? from.height : from.width;
    final width = vertical ? from.width : from.height;
    final otherWidth = vertical ? r.width : r.height;
    // The last slot in a short row has no right neighbor. In particular,
    // don't go diagonally back to the row above or up to a tab.
    if (grid != null &&
        !vertical &&
        across >= width / 2 &&
        (key.forward || item.target.gridCell(cardOnly: false)?.grid == grid)) {
      continue;
    }
    // Skip the menu in the corner of the same card when leaving that card.
    if (along < extent * .46 ||
        from.contains(r.center) ||
        r.contains(from.center)) {
      continue;
    }
    final gap = math.max(0.0, across - (width + otherWidth) / 2);
    // Keep small controls in a horizontal row together before considering
    // a closer diagonal control in the next row (for example Mine stats).
    final aligned = !vertical && r.top < from.bottom && r.bottom > from.top;
    final score =
        along + across * .8 + gap * 3 + (width - otherWidth).abs() * .35;
    if (best == null ||
        aligned && !bestAligned ||
        aligned == bestAligned && score < cost) {
      cost = score;
      best = item;
      bestAligned = aligned;
    }
  }
  // From the side rail the closest target can be a corner menu. Enter the
  // matching card first, but keep standalone buttons in other grids usable.
  final slot = best?.target.gridCell(cardOnly: false);
  if (slot != null) {
    for (final item in items) {
      if (item.target.gridCell() == slot && !item.rect.contains(from.center)) {
        return item;
      }
    }
  }
  return best;
}
