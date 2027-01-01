import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/tv_card.dart';
import 'package:PiliPlus/pages/dynamics_tab/controller.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

import 'dynamics_test.dart' as fixture;

class _Storage extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

class _Account extends AccountService {
  @override
  // Skip account initialization and all network work in this page fixture.
  // ignore: must_call_super
  void onInit() {}
}

class _Dynamics extends DynamicsController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Tab extends DynamicsTabController {
  _Tab({required super.dynamicsType});
  var retries = 0;
  var requests = 0;
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<void> onReload() async {
    retries++;
    loadingState.value = LoadingState.loading();
  }

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() async {
    requests++;
    return const Error('测试不得访问网络');
  }
}

void main() {
  setUpAll(() {
    GStorage.setting = _Storage();
    GStorage.video = _Storage();
    GStorage.localCache = _Storage();
  });
  tearDown(Get.reset);
  for (final type in DynamicsTabType.values) {
    testWidgets('真实动态 ${type.label} 空态错误重试及终点可返回', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(960, 540);
      addTearDown(tester.view.reset);
      TvSettings.enabled.value = true;
      Get
        ..testMode = true
        ..put<AccountService>(_Account())
        ..put<DynamicsController>(_Dynamics());
      final controller = Get.put<DynamicsTabController>(
        _Tab(dynamicsType: type)..isEnd = true,
        tag: type.name,
      ) as _Tab;
      await tester.pumpWidget(
        GetMaterialApp(
          navigatorObservers: [tvRoutes],
          builder: (_, child) => TvRemote(child: child!),
          home: const Scaffold(body: Text('来源')),
        ),
      );
      await tester.pumpAndSettle();
      Get.to<void>(
        () => Scaffold(
          appBar: AppBar(title: Text(type.label)),
          body: DynamicsTabPage(dynamicsType: type),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      controller.loadingState.value = const Success([]);
      await tester.pumpAndSettle();
      expect(find.text('没有数据'), findsOneWidget);
      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.retries, 1);
      controller.loadingState.value = const Error('离线错误');
      await tester.pumpAndSettle();
      expect(find.text('离线错误'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        tester
            .getRect(find.text('点击重试'))
            .contains(
              tester.getCenter(find.byKey(const ValueKey('tv-focus'))),
            ),
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(controller.retries, 2);
      controller.loadingState.value = Success(List.generate(5, fixture.post));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final ring = find.byKey(const ValueKey('tv-focus'));
      final first = find.byWidgetPredicate(
        (w) => w is TvDynamicCard && w.item.idStr == '0',
      );
      expect(tester.getRect(first).contains(tester.getCenter(ring)), isTrue);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      for (var i = 0; i < 8; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(controller.requests, 0, reason: 'isEnd 后不得再请求分页');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('来源'), findsOneWidget);
    });
  }
}
