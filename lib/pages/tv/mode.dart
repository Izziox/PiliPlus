import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showTvMode(BuildContext context) async {
  final choice = await showTvChoices(
    context,
    '电视模式',
    [for (final mode in TvMode.values) mode.label],
    selected: TvSettings.mode.index,
    subtitle: TvSettings.deviceInfo,
  );
  if (choice != null) await TvSettings.setMode(TvMode.values[choice]);
}

class TvShortcut extends StatefulWidget {
  const TvShortcut({
    super.key,
    required this.child,
    required this.prompt,
    required this.enable,
    required this.settings,
  });
  final Widget child;
  final bool prompt;
  final VoidCallback enable;
  final VoidCallback settings;

  @override
  State<TvShortcut> createState() => _TvShortcutState();
}

class _TvShortcutState extends State<TvShortcut> {
  bool _first = true;
  bool _visible = false;

  Future<void> _offer() async {
    final choice = await showTvChoices(context, '开启电视模式？', const [
      '开启，用遥控器选片',
      '取消',
    ]);
    if (mounted && choice == 0) widget.enable();
  }

  KeyEventResult _handle(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !node.hasPrimaryFocus) return .ignored;
    final key = event.logicalKey;
    if (_visible && key.isConfirm) {
      setState(() => _visible = false);
      widget.settings();
      return .handled;
    }
    if (key.isDirection) {
      if (_first || key == .arrowUp) {
        if (_first && widget.prompt) {
          _offer();
        } else {
          setState(() => _visible = true);
        }
        _first = false;
        return .handled;
      }
      if (_visible) setState(() => _visible = false);
    }
    return .ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _handle,
    child: Stack(
      fit: .expand,
      children: [
        widget.child,
        if (_visible)
          SafeArea(
            child: Align(
              alignment: .topCenter,
              child: TvHighlight(
                active: true,
                onTap: widget.settings,
                child: const Text('确定 · 电视模式'),
              ),
            ),
          ),
      ],
    ),
  );
}
