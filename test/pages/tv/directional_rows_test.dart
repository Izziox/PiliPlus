import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/tv_mode.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('个人页小统计横向优先同行，同行末端仍能离开', (tester) async {
    TvSettings.enabled.value = true;
    Widget target(
      String text,
      double left,
      double top,
      double width,
      double height,
    ) => Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: InkWell(onTap: () {}, child: Text(text)),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [tvRoutes],
        builder: (_, child) => TvRemote(child: child!),
        home: Material(
          child: Stack(
            children: [
              target('动态', 200, 150, 28, 42),
              target('关注', 425, 150, 28, 42),
              target('粉丝', 650, 150, 28, 42),
              target('缓存', 110, 194, 80, 80),
              target('历史', 302, 194, 80, 80),
              target('稍后', 494, 194, 80, 80),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    void focused(String text) => expect(
      tester
          .getRect(find.byKey(const ValueKey('tv-focus')))
          .contains(tester.getCenter(find.text(text))),
      isTrue,
      reason: '应聚焦 $text',
    );
    await key(.arrowLeft);
    focused('动态');
    await key(.arrowRight);
    focused('关注');
    await key(.arrowRight);
    focused('粉丝');
    await key(.arrowLeft);
    focused('关注');
    await key(.arrowDown);
    focused('稍后');
    await key(.arrowLeft);
    focused('历史');
  });
}
