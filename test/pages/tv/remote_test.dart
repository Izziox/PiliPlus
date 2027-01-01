import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/tv/playback.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/bottom_control.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _Player extends Fake implements PlPlayerController {
  @override
  DataSource dataSource = NetworkSource(
    videoSource: 'https://example.invalid/video',
    audioSource: null,
  );
  @override
  final isFullScreen = true.obs;
  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async => isFullScreen.value = status;
  @override
  final showControls = false.obs;
  @override
  final controlsLock = false.obs;
  @override
  final isSeeking = false.obs;
  @override
  final seekPosition = 0.obs;
  @override
  final position = 35.obs;
  @override
  final duration = 60.obs;
  @override
  final buffered = 0.obs;
  @override
  int get progress => isSeeking.value ? seekPosition.value : position.value;
  @override
  bool get showSeekPreview => false;
  @override
  bool get enableBlock => false;
  @override
  bool get showViewPoints => false;
  @override
  int get fastForBackwardInSeconds => 10;
  @override
  bool isLive = false;
  int toggles = 0;
  final seeks = <int>[];
  @override
  void onSeekStart(int seconds) {
    seekPosition.value = seconds;
    isSeeking.value = true;
  }

  @override
  void onSeekEnd() => isSeeking.value = false;
  @override
  Future<void> seekTo(Duration position) async => seeks.add(position.inSeconds);
  @override
  Future<void> onDoubleTapCenter() async => toggles++;
  @override
  set controls(bool value) => showControls.value = value;
  @override
  void hideTaskControls() {}
  @override
  void onLockControl(bool val) {
    controlsLock.value = val;
    controls = !val;
  }
}

class _Video extends Fake implements VideoDetailController {
  @override
  final showDmTrendChart = false.obs;
}

