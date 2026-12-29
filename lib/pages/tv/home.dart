import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/tv/feed.dart';
import 'package:PiliPlus/pages/tv/library.dart';
import 'package:PiliPlus/pages/tv/login.dart';
import 'package:PiliPlus/pages/tv/mode.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/pages/tv/search.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum _Area { rail, tabs, grid, retry }

class _Listing {
  _Listing(this.query);
  final TvQuery query;
  final videos = <BaseVideoItemModel>[];
  final ids = <String>{};
  int index = 0;
  int page = 0;
  TvCursor? cursor;
  bool more = true;
}

class TvHome extends StatefulWidget {
  const TvHome({
    super.key,
    required this.onExit,
    this.load = loadTvVideos,
    this.open = openTvVideo,
    this.loadLibrary = loadTvLibrary,
    this.needsLogin = tvNeedsLogin,
    this.login = showTvLogin,
  });

  final VoidCallback onExit;
  final Future<TvPage> Function(TvQuery, int, TvCursor?) loadLibrary;
  final bool Function(TvDestination) needsLogin;
  final Future<bool> Function(BuildContext) login;
  final Future<List<BaseVideoItemModel>> Function(TvFeed, int) load;
  final Future<void> Function(
    BuildContext,
    BaseVideoItemModel,
    ValueGetter<bool>,
  )
  open;

  @override
  State<TvHome> createState() => _TvHomeState();
}

class _TvHomeState extends State<TvHome> {
  static const _columns = 3;
  static const _gap = 12.0;
  final _scroll = ScrollController();
  final _railKey = GlobalKey();
  var _home = _Listing(const TvQuery(.home));
  late _Listing _list = _home;
  _Listing? _folders;
  TvDestination get _section => _list.query.destination;
  String _keyword = '';
  _Area _area = .grid;
  TvDestination _destination = .home;
  TvFeed _feed = .recommended;
  TvFeed _tab = .recommended;
  int _request = 0;
  int? _pending;
  double _stride = 0;
  double _viewportHeight = 0;
  bool _loading = false;
  Object? _opening;
  String? _retryReason;
  bool _retryRefresh = false;
  bool _playError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _restore(String? id) {
    if (_list.videos.isEmpty) return;
    final found = _list.videos.indexWhere((video) => tvItemId(video) == id);
    _list.index = found < 0
        ? _list.index.clamp(0, _list.videos.length - 1)
        : found;
    _reveal();
  }

  void _offerRetry(String reason) {
    _retryReason = reason;
    if (_area == .grid &&
        (_list.videos.isEmpty || _pending != null || _retryRefresh)) {
      _area = .retry;
    }
  }

