import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Future<String?> showTvSearch(BuildContext context, String initial) =>
    showDialog<String>(
      context: context,
      requestFocus: true,
      builder: (_) => _SearchDialog(initial: initial),
    );

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.initial});
  final String initial;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  late final _input = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  bool _empty = false;

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final text = _input.text.trim();
    if (text.isNotEmpty) {
      Navigator.pop(context, text);
    } else {
      setState(() => _empty = true);
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope<String>(
      canPop: !keyboardVisible,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && keyboardVisible) {
          SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        }
      },
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (node, event) {
          final key = event.logicalKey;
          if (key == .goBack || key == .escape) {
            if (event is KeyDownEvent && !event.synthesized) {
              Navigator.maybePop(context);
            }
            return .handled;
          }
          if (!key.isConfirm || !_input.value.composing.isCollapsed) {
            return .ignored;
          }
          if (event is KeyDownEvent && !event.synthesized) {
            if (!keyboardVisible && _input.text.trim().isEmpty) {
              SystemChannels.textInput.invokeMethod<void>('TextInput.show');
            } else {
              _submit();
            }
          }
          return .handled;
        },
        child: AlertDialog(
          title: const Text('搜索视频'),
          content: SizedBox(
            width: 480,
            child: TextField(
              autofocus: true,
              focusNode: _focus,
              controller: _input,
              textInputAction: .search,
              onEditingComplete: () {},
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_empty) setState(() => _empty = false);
              },
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: '输入关键词',
                helperText: '确定搜索，返回取消',
                errorText: _empty ? '请输入关键词' : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
