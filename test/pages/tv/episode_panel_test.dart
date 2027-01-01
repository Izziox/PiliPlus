import 'package:PiliPlus/models/common/episode_panel_type.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/episode_panel/view.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Storage extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

class _Intro extends Fake implements UgcIntroController {
  @override
  final videoDetail = VideoDetailData(
    pages: List.generate(
      14,
      (i) => Part(cid: i + 1, part: '分集${i + 1}'),
    ),
  ).obs;
  @override
  int partIndex = 0;
  @override
  final indexNotifier = ValueNotifier(null);
  int calls = 0;
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    calls++;
    partIndex = episode.cid! - 1;
    indexNotifier.notifyListeners();
    return true;
  }
}

void main() {
  setUpAll(() {
    GStorage.setting = _Storage();
    GStorage.video = _Storage();
    GStorage.localCache = _Storage();
  });
  testWidgets('真实选集面板跨屏与末端连按 确认选择仅一次 返回来源恢复', (tester) async {
    tester.view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    TvSettings.enabled.value = true;
    final intro = _Intro();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      GetMaterialApp(
        navigatorKey: nav,
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => nav.currentState!.push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: EpisodePanel(
                      type: EpisodeType.part,
                      enableSlide: false,
                      isSidePanel: true,
                      introController: intro,
                      onReverse: () {},
                    ),
                  ),
                ),
              ),
              child: const Text('选集入口'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = find.byKey(const ValueKey('tv-focus'));
    final origin = tester.getRect(ring);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    for (var i = 0; i < 20; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(find.text('分集14'), findsOneWidget);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('分集14'))),
      isTrue,
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 250));
    expect(intro.calls, 1);
    expect(intro.partIndex, 13);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('分集13'))),
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.getRect(ring), origin);
    await tester.pumpWidget(const SizedBox());
    intro.indexNotifier.dispose();
  });
}