  Future<void> _load({bool refresh = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _retryReason = null;
      _playError = false;
      _retryRefresh = refresh;
    });
    try {
      final home = _section == .home;
      final appendHome = home && !refresh && _list.videos.isNotEmpty;
      var page = refresh ? 0 : _list.page;
      final pageLimit = page + (home && !appendHome ? 1 : 5);
      var cursor = refresh ? null : _list.cursor;
      final ids = <String>{};
      final added = <BaseVideoItemModel>[];
      late TvPage result;
      do {
        result = home
            ? TvPage(await widget.load(_feed, page))
            : await widget.loadLibrary(_list.query, page, cursor);
        if (!mounted || request != _request) return;
        for (final item in result.items) {
          final id = tvItemId(item);
          if (id != null &&
              (refresh || !_list.ids.contains(id)) &&
              ids.add(id)) {
            added.add(item);
          }
        }
        page++;
        cursor = result.cursor;
        if (appendHome && added.isEmpty) _list.page = page;
      } while (added.isEmpty && result.more && page < pageLimit);
      if (home && added.isEmpty) {
        _offerRetry(appendHome ? '暂无新视频' : '暂无内容');
        return;
      }
      final oldId = _list.videos.isEmpty
          ? null
          : tvItemId(_list.videos[_list.index]);
      if (refresh) {
        _list.ids.clear();
        _list.videos.clear();
        if (added.isEmpty) _list.index = 0;
      }
      _list.ids.addAll(ids);
      _list.videos.addAll(added);
      _list.page = page;
      _list.cursor = cursor;
      _list.more = result.more;
      if (_list.videos.isEmpty) {
        _retryRefresh = !result.more;
        _offerRetry('暂无内容');
      } else {
        if (_area == .retry) _area = .grid;
        if (_pending case final next? when _area == .grid) {
          _list.index = next.clamp(0, _list.videos.length - 1);
          _reveal();
        } else if (refresh) {
          _restore(oldId);
        }
      }
    } catch (_) {
      if (mounted && request == _request) _offerRetry('加载失败');
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _pending = null;
        });
      }
    }
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _list.videos.isEmpty) return;
      final position = _scroll.position;
      final top = (_list.index ~/ _columns) * _stride;
      final bottom = top + _stride - _gap;
      final offset = top < position.pixels
          ? top
          : bottom - position.viewportDimension > position.pixels
          ? bottom - position.viewportDimension
          : position.pixels;
      if (offset != position.pixels) {
        _scroll.jumpTo(offset.clamp(0, position.maxScrollExtent));
      }
    });
  }

  Future<void> _play() async {
    if (_opening != null || _list.videos.isEmpty) return;
    final token = Object();
    bool isActive() => mounted && _opening == token;
    final item = _list.videos[_list.index];
    if (item is TvEntry && item.folderId != null) {
      _folders = _list;
      _switch(_Listing(TvQuery(.favorites, folder: item)));
      return;
    }
    setState(() {
      _pending = null;
      _opening = token;
      _playError = false;
    });
    try {
      await widget.open(context, item, isActive);
    } catch (_) {
      if (isActive()) _playError = true;
    } finally {
      if (isActive()) {
        setState(() => _opening = null);
        _restore(tvItemId(item));
      }
    }
  }

  void _revealRail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_railKey.currentContext case final item?) {
        Scrollable.ensureVisible(item, alignment: .5);
      }
    });
  }

  void _toRail() {
    _area = .rail;
    _destination = _section;
    _revealRail();
  }

  void _back() {
    if (_area == .rail) {
      widget.onExit();
    } else {
      setState(() {
        _pending = null;
        _opening = null;
        if (_list.query.folder != null && _folders != null) {
          _switch(_folders!);
        } else {
          _toRail();
        }
      });
    }
  }

  void _enterGrid() {
    _area = _list.videos.isEmpty && _retryReason != null ? .retry : .grid;
    _tab = _feed;
    _reveal();
  }

  void _switch(_Listing listing) {
    _request++;
    _opening = _pending = null;
    _loading = _playError = false;
    _retryReason = null;
    if (listing.query.folder == null) _folders = null;
    _list = listing;
    _destination = _section;
    _enterGrid();
    if (_list.videos.isEmpty) _load();
  }

  Future<void> _search() async {
    final keyword = await showTvSearch(context, _keyword);
    if (!mounted || keyword == null) return;
    setState(() {
      _keyword = keyword;
      _switch(_Listing(TvQuery(.search, keyword: keyword)));
    });
  }

  Future<void> _login(TvDestination target) async {
    if (!await widget.login(context) || !mounted) return;
    setState(() {
      _home = _Listing(const TvQuery(.home));
      _switch(target == .login ? _home : _Listing(TvQuery(target)));
    });
  }

  void _activate() {
    switch (_area) {
      case .rail:
        switch (_destination) {
          case .home:
            if (_section == .home) {
              _enterGrid();
            } else {
              _switch(_home);
            }
          case .refresh:
            _enterGrid();
            _load(refresh: true);
          case .settings:
            showTvMode(context);
          case .search:
            _search();
          case .login:
            _login(.login);
          default:
            if (widget.needsLogin(_destination)) {
              _login(_destination);
            } else if (_section == _destination) {
              _enterGrid();
            } else {
              _switch(_Listing(TvQuery(_destination)));
            }
        }
      case .tabs:
        if (_section == .search) {
          _search();
        } else if (_list.query.folder != null) {
          _back();
        } else if (_section != .home) {
          _enterGrid();
          _load(refresh: true);
        } else if (_feed != _tab) {
          _feed = _tab;
          _home = _Listing(const TvQuery(.home));
          _switch(_home);
        } else {
          _enterGrid();
        }
      case .retry:
        if (_loading) return;
        if (_list.videos.isNotEmpty && !_retryRefresh) {
          _pending = _list.index + _columns;
        }
        _load(refresh: _retryRefresh);
      case .grid:
        _play();
    }
  }

  void _handle(KeyEvent event) {
    if (event is KeyUpEvent || _opening != null) return;
    final key = event.logicalKey;
    setState(() {
      if (key.isConfirm) {
        _activate();
        return;
      }
      _pending = null;
      _playError = false;
      final down = key == .arrowDown;
      final up = key == .arrowUp;
      final left = key == .arrowLeft;
      switch (_area) {
        case .rail:
          if (up || down) {
            _destination =
                TvDestination.values[(_destination.index + (down ? 1 : -1))
                    .clamp(0, TvDestination.values.length - 1)];
            _revealRail();
          } else if (!left) {
            if (_destination == .refresh ||
                _destination == .settings ||
                _destination == .login ||
                _destination == _section) {
              _enterGrid();
            } else {
              _activate();
            }
          }
        case .tabs:
          if (_section != .home) {
            if (left) _toRail();
            if (down) _enterGrid();
          } else if (down) {
            _activate();
          } else if (left && _tab.index == 0) {
            _toRail();
          } else if (!up) {
            _tab =
                TvFeed.values[(_tab.index + (left ? -1 : 1)).clamp(
                  0,
                  TvFeed.values.length - 1,
                )];
          }
        case .retry:
          if (left) _toRail();
          if (up) _area = _list.videos.isEmpty ? .tabs : .grid;
        case .grid:
          if (up && _list.index < _columns) {
            _area = .tabs;
            _tab = _feed;
          } else if (left && _list.index % _columns == 0) {
            _toRail();
          } else if (down &&
              _list.videos.isNotEmpty &&
              (_list.index ~/ _columns + 1) * _columns >= _list.videos.length) {
            if (_retryReason != null) {
              _area = .retry;
            } else if (!_list.more) {
              return;
            } else {
              _pending = _list.index + _columns;
              if (!_loading) _load();
            }
          } else if (_list.videos.isNotEmpty) {
            if (up || down) {
              _list.index = (_list.index + (down ? _columns : -_columns)).clamp(
                0,
                _list.videos.length - 1,
              );
            } else if (left) {
              _list.index--;
            } else if (_list.index % _columns < _columns - 1 &&
                _list.index + 1 < _list.videos.length) {
              _list.index++;
            }
            _reveal();
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _back();
    },
    child: TvRemote(
      onKey: _handle,
      repeatScope: () => (_list, _area, _opening),
      child: Material(
        color: const Color(0xff151927),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width * .035,
              vertical: 12,
            ),
            child: MainLayout(
              bottomNav: null,
              sideBar: SizedBox(
                width: 140,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: [
                      const SizedBox(
                        height: 64,
                        child: Center(
                          child: Text(
                            'PiliPlus',
                            style: TextStyle(
                              color: Color(0xffff89ad),
                              fontWeight: .w800,
                              fontSize: 26,
                            ),
                          ),
                        ),
                      ),
                      for (final item in TvDestination.values)
                        TvHighlight(
                          active: _area == .rail && item == _destination,
                          key: _area == .rail && item == _destination
                              ? _railKey
                              : null,
                          selected: item == _section,
                          onTap: () => setState(() {
                            _area = .rail;
                            _destination = item;
                            _activate();
                          }),
                          child: Text(item.label, textAlign: .center),
                        ),
                    ],
                  ),
                ),
              ),
              body: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 64,
                      child: Row(
                        children: [
                          if (_section != .home)
                            Flexible(
                              child: TvHighlight(
                                active: _area == .tabs,
                                selected: true,
                                onTap: () => setState(() {
                                  _area = .tabs;
                                  _activate();
                                }),
                                child: Text(_list.query.label),
                              ),
                            )
                          else
                            for (final item in TvFeed.values)
                              TvHighlight(
                                active: _area == .tabs && item == _tab,
                                selected: item == _feed,
                                onTap: () => setState(() {
                                  _area = .tabs;
                                  _tab = item;
                                  _activate();
                                }),
                                child: Text(item.label),
                              ),
                          const Spacer(),
                          if (_list.videos.isNotEmpty)
                            Text(
                              '${_list.index + 1} / ${_list.videos.length}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 17,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _list.videos.isEmpty
                          ? const SizedBox.shrink()
                          : LayoutBuilder(builder: _grid),
                    ),
                    if (_area == .grid && _list.videos.isEmpty && _loading)
                      const TvHighlight(active: true, child: Text('加载中…'))
                    else if (_area == .retry)
                      TvHighlight(
                        active: true,
                        onTap: _activate,
                        child: Text(_loading ? '加载中…' : '$_retryReason · 确定重试'),
                      )
                    else
                      SizedBox(
                        height: 38,
                        child: Center(
                          child: Text(
                            _opening != null
                                ? '正在打开视频…'
                                : _playError
                                ? '无法打开视频 · 确定重试'
                                : _loading
                                ? '加载中…'
                                : _retryReason != null
                                ? '$_retryReason · 向下重试'
                                : _area == .rail
                                ? '上下选择    确定进入    返回桌面'
                                : _section == .favorites &&
                                      _list.query.folder == null
                                ? '确定打开收藏夹    返回侧栏'
                                : _list.query.folder != null
                                ? '确定播放    返回收藏夹'
                                : '方向键选片    确定播放    返回侧栏',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _grid(BuildContext context, BoxConstraints constraints) {
    final width = (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
    final height = (width * 9 / 16 + 46).clamp(1.0, constraints.maxHeight);
    if (_stride != height + _gap || _viewportHeight != constraints.maxHeight) {
      _stride = height + _gap;
      _viewportHeight = constraints.maxHeight;
      _reveal();
    }
    return GridView.builder(
      controller: _scroll,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns,
        mainAxisExtent: height,
        mainAxisSpacing: _gap,
        crossAxisSpacing: _gap,
      ),
      itemCount: _list.videos.length,
      itemBuilder: (context, index) {
        final item = _list.videos[index];
        final active = _area == .grid && index == _list.index;
        return Semantics(
          key: ValueKey(tvItemId(item)!),
          focused: active,
          button: true,
          child: GestureDetector(
            onTap: () {
              _area = .grid;
              _list.index = index;
              _play();
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: active ? const Color(0xffff89ad) : Colors.transparent,
                  width: 4,
                ),
              ),
              child: Column(
                crossAxisAlignment: .stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: .expand,
                      children: [
                        if (item.cover != null)
                          NetworkImgLayer.adaptive(src: item.cover)
                        else
                          const ColoredBox(color: Color(0xff30364b)),
                        if (item is TvEntry && item.folderId != null)
                          const Icon(
                            Icons.folder,
                            color: Colors.white,
                            size: 40,
                          ),
                        if (item is TvEntry && item.roomId != null)
                          const Positioned(
                            left: 6,
                            top: 5,
                            child: ColoredBox(
                              color: Color(0xff9e2554),
                              child: Text(
                                ' 直播中 ',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        if (item.duration > 0)
                          Positioned(
                            right: 6,
                            bottom: 5,
                            child: ColoredBox(
                              color: Colors.black87,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                child: Text(
                                  DurationUtils.formatDuration(item.duration),
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      color: active ? Colors.white : Colors.white70,
                      fontWeight: active ? .bold : .normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