void main() {
  final ring = find.byKey(const ValueKey('tv-focus'));
  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    bool enabled = true,
  }) async {
    TvSettings.enabled.value = enabled;
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Material(child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> mountControls(WidgetTester tester, _Player player) async {
    final animation = AnimationController(vsync: tester);
    addTearDown(animation.dispose);
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: Obx(
          () => player.showControls.value
              ? Align(
                  alignment: Alignment.bottomCenter,
                  child: BottomControl(
                    isFullScreen: player.isFullScreen.value,
                    toolbarAnimCtr: animation,
                    controller: player,
                    videoDetailController: _Video(),
                    buildBottomControl: () => Row(
                      children: [
                        ComBtn(
                          icon: const Icon(Icons.play_arrow),
                          onTap: player.onDoubleTapCenter,
                        ),
                        ComBtn(
                          icon: const Icon(Icons.speed),
                          onTap: () {},
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
  }

  testWidgets('连续短按从上次跳转位置衔接，不等待播放器异步回报', (tester) async {
    final player = _Player()..duration.value = 600;
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: const SizedBox.expand(),
      ),
    );
    for (final button in <LogicalKeyboardKey>[
      .arrowRight,
      .arrowRight,
      .arrowRight,
      .arrowLeft,
    ]) {
      await key(tester, button);
    }
    expect(player.seeks, [45, 55, 65, 55]);
    expect(player.position.value, 55);
    expect(player.toggles, 0);
  });

  testWidgets('原底栏进度条可聚焦快退，窗口和全屏都只在松键提交并返回原按钮', (tester) async {
    for (final full in [false, true]) {
      final player = _Player()
        ..isFullScreen.value = full
        ..duration.value = 600;
      await mountControls(tester, player);
      await key(tester, .contextMenu);
      await key(tester, .arrowRight);
      expect(
        tester.getCenter(ring),
        tester.getCenter(find.byIcon(Icons.speed)),
      );
      await key(tester, .arrowUp);
      expect(tester.getRect(ring), tester.getRect(find.byType(ProgressBar)));
      await tester.sendKeyDownEvent(.arrowLeft);
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.seekPosition.value, 15);
      expect(player.seeks, isEmpty);
      expect(tester.widget<ProgressBar>(find.byType(ProgressBar)).progress, 15);
      await tester.sendKeyUpEvent(.arrowLeft);
      await tester.pumpAndSettle();
      expect(player.seeks, [15]);
      expect(player.isSeeking.value, isFalse);
      await key(tester, .arrowDown);
      expect(
        tester.getCenter(ring),
        tester.getCenter(find.byIcon(Icons.speed)),
      );
      expect(player.toggles, 0);
    }
  });

  testWidgets('窗口进度条快进时收栏或切换全屏，旧预览取消且不改当前位置', (tester) async {
    for (final full in [false, true]) {
      final player = _Player()..isFullScreen.value = false;
      await mountControls(tester, player);
      await key(tester, .contextMenu);
      await key(tester, .arrowUp);
      expect(tester.getRect(ring), tester.getRect(find.byType(ProgressBar)));
      await tester.sendKeyDownEvent(.arrowRight);
      expect(player.isSeeking.value, isTrue);
      if (full) {
        player.isFullScreen.value = true;
      } else {
        player.controls = false;
      }
      await tester.pump(const Duration(milliseconds: 200));
      await tester.sendKeyUpEvent(.arrowRight);
      await tester.pumpAndSettle();
      expect(player.isSeeking.value, isFalse);
      expect(player.seeks, isEmpty);
      expect(player.position.value, 35);
    }
  });

  testWidgets('直播和未知时长不聚焦原进度条，也不会借底栏触发跳转', (tester) async {
    for (final live in [false, true]) {
      final player = _Player()
        ..isLive = live
        ..duration.value = live ? 600 : 0;
      await mountControls(tester, player);
      await key(tester, .contextMenu);
      final before = tester.getRect(ring);
      await key(tester, .arrowUp);
      expect(tester.getRect(ring), before);
      await key(tester, .arrowLeft);
      expect(player.seeks, isEmpty);
    }
  });

  testWidgets('原布局不变，方向键跨多屏同列移动，确定只触发一次，返回原卡', (tester) async {
    int? opened;
    await mount(
      tester,
      Column(
        children: [
          TextButton(onPressed: () {}, child: const Text('搜索')),
          Expanded(
            child: GridView.builder(
              itemCount: 80,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisExtent: 180,
                mainAxisSpacing: 8,
              ),
              itemBuilder: (context, index) => Stack(
                fit: StackFit.expand,
                children: [
                  InkWell(
                    onTap: () {
                      opened = index;
                      Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Material(
                            child: Center(
                              child: TextButton(
                                onPressed: () {},
                                child: const Text('详情'),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: Center(child: Text('卡片 $index')),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: IconButton(
                      onPressed: () {},
                      icon: const Icon(Icons.more_vert),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    void check(int index) {
      final rect = tester.getRect(ring);
      expect(rect.center, tester.getCenter(find.text('卡片 $index')));
      expect(rect.height, 180);
    }

    check(0);
    await key(tester, .arrowRight);
    check(1);
    for (var row = 1; row <= 9; row++) {
      await key(tester, .arrowDown);
      check(4 * row + 1);
    }
    await tester.sendKeyDownEvent(.select);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(.select);
    await tester.sendKeyUpEvent(.select);
    expect(opened, 37);
    expect(find.text('详情'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    check(37);
    await key(tester, .arrowUp);
    check(33);
  });

  testWidgets('遥控移入侧栏后触摸切换标签、点开第二张，返回到触摸的卡片', (tester) async {
    var live = true;
    var opens = 0;
    await mount(
      tester,
      StatefulBuilder(
        builder: (context, update) => Row(
          children: [
            TextButton(onPressed: () {}, child: const Text('头像')),
            Expanded(
              child: Column(
                children: [
                  TextButton(
                    onPressed: () => update(() => live = false),
                    child: const Text('推荐'),
                  ),
                  Expanded(
                    child: GridView.count(
                      key: ValueKey(live),
                      crossAxisCount: 3,
                      children: [
                        for (var i = 0; i < 3; i++)
                          InkWell(
                            onTap: () {
                              opens++;
                              Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const Material(child: Text('详情')),
                                ),
                              );
                            },
                            child: Center(
                              child: Text(live ? '直播 $i' : '视频 $i'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    await key(tester, .arrowLeft);
    await tester.tap(find.text('推荐'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('视频 1'));
    await tester.pumpAndSettle();
    expect(opens, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getCenter(ring), tester.getCenter(find.text('视频 1')));
    await key(tester, .arrowRight);
    expect(tester.getCenter(ring), tester.getCenter(find.text('视频 2')));
  });

  testWidgets('四列推荐反向滚动保持原列，不误选边栏、标签或卡片菜单', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(960, 540);
    addTearDown(tester.view.reset);
    await mount(
      tester,
      Row(
        children: [
          SizedBox(
            width: 80,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final label in ['搜索', '首页', '动态', '我的'])
                  TextButton(onPressed: () {}, child: Text(label)),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 46,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final label in ['直播', '推荐', '热门', '追番'])
                        TextButton(onPressed: () {}, child: Text(label)),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          mainAxisExtent: 220,
                        ),
                    itemCount: 19,
                    itemBuilder: (_, index) => Stack(
                      fit: StackFit.expand,
                      children: [
                        InkWell(
                          onTap: () {},
                          child: Center(child: Text('视频 $index')),
                        ),
                        Positioned(
                          right: -5,
                          bottom: -2,
                          width: 29,
                          height: 29,
                          child: IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.more_vert),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    await key(tester, .arrowRight);
    void check(int index) {
      expect(
        tester.getRect(ring).center,
        tester.getCenter(find.text('视频 $index')),
        reason: '应聚焦视频 $index',
      );
    }

    for (final index in [5, 9, 13, 17]) {
      await key(tester, .arrowDown);
      check(index);
    }
    for (final index in [13, 9, 5, 1]) {
      await key(tester, .arrowUp);
      check(index);
    }
    await key(tester, .arrowUp);
    expect(tester.getRect(ring).height, lessThan(84));
    await key(tester, .arrowDown);
    check(1);
    await key(tester, .arrowRight);
    await key(tester, .arrowRight);
    for (final index in [7, 11, 15, 18]) {
      await key(tester, .arrowDown);
      check(index);
    }
    await key(tester, .arrowRight);
    check(18);
    await key(tester, .arrowDown);
    check(18);
    await key(tester, .arrowUp);
    check(14);
  });

  testWidgets('首列向上进入居中的标签，只有向左才跨到更近的侧栏头像', (tester) async {
    await mount(
      tester,
      Row(
        children: [
          SizedBox(
            width: 80,
            child: Align(
              alignment: Alignment.topCenter,
              child: TextButton(onPressed: () {}, child: const Text('头像')),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                TextButton(onPressed: () {}, child: const Text('直播')),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 4,
                    children: [
                      InkWell(
                        onTap: () {},
                        child: const Center(child: Text('首卡')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    await key(tester, .arrowUp);
    expect(tester.getCenter(ring), tester.getCenter(find.text('直播')));
    await key(tester, .arrowDown);
    expect(tester.getCenter(ring), tester.getCenter(find.text('首卡')));
    await key(tester, .arrowLeft);
    expect(tester.getCenter(ring), tester.getCenter(find.text('头像')));
  });

  testWidgets('从侧栏进入直播网格时确认打开卡片，不误开更多菜单', (tester) async {
    var action = '';
    await mount(
      tester,
      Row(
        children: [
          SizedBox(
            width: 80,
            child: Align(
              alignment: const Alignment(0, .15),
              child: TextButton(onPressed: () {}, child: const Text('首页')),
            ),
          ),
          Expanded(
            child: GridView.count(
              padding: const EdgeInsets.only(top: 116, left: 12),
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 220,
              children: [
                for (var i = 0; i < 6; i++)
                  Stack(
                    fit: StackFit.expand,
                    children: [
                      InkWell(
                        onTap: () => action = '直播',
                        child: const Center(child: Text('直播')),
                      ),
                      Positioned(
                        right: -5,
                        bottom: -2,
                        width: 29,
                        height: 29,
                        child: IconButton(
                          onPressed: () => action = '更多',
                          icon: const Icon(Icons.more_vert),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    await key(tester, .arrowLeft);
    expect(
      tester.getRect(ring).contains(tester.getCenter(find.text('首页'))),
      isTrue,
    );
    await key(tester, .arrowRight);
    expect(tester.getRect(ring).height, 220);
    await key(tester, .contextMenu);
    expect(action, '更多');
    await key(tester, .select);
    expect(action, '直播');
  });

  testWidgets('电源、语音、主页和音量键交给系统，不改变焦点或激活按钮', (tester) async {
    var tapped = false;
    await mount(
      tester,
      Center(
        child: TextButton(
          onPressed: () => tapped = true,
          child: const Text('确定'),
        ),
      ),
    );
    final before = tester.getRect(ring);
    for (final button in <LogicalKeyboardKey>[
      .power,
      .launchAssistant,
      .browserSearch,
      .goHome,
      .audioVolumeUp,
      .audioVolumeDown,
    ]) {
      expect(
        await tester.sendKeyDownEvent(button, physicalKey: .f12),
        isFalse,
        reason: button.keyLabel,
      );
      expect(await tester.sendKeyUpEvent(button, physicalKey: .f12), isFalse);
      await tester.pump();
      expect(tester.getRect(ring), before);
    }
    expect(tapped, isFalse);
  });

  testWidgets('菜单在窗口和全屏开关原工具栏，长按只开一次，关闭后确认回到画面', (tester) async {
    final player = _Player()..isFullScreen.value = false;
    var presses = 0;
    await mount(
      tester,
      Column(
        children: [
          SizedBox(
            height: 300,
            child: TvPlayback(
              controller: player,
              status: DataStatus.loaded.obs,
              retry: () {},
              child: Obx(
                () => player.showControls.value
                    ? Align(
                        alignment: Alignment.bottomLeft,
                        child: ComBtn(
                          onTap: () => presses++,
                          icon: const Icon(Icons.play_arrow),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
          TextButton(onPressed: () => fail('误触画面外按钮'), child: const Text('简介')),
        ],
      ),
    );
    for (final full in [false, true]) {
      expect(player.isFullScreen.value, full);
      await tester.sendKeyDownEvent(.contextMenu);
      await tester.pumpAndSettle();
      await tester.sendKeyRepeatEvent(.contextMenu);
      await tester.sendKeyUpEvent(.contextMenu);
      expect(player.showControls.value, isTrue);
      expect(
        tester.getCenter(ring),
        tester.getCenter(find.byIcon(Icons.play_arrow)),
      );
      await key(tester, .select);
      expect(presses, full ? 2 : 1);
      await key(tester, .contextMenu);
      expect(player.showControls.value, isFalse);
      await key(tester, .select);
    }
    expect(player.toggles, 1);
  });

  testWidgets('锁定后方向和确认只能唤出解锁，不能暂停、跳转或点截图', (tester) async {
    final player = _Player()..controlsLock.value = true;
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: Obx(
          () => player.showControls.value && player.controlsLock.value
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ComBtn(
                      icon: const Icon(Icons.lock),
                      onTap: () => player.onLockControl(false),
                    ),
                    ComBtn(
                      icon: const Icon(Icons.camera),
                      onTap: () => fail('误触截图'),
                    ),
                  ],
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    await key(tester, .arrowLeft);
    expect(player.seeks, isEmpty);
    await key(tester, .arrowRight);
    expect(tester.getCenter(ring), tester.getCenter(find.byIcon(Icons.lock)));
    player.controls = false;
    await tester.pumpAndSettle();
    await key(tester, .select);
    expect(player.toggles, 0);
    expect(player.controlsLock.value, isTrue);
    await key(tester, .select);
    expect(player.controlsLock.value, isFalse);
  });

  testWidgets('全屏唤出工具栏时等待播放按钮滑入，确定不会误锁屏', (tester) async {
    final player = _Player()..isFullScreen.value = false;
    final animation = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 100),
    );
    addTearDown(animation.dispose);
    var locked = false;
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: Obx(
          () => player.showControls.value
              ? Stack(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ComBtn(
                        icon: const Icon(Icons.lock),
                        onTap: () => locked = true,
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: SlideTransition(
                        position: animation.drive(
                          Tween(begin: const Offset(0, 1.2), end: Offset.zero),
                        ),
                        child: ComBtn(
                          icon: const Icon(Icons.play_arrow),
                          onTap: player.onDoubleTapCenter,
                        ),
                      ),
                    ),
                  ],
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    await key(tester, .select);
    expect(player.isFullScreen.value, isTrue);
    await tester.sendKeyEvent(.arrowDown);
    animation.forward();
    await tester.pumpAndSettle();
    await key(tester, .select);
    expect(locked, isFalse);
    expect(player.toggles, 1);
  });

  testWidgets('按住快进时返回、失去前台或锁屏，松开不补跳也不退出', (tester) async {
    final player = _Player();
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: const SizedBox.expand(),
      ),
    );
    for (final interrupt in ['返回', '后台', '锁屏']) {
      await tester.sendKeyDownEvent(.arrowRight);
      await tester.sendKeyRepeatEvent(.arrowRight);
      await tester.pump(const Duration(milliseconds: 600));
      expect(player.seekPosition.value, 55);
      switch (interrupt) {
        case '返回':
          await key(tester, .escape);
        case '后台':
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        case '锁屏':
          player.controlsLock.value = true;
      }
      await tester.sendKeyUpEvent(.arrowRight);
      await tester.pumpAndSettle();
      expect(player.isSeeking.value, isFalse);
      expect(player.seeks, isEmpty, reason: interrupt);
      expect(find.byType(TvPlayback), findsOneWidget);
    }
  });

  testWidgets('原播放器接收暂停和松键跳转，直播禁跳，原控制栏按钮可点', (tester) async {
    final player = _Player();
    var choice = 0;
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: Obx(
          () => player.showControls.value
              ? Align(
                  alignment: Alignment.bottomLeft,
                  child: Row(
                    children: [
                      ComBtn(
                        icon: const Icon(Icons.play_arrow),
                        onTap: () => choice = 1,
                      ),
                      ComBtn(
                        icon: const Icon(Icons.speed),
                        onTap: () => choice = 2,
                      ),
                    ],
                  ),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    expect(ring, findsNothing);
    await key(tester, .enter);
    expect(player.toggles, 1);
    await key(tester, .arrowLeft);
    await tester.sendKeyDownEvent(.arrowRight);
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.sendKeyRepeatEvent(.arrowRight);
    await tester.pump(const Duration(seconds: 1));
    expect(player.seeks, [25]);
    await tester.sendKeyUpEvent(.arrowRight);
    expect(player.seeks, [25, 60]);
    player.isLive = true;
    await key(tester, .arrowRight);
    expect(player.seeks, [25, 60]);
    await key(tester, .arrowDown);
    await key(tester, .arrowRight);
    await key(tester, .select);
    expect(choice, 2);
  });

  testWidgets('原侧栏、顶部标签和弹窗都可按方向选择，关闭弹窗不误点底层', (tester) async {
    var selected = '';
    await mount(
      tester,
      Builder(
        builder: (context) {
          Widget tab(String name) => SizedBox(
            width: 75,
            height: 45,
            child: TextButton(
              onPressed: () => selected = name,
              child: Text(name),
            ),
          );
          return Row(
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [tab('首页'), tab('我的')],
              ),
              Expanded(
                child: Column(
                  children: [
                    Row(children: [tab('推荐'), tab('热门')]),
                    SizedBox(
                      height: 200,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 190,
                            height: 200,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (ctx) => SimpleDialog(
                                  title: const Text('选择'),
                                  children: [
                                    for (final name in ['第一项', '第二项'])
                                      SimpleDialogOption(
                                        onPressed: () {
                                          selected = name;
                                          Navigator.pop(ctx);
                                        },
                                        child: Text(name),
                                      ),
                                  ],
                                ),
                              ),
                              child: const Center(child: Text('内容')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
    await key(tester, .arrowUp);
    await key(tester, .enter);
    expect(selected, '热门');
    await key(tester, .arrowDown);
    await key(tester, .select);
    await key(tester, .arrowDown);
    await key(tester, .enter);
    expect(selected, '第二项');
    expect(tester.getRect(ring).center, tester.getCenter(find.text('内容')));
    await key(tester, .arrowLeft);
    await key(tester, .arrowDown);
    await key(tester, .select);
    expect(selected, '我的');
  });

  testWidgets('输入时左右交给光标，向下退出输入后恢复选项', (tester) async {
    final text = TextEditingController(text: '文字');
    addTearDown(text.dispose);
    await mount(
      tester,
      Column(
        children: [
          TextField(autofocus: true, controller: text),
          TextButton(onPressed: () {}, child: const Text('搜索')),
        ],
      ),
    );
    text.selection = const TextSelection.collapsed(offset: 2);
    await key(tester, .arrowLeft);
    expect(text.selection.baseOffset, 1);
    expect(ring, findsNothing);
    await key(tester, .arrowDown);
    expect(ring, findsOneWidget);
  });

  testWidgets('关闭时保持按钮位置、触摸和原有键盘事件', (tester) async {
    var tapped = false;
    var pressed = false;
    await mount(
      tester,
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          pressed = e.logicalKey == .arrowRight;
          return .handled;
        },
        child: Center(
          child: TextButton(
            onPressed: () => tapped = true,
            child: const Text('确定'),
          ),
        ),
      ),
      enabled: false,
    );
    await key(tester, .arrowRight);
    expect(pressed, isTrue);
    expect(ring, findsNothing);
    await tester.tap(find.text('确定'));
    expect(tapped, isTrue);
  });

  testWidgets('设置滑块左右逐格调节，上下进入操作区并确认保存', (tester) async {
    double? saved;
    await mount(
      tester,
      Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () async {
              saved = await showDialog<double>(
                context: context,
                builder: (_) => const SliderDialog(
                  value: 20,
                  title: Text('调节'),
                  min: 0,
                  max: 100,
                  divisions: 20,
                ),
              );
            },
            child: const Text('设置'),
          ),
        ),
      ),
    );
    await key(tester, .select);
    expect(tester.getRect(ring), tester.getRect(find.byType(Slider)));
    await key(tester, .arrowRight);
    await key(tester, .arrowRight);
    await key(tester, .arrowLeft);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 25);
    await key(tester, .arrowDown);
    await key(tester, .arrowRight);
    await key(tester, .select);
    expect(saved, 25);
    expect(tester.getCenter(ring), tester.getCenter(find.text('设置')));
  });

  testWidgets('双滑块可上下切换，长按调节守住边界，取消不保存', (tester) async {
    (double, double)? saved;
    await mount(
      tester,
      Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () async {
              saved = await showDialog<(double, double)>(
                context: context,
                builder: (_) => const DualSliderDialog(
                  value1: 0,
                  value2: 50,
                  title: Text('调节'),
                  description1: Text('上限'),
                  description2: Text('下限'),
                  min: 0,
                  max: 100,
                  divisions: 20,
                ),
              );
            },
            child: const Text('设置'),
          ),
        ),
      ),
    );
    await key(tester, .select);
    await key(tester, .arrowLeft);
    expect(tester.widget<Slider>(find.byType(Slider).first).value, 0);
    await key(tester, .arrowRight);
    await key(tester, .arrowDown);
    await tester.sendKeyDownEvent(.arrowRight);
    for (var i = 0; i < 30; i++) {
      await tester.sendKeyRepeatEvent(.arrowRight);
      await tester.pump();
    }
    await tester.sendKeyUpEvent(.arrowRight);
    expect(tester.widget<Slider>(find.byType(Slider).first).value, 5);
    expect(tester.widget<Slider>(find.byType(Slider).last).value, 100);
    await key(tester, .escape);
    expect(saved, isNull);
  });

  testWidgets('连续滑块每键百分之五，禁用滑块不会获得焦点或被更改', (tester) async {
    var value = .5;
    var starts = 0;
    var ends = 0;
    await mount(
      tester,
      StatefulBuilder(
        builder: (_, update) => Column(
          children: [
            const Slider(value: .5, onChanged: null),
            Slider(
              value: value,
              onChanged: (v) => update(() => value = v),
              onChangeStart: (_) => starts++,
              onChangeEnd: (_) => ends++,
            ),
            TextButton(onPressed: () {}, child: const Text('确定')),
          ],
        ),
      ),
    );
    expect(tester.getRect(ring), tester.getRect(find.byType(Slider).last));
    await key(tester, .arrowRight);
    expect(value, closeTo(.55, .001));
    expect(starts, 1);
    expect(ends, 1);
    await key(tester, .arrowUp);
    expect(tester.getRect(ring), tester.getRect(find.byType(Slider).last));
  });

  testWidgets('长按快进按持续时间加速，不依赖遥控连发频率，松手只跳一次', (tester) async {
    final previews = <int>[];
    for (final repeats in [false, true]) {
      final player = _Player()..duration.value = 3600;
      await mount(
        tester,
        TvPlayback(
          key: ValueKey(repeats),
          controller: player,
          status: DataStatus.loaded.obs,
          retry: () {},
          child: const SizedBox.expand(),
        ),
      );
      await tester.sendKeyDownEvent(.arrowRight);
      expect(player.seekPosition.value, 45);
      for (var i = 0; i < 20; i++) {
        if (repeats) await tester.sendKeyRepeatEvent(.arrowRight);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(player.seekPosition.value, 185);
      for (var i = 0; i < 20; i++) {
        if (repeats) await tester.sendKeyRepeatEvent(.arrowRight);
        await tester.pump(const Duration(milliseconds: 100));
      }
      previews.add(player.seekPosition.value);
      expect(player.seeks, isEmpty);
      await tester.sendKeyUpEvent(.arrowRight);
      expect(player.seeks, [515]);
      await tester.pump(const Duration(seconds: 2));
      expect(player.seeks, hasLength(1));
    }
    expect(previews, [515, 515]);
  });

  testWidgets('按住快进期间换源，不能把旧预览提交到新视频', (tester) async {
    final player = _Player()..duration.value = 3600;
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: const SizedBox.expand(),
      ),
    );
    await tester.sendKeyDownEvent(.arrowRight);
    player.dataSource = NetworkSource(
      videoSource: 'https://example.invalid/next',
      audioSource: null,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyUpEvent(.arrowRight);
    expect(player.seeks, isEmpty);
    expect(player.isSeeking.value, isFalse);
  });

  testWidgets('重新打开播放工具栏时回到上次的底栏按钮', (tester) async {
    final player = _Player();
    await mount(
      tester,
      TvPlayback(
        controller: player,
        status: DataStatus.loaded.obs,
        retry: () {},
        child: Obx(
          () => player.showControls.value
              ? Align(
                  alignment: Alignment.bottomLeft,
                  child: Row(
                    children: [
                      ComBtn(icon: const Icon(Icons.play_arrow), onTap: () {}),
                      ComBtn(icon: const Icon(Icons.speed), onTap: () {}),
                    ],
                  ),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    await key(tester, .arrowDown);
    await key(tester, .arrowRight);
    expect(tester.getCenter(ring), tester.getCenter(find.byIcon(Icons.speed)));
    await key(tester, .contextMenu);
    await key(tester, .contextMenu);
    expect(tester.getCenter(ring), tester.getCenter(find.byIcon(Icons.speed)));
  });
}
