import 'package:PiliPlus/pages/search/controller.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box extends Fake implements Box<dynamic> {
  final data = <dynamic, dynamic>{};
  var writes = 0;
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {
    writes++;
    data[key] = value;
  }
}

void main() {
  final history = _Box();
  setUpAll(() {
    GStorage.historyWord = history;
    GStorage.setting = _Box()
      ..data.addAll({
        SettingBoxKey.enableHotKey: false,
        SettingBoxKey.enableSearchRcmd: false,
        SettingBoxKey.searchSuggestion: false,
      });
  });
  tearDown(Get.reset);

  testWidgets('真实历史删除菜单先确认，返回取消不写盘，确认只删当前词条', (tester) async {
    TvSettings.enabled.value = true;
    final controller = SSearchController('local-history-test');
    addTearDown(controller.onClose);
    controller.historyList.assignAll(['本地回归词条', '保留词条']);
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Material(
          child: Center(
            child: SearchText(
              text: '本地回归词条',
              onTap: (_) {},
              onLongPress: controller.onLongSelect,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await key(.contextMenu);
    expect(find.text('删除这条搜索历史？'), findsOneWidget);
    expect(controller.historyList, ['本地回归词条', '保留词条']);
    expect(history.writes, 0);
    await key(.escape);
    expect(controller.historyList, ['本地回归词条', '保留词条']);
    expect(history.writes, 0);
    await key(.contextMenu);
    await key(.arrowRight);
    await key(.select);
    expect(controller.historyList, ['保留词条']);
    expect(history.writes, 1);
    expect(history.data['cacheList'], ['保留词条']);
  });
}
