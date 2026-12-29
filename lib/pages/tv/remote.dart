import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

extension TvKey on LogicalKeyboardKey {
  bool get isDirection =>
      this == .arrowUp ||
      this == .arrowDown ||
      this == .arrowLeft ||
      this == .arrowRight;
  bool get isConfirm =>
      this == .select || this == .enter || this == .numpadEnter;
}

class TvRemote extends StatefulWidget {
  const TvRemote({
    super.key,
    required this.onKey,
    required this.child,
    this.repeatScope,
    this.onCancel,
  });

  final ValueChanged<KeyEvent> onKey;
  final ValueGetter<Object>? repeatScope;
  final VoidCallback? onCancel;
  final Widget child;

  @override
  State<TvRemote> createState() => _TvRemoteState();
}

class _TvRemoteState extends State<TvRemote> with WidgetsBindingObserver {
  (PhysicalKeyboardKey, Object?)? _press;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != .resumed) _cancel();
  }

  void _cancel() {
    _press = null;
    widget.onCancel?.call();
  }

  KeyEventResult _handle(FocusNode node, KeyEvent event) {
    if (ModalRoute.isCurrentOf(context) == false) return .ignored;
    final key = event.logicalKey;
    if (key == .goBack || key == .escape) {
      if (event is KeyDownEvent && !event.synthesized) {
        _cancel();
        Navigator.of(context).maybePop();
      }
      return .handled;
    }
    if (!key.isDirection && !key.isConfirm) return .ignored;
    if (event.synthesized && event is! KeyUpEvent) return .handled;
    final scope = widget.repeatScope?.call();
    final press = (event.physicalKey, scope);
    if (event is KeyDownEvent) {
      _press = key.isDirection ? press : null;
    } else if (_press != press) {
      return .handled;
    }
    if (event is KeyUpEvent) _press = null;
    widget.onKey(event);
    if (_press != null && widget.repeatScope?.call() != scope) _press = null;
    return .handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    descendantsAreFocusable: false,
    onFocusChange: (focused) {
      if (!focused) _cancel();
    },
    onKeyEvent: _handle,
    child: widget.child,
  );
}

class TvHighlight extends StatelessWidget {
  const TvHighlight({
    super.key,
    required this.active,
    required this.child,
    this.onTap,
    this.selected = false,
  });
  final bool active;
  final bool selected;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    focused: active,
    button: true,
    selected: selected,
    child: GestureDetector(
      behavior: .opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 14),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xffff89ad)
              : selected
              ? Colors.white12
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? Colors.white : Colors.transparent,
            width: 3,
          ),
        ),
        child: DefaultTextStyle(
          style: TextStyle(
            color: active
                ? const Color(0xff24121f)
                : selected
                ? const Color(0xffff9cba)
                : Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
          maxLines: 1,
          overflow: .ellipsis,
          child: child,
        ),
      ),
    ),
  );
}

Future<int?> showTvChoices(
  BuildContext context,
  String title,
  List<String> choices, {
  int selected = 0,
  String? subtitle,
}) {
  var cursor = selected;
  final activeKey = GlobalKey();
  return showDialog<int>(
    context: context,
    requestFocus: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (activeKey.currentContext case final item?) {
            Scrollable.ensureVisible(item, alignment: 0.5);
          }
        });
        return TvRemote(
          onKey: (event) {
            if (event is KeyUpEvent) return;
            final key = event.logicalKey;
            if (key.isConfirm) {
              Navigator.pop(context, cursor);
            } else if (key == .arrowUp || key == .arrowDown) {
              setState(
                () => cursor = (cursor + (key == .arrowUp ? -1 : 1)).clamp(
                  0,
                  choices.length - 1,
                ),
              );
            }
          },
          child: AlertDialog(
            backgroundColor: const Color(0xff242a3d),
            title: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white)),
                if (subtitle != null)
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: .min,
                crossAxisAlignment: .stretch,
                children: [
                  for (var index = 0; index < choices.length; index++)
                    TvHighlight(
                      key: cursor == index ? activeKey : null,
                      active: cursor == index,
                      selected: selected == index,
                      onTap: () => Navigator.pop(context, index),
                      child: Text(choices[index]),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
