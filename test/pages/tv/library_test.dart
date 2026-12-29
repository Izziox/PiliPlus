import 'dart:async';

import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/pages/tv/home.dart';
import 'package:PiliPlus/pages/tv/library.dart';
import 'package:PiliPlus/pages/tv/login.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'home_test.dart' show clips, focused, press;

Future<void> browse(WidgetTester tester, TvDestination destination) async {
  await press(tester, .goBack);
  for (var step = 0; step < destination.index; step++) {
    await press(tester, .arrowDown);
  }
  await press(tester, .select);
}

bool highlighted(WidgetTester tester, String id) =>
    tester.widget<Semantics>(find.byKey(ValueKey(id))).properties.focused!;

Future<void> start(
  WidgetTester tester, {
  required Future<TvPage> Function(TvQuery, int, TvCursor?) load,
  Future<bool> Function(BuildContext)? login,
  void Function(BaseVideoItemModel)? onOpen,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: TvHome(
        onExit: () {},
        load: (_, _) async => clips(1, 12),
        needsLogin: (_) => login != null,
        login: login ?? showTvLogin,
        loadLibrary: load,
        open: (context, item, active) async {
          onOpen?.call(item);
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  TvRemote(onKey: (_) {}, child: const SizedBox.expand()),
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<bool> fakeLogin(
  BuildContext context,
  Future<TvQr> Function() request,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => TvLoginDialog(requestCode: request),
    ) ??
    false;

Future<List<TvDestination>> openHistoryLogin(
  WidgetTester tester,
  Future<TvQr> Function() request,
) async {
  final opened = <TvDestination>[];
  await start(
    tester,
    login: (context) => fakeLogin(context, request),
    load: (query, _, _) async {
      opened.add(query.destination);
      return TvPage(clips(17, 1));
    },
  );
  await browse(tester, .history);
  expect(opened, isEmpty);
  return opened;
}

Future<void> whileCovered(WidgetTester tester, VoidCallback complete) async {
  final choice = showTvChoices(
    tester.element(find.byType(TvLoginDialog)),
    '更新提示',
    const ['稍后再说', '查看更新'],
  );
  await tester.pumpAndSettle();
  complete();
  await tester.pumpAndSettle();
  expect(find.text('更新提示'), findsOneWidget);
  expect(find.byType(TvLoginDialog), findsOneWidget);
  await press(tester, .enter);
  expect(find.text('更新提示'), findsNothing);
  expect(await choice, 0);
}

void main() {
  test('历史分P、完播、番剧和正在直播的房间保留对应标识', () {
    final source = History(business: 'archive', oid: 7, page: 2, cid: 102);
    final item = HistoryItemModel(history: source, progress: 23, title: '第二段');
    final video = TvEntry.history(item)!;
    expect(
      (tvItemId(video), video.resumeMs, video.part),
      ('av7-102', 23000, 2),
    );
    item.progress = -1;
    expect(TvEntry.history(item)!.resumeMs, 0);
    source
      ..cid = null
      ..page = 3;
    expect(tvItemId(TvEntry.history(item)!), 'av7-3');
    source
      ..business = 'pgc'
      ..epid = 65;
    expect(tvItemId(TvEntry.history(item)!), 'ep65');
    source.business = 'live';
    expect(TvEntry.history(item), isNull);
    item.liveStatus = 1;
    expect(tvItemId(TvEntry.history(item)!), 'live7');
    source.business = 'article';
    expect(TvEntry.history(item), isNull);
  });

  test('失效收藏、音频和课堂跳过，稍后再看保留播放标记', () {
    expect(TvEntry.favorite(FavDetailItemModel(attr: 9)), isNull);
    expect(TvEntry.favorite(FavDetailItemModel(type: 12)), isNull);
    expect(TvEntry.watchLater(LaterItemModel(isPugv: true)), isNull);
    final video = TvEntry.watchLater(
      LaterItemModel(aid: 8, cid: 21, progress: 10),
    )!;
    expect(
      (video.later, video.resumeMs, tvItemId(video)),
      (true, 10000, 'av8-21'),
    );
    final episode = TvEntry.watchLater(
      LaterItemModel(isPgc: true, redirectUrl: '/play/ep12'),
    )!;
    expect(tvItemId(episode), 'ep12');
  });

  testWidgets('系统输入法提交中文，搜索结果播放返回原卡片，取消修改不清空', (tester) async {
    final requests = <String>[];
    final opened = <int>[];
    await start(
      tester,
      load: (query, page, cursor) async {
        requests.add(query.keyword!);
        return TvPage(clips(50, 6), more: false);
      },
      onOpen: (item) => opened.add(item.aid!),
    );
    await browse(tester, .search);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField), '  风景  ');
    await press(tester, .arrowLeft);
    await press(tester, .arrowDown);
    expect(opened, isEmpty);
    await tester.testTextInput.receiveAction(.search);
    await tester.pumpAndSettle();
    expect(requests, ['风景']);
    expect(focused(tester, 50), isTrue);
    await press(tester, .arrowRight);
    await press(tester, .enter);
    await press(tester, .goBack);
    expect(opened, [51]);
    expect(focused(tester, 51), isTrue);
    await press(tester, .arrowUp);
    await press(tester, .select);
    expect(find.text('风景'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '另一个词');
    await press(tester, .escape);
    await press(tester, .arrowDown);
    expect(focused(tester, 51), isTrue);
    expect(requests, ['风景']);
  });

  testWidgets('输入法展开时先收键盘，再返回侧栏，确定键也能提交', (tester) async {
    addTearDown(tester.view.resetViewInsets);
    final searches = <String>[];
    await start(
      tester,
      load: (query, _, _) async {
        searches.add(query.keyword!);
        return TvPage(clips(23, 1));
      },
    );
    await browse(tester, .search);
    tester.view.viewInsets = const FakeViewPadding(bottom: 160);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.byType(TextField), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await press(tester, .goBack);
    expect(find.byType(TextField), findsNothing);
    await press(tester, .enter);
    await tester.enterText(find.byType(TextField), '关键词');
    await press(tester, .select);
    expect(searches, ['关键词']);
    expect(focused(tester, 23), isTrue);
  });

  testWidgets('个人页扫码过期、刷新和成功后回到所选入口', (tester) async {
    var requests = 0;
    var saved = 0;
    final opened = await openHistoryLogin(tester, () async {
      requests++;
      return (
        url: 'tv-test',
        poll: () => Future.value(
          requests == 1
              ? const TvScan('', expired: true)
              : TvScan(
                  '确认',
                  save: () async {
                    saved++;
                  },
                ),
        ),
      );
    });
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('二维码已过期'), findsOneWidget);
    await tester.sendKeyDownEvent(.enter);
    await tester.sendKeyRepeatEvent(.enter);
    await tester.sendKeyUpEvent(.enter);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect((requests, saved), (2, 1));
    expect(opened, [TvDestination.history]);
    expect(focused(tester, 17), isTrue);
  });

  testWidgets('遮挡期间取码成功，关闭更新提示后可刷新和返回', (tester) async {
    final pending = Completer<TvQr>();
    var requests = 0;
    final opened = await openHistoryLogin(tester, () {
      requests++;
      return pending.future;
    });
    await whileCovered(tester, () {
      pending.complete((
        url: 'tv-test',
        poll: () => Future.value(const TvScan('等待')),
      ));
    });
    expect(find.text('确定刷新二维码'), findsOneWidget);
    expect(requests, 1);
    await press(tester, .select);
    expect(requests, 2);
    await press(tester, .goBack);
    expect(find.byType(TvLoginDialog), findsNothing);
    expect(opened, isEmpty);
  });

  testWidgets('扫码确认与更新提示同帧到达，不误关新提示或重复保存', (tester) async {
    final poll = Completer<TvScan>();
    var saves = 0;
    final opened = await openHistoryLogin(
      tester,
      () async => (
        url: 'tv-test',
        poll: () => poll.future,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    late Future<int?> prompt;
    final context = tester.element(find.byType(TvLoginDialog));
    tester.binding.addPostFrameCallback((_) {
      prompt = showTvChoices(context, '更新提示', const ['稍后再说']);
    });
    poll.complete(
      TvScan(
        '确认',
        save: () async {
          saves++;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('更新提示'), findsOneWidget);
    expect(opened, isEmpty);
    await press(tester, .goBack);
    expect(find.byType(TvLoginDialog), findsNothing);
    expect(await prompt, isNull);
    expect(opened, [TvDestination.history]);
    expect(saves, 1);
  });

  testWidgets('遮挡期间保存成功，等所有提示关闭后仅进入一次历史', (tester) async {
    final saving = Completer<void>();
    var saves = 0;
    final opened = await openHistoryLogin(
      tester,
      () async => (
        url: 'tv-test',
        poll: () => Future.value(
          TvScan(
            '正在登录',
            save: () {
              saves++;
              return saving.future;
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(saves, 1);
    final prompt = showTvChoices(
      tester.element(find.byType(TvLoginDialog)),
      '其他提示',
      const ['关闭'],
    );
    await tester.pumpAndSettle();
    await whileCovered(tester, saving.complete);
    expect(find.text('其他提示'), findsOneWidget);
    expect(opened, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await prompt, isNull);
    expect(find.byType(TvLoginDialog), findsNothing);
    expect(saves, 1);
    expect(opened, [TvDestination.history]);
    expect(focused(tester, 17), isTrue);
  });

  testWidgets('遮挡期间取码和保存失败，确认重试后仍能登录', (tester) async {
    final pending = Completer<TvQr>();
    final saving = Completer<void>();
    final poll = Completer<TvScan>();
    var requests = 0;
    final opened = await openHistoryLogin(tester, () async {
      if (++requests == 1) return pending.future;
      if (requests == 3) return (url: 'tv-retry', poll: () => poll.future);
      return (
        url: 'tv-test',
        poll: () => Future.value(TvScan('正在登录', save: () => saving.future)),
      );
    });
    await whileCovered(tester, () => pending.completeError(StateError('断网')));
    expect(find.text('获取失败，请刷新重试'), findsOneWidget);
    await press(tester, .select);
    await tester.pump(const Duration(seconds: 1));
    await whileCovered(tester, () => saving.completeError(StateError('写入失败')));
    expect(find.text('登录失败，请刷新重试'), findsOneWidget);
    expect(opened, isEmpty);
    await press(tester, .enter);
    await tester.pump(const Duration(seconds: 1));
    await whileCovered(tester, () {
      poll.complete(const TvScan('确认', save: Future<void>.value));
    });
    expect(requests, 3);
    expect(opened, [TvDestination.history]);
  });

  for (final expired in [true, false]) {
    testWidgets(expired ? '遮挡到超时后忽略迟到确认' : '登录框退出动画期间忽略迟到确认', (tester) async {
      final poll = Completer<TvScan>();
      var saves = 0;
      final opened = await openHistoryLogin(
        tester,
        () async => (
          url: 'tv-test',
          poll: () => poll.future,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      if (expired) {
        showTvChoices(
          tester.element(find.byType(TvLoginDialog)),
          '更新提示',
          const ['稍后再说'],
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 180));
      }
      await tester.binding.handlePopRoute();
      poll.complete(
        TvScan(
          '确认',
          save: () async {
            saves++;
          },
        ),
      );
      await tester.pumpAndSettle();
      if (expired) {
        expect(find.text('二维码已过期'), findsOneWidget);
        await press(tester, .goBack);
      }
      expect(saves, 0);
      expect(opened, isEmpty);
      expect(find.byType(TvLoginDialog), findsNothing);
    });
  }

  testWidgets('刷新和关闭都丢弃迟到扫码结果，轮询不重入', (tester) async {
    final polls = <Completer<TvScan>>[];
    var saved = 0;
    await start(
      tester,
      login: (context) => fakeLogin(
        context,
        () async => (
          url: 'tv-test',
          poll: () {
            final pending = Completer<TvScan>();
            polls.add(pending);
            return pending.future;
          },
        ),
      ),
      load: (_, _, _) async => throw StateError('不能进入个人列表'),
    );
    await browse(tester, .favorites);
    await tester.pump(const Duration(seconds: 3));
    expect(polls, hasLength(1));
    await press(tester, .select);
    final success = TvScan(
      '确认',
      save: () async {
        saved++;
      },
    );
    polls.first.complete(success);
    await tester.pump(const Duration(seconds: 2));
    expect(polls, hasLength(2));
    await press(tester, .goBack);
    polls.last.complete(success);
    await tester.pumpAndSettle();
    expect(saved, 0);
    expect(find.byType(TvLoginDialog), findsNothing);
    expect(focused(tester, 1), isFalse);
  });

  testWidgets('历史游标跨过无可播内容的页，重试后保留分P和进度', (tester) async {
    final pages = <int>[];
    final opened = <TvEntry>[];
    await start(
      tester,
      load: (query, page, cursor) async {
        pages.add(page);
        if (page == 0) {
          return TvPage(clips(20, 3), cursor: (max: 11, viewAt: 80));
        }
        if (page == 1) {
          expect(cursor, (max: 11, viewAt: 80));
          return const TvPage([], cursor: (max: 12, viewAt: 72));
        }
        expect(cursor, (max: 12, viewAt: 72));
        if (pages.length == 3) throw StateError('断网');
        return TvPage([
          for (final cid in [88, 88, 99])
            TvEntry(name: '分集 $cid', resumeMs: 5000)
              ..aid = 9
              ..cid = cid,
        ], more: false);
      },
      onOpen: (item) => opened.add(item as TvEntry),
    );
    await browse(tester, .history);
    await press(tester, .arrowRight);
    await press(tester, .arrowDown);
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .enter);
    expect(highlighted(tester, 'av9-99'), isTrue);
    await press(tester, .arrowDown);
    await press(tester, .select);
    await press(tester, .goBack);
    expect(opened.single.resumeMs, 5000);
    expect(highlighted(tester, 'av9-99'), isTrue);
    expect(pages, [0, 1, 2, 1, 2]);
  });

  testWidgets('扫码请求异常可重试，小屏按钮可见，三分钟超时后停止轮询', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 360);
    var requests = 0;
    var polls = 0;
    await start(
      tester,
      login: (context) => fakeLogin(context, () async {
        if (++requests == 1) throw StateError('断网');
        return (
          url: 'tv-test',
          poll: () {
            polls++;
            return Future.value(const TvScan('等待'));
          },
        );
      }),
      load: (_, _, _) async => const TvPage([]),
    );
    await browse(tester, .login);
    expect(find.text('获取失败，请刷新重试'), findsOneWidget);
    await press(tester, .select);
    expect(tester.getRect(find.text('确定刷新二维码')).bottom, lessThan(360));
    await tester.pump(const Duration(seconds: 180));
    await tester.pumpAndSettle();
    expect(find.text('二维码已过期'), findsOneWidget);
    final count = polls;
    await tester.pump(const Duration(seconds: 4));
    expect(polls, count);
    await press(tester, .goBack);
  });

  testWidgets('真实选片入口向路由传入历史毫秒、稍后再看标志和直播房间号', (tester) async {
    addTearDown(Get.reset);
    final entries = [
      TvEntry.history(
        HistoryItemModel(
          history: History(business: 'archive', oid: 7, cid: 38),
          progress: 49,
        ),
      )!,
      TvEntry.watchLater(LaterItemModel(aid: 15, cid: 40))!,
      TvEntry(name: '直播')..roomId = 101,
    ];
    Widget screen() => TvRemote(onKey: (_) {}, child: const SizedBox.expand());
    await tester.pumpWidget(
      GetMaterialApp(
        home: TvHome(onExit: () {}, load: (_, _) async => entries),
        getPages: [
          GetPage(name: '/videoV', page: screen),
          GetPage(name: '/liveRoom', page: screen),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, .select);
    expect(Get.currentRoute, '/videoV');
    expect(Get.arguments['progress'], 49000);
    expect(Get.arguments['cid'], 38);
    await press(tester, .goBack);
    expect(highlighted(tester, 'av7-38'), isTrue);
    await press(tester, .arrowRight);
    await press(tester, .enter);
    expect(Get.arguments['viewLater'], isTrue);
    await press(tester, .goBack);
    await press(tester, .arrowRight);
    await press(tester, .enter);
    expect(Get.currentRoute, '/liveRoom');
    expect(Get.arguments, 101);
    await press(tester, .goBack);
    expect(highlighted(tester, 'live101'), isTrue);
  });

  testWidgets('收藏夹逐层恢复选中项和首页，空文件夹也能返回', (tester) async {
    await start(
      tester,
      load: (query, _, _) async => switch (query.folder?.folderId) {
        null => TvPage([
          for (var id = 1; id <= 9; id++) TvEntry(name: '夹$id', folderId: id),
        ]),
        1 => const TvPage([], more: false),
        _ => TvPage(clips(30, 9)),
      },
    );
    await press(tester, .arrowRight);
    await browse(tester, .favorites);
    await press(tester, .select);
    expect(find.textContaining('确定重试'), findsOneWidget);
    await press(tester, .goBack);
    expect(highlighted(tester, 'folder1'), isTrue);
    await press(tester, .arrowDown);
    await press(tester, .enter);
    await press(tester, .arrowRight);
    await press(tester, .select);
    await press(tester, .goBack);
    expect(focused(tester, 31), isTrue);
    await press(tester, .goBack);
    expect(highlighted(tester, 'folder4'), isTrue);
    await press(tester, .goBack);
    for (var step = 0; step < TvDestination.favorites.index; step++) {
      await press(tester, .arrowUp);
    }
    await press(tester, .arrowRight);
    expect(focused(tester, 2), isTrue);
  });

  testWidgets('小屏侧栏随焦点滚动，稍后再看迟到的请求不覆盖直播', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 360);
    final pending = Completer<TvPage>();
    await start(
      tester,
      load: (query, _, _) async => query.destination == .later
          ? pending.future
          : TvPage([TvEntry(name: '直播间')..roomId = 77], more: false),
    );
    await browse(tester, .later);
    await press(tester, .goBack);
    await press(tester, .arrowDown);
    expect(tester.getRect(find.text('直播')).bottom, lessThan(360));
    await press(tester, .arrowRight);
    pending.complete(TvPage(clips(75, 2)));
    await tester.pumpAndSettle();
    expect(highlighted(tester, 'live77'), isTrue);
    await press(tester, .select);
    await press(tester, .escape);
    expect(highlighted(tester, 'live77'), isTrue);
    expect(find.text('视频 75'), findsNothing);
  });
}
