import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showTvMode(BuildContext context) async {
  final mode = await showDialog<TvMode>(
    context: context,
    builder: (_) => SelectDialog<TvMode>(
      title: '遥控器支持',
      value: TvSettings.mode,
      values: [for (final mode in TvMode.values) (mode, mode.label)],
    ),
  );
  if (mode != null) await TvSettings.setMode(mode);
}
