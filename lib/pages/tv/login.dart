import 'dart:async';

import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/pages/tv/remote.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

typedef TvQr = ({String url, Future<TvScan> Function() poll});

class TvScan {
  const TvScan(this.message, {this.expired = false, this.save});
  final String message;
  final bool expired;
  final Future<void> Function()? save;
}

bool get _sameAccount =>
    Accounts.accountMode.every((entry) => entry == Accounts.main);

Future<TvQr> _requestCode() async {
  final code = (await LoginHttp.getHDcode()).data;
  return (
    url: code.url,
    poll: () async {
      final result = await LoginHttp.codePoll(code.authCode);
      if (result['status'] != true) {
        return TvScan(
          result['msg'] as String? ?? '等待扫码',
          expired: result['code'] == 86038,
        );
      }
      return TvScan(
        '正在登录…',
        save: () async {
          final data = result['data'];
          final unified = _sameAccount;
          final account = await LoginPageController.saveAccount(
            data,
            data['cookie_info']['cookies'],
          );
          for (final role in AccountType.values) {
            if (role == .main || unified || Accounts.get(role) == account) {
              await Accounts.set(role, account);
            }
            if (!Accounts.main.isLogin) throw StateError('登录失败');
          }
        },
      );
    },
  );
}

Future<bool> showTvLogin(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      requestFocus: true,
      barrierDismissible: false,
      builder: (_) => const TvLoginDialog(),
    ) ??
    false;

class TvLoginDialog extends StatefulWidget {
  const TvLoginDialog({super.key, this.requestCode = _requestCode});
  final Future<TvQr> Function() requestCode;

  @override
  State<TvLoginDialog> createState() => _TvLoginDialogState();
}

enum _LoginPhase { fetching, ready, saving, signedIn }

class _TvLoginDialogState extends State<TvLoginDialog> {
  late ModalRoute<Object?> _route;
  _LoginPhase _phase = .ready;
  int _generation = 0;
  Timer? _timer;
  String? _url;
  int _seconds = 0;
  String _message = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context)!;
    if (_generation == 0) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool _active(int generation) =>
      mounted && generation == _generation && _route.isActive;

  void _stop(String message, {bool signedIn = false}) {
    _generation++;
    _timer?.cancel();
    setState(() {
      _phase = signedIn ? .signedIn : .ready;
      _message = message;
      _url = null;
    });
  }

  Future<void> _refresh() async {
    if (_phase != .ready) return;
    final generation = ++_generation;
    _timer?.cancel();
    setState(() {
      _phase = .fetching;
      _url = null;
      _message = '正在获取二维码…';
    });
    try {
      final code = await widget.requestCode();
      if (!_active(generation)) return;
      setState(() {
        _phase = .ready;
        _seconds = 180;
        _url = code.url;
        _message = '请用哔哩哔哩客户端扫码确认';
      });
      var polling = false;
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
        if (!_active(generation)) return;
        if (timer.tick >= 180) {
          _stop('二维码已过期');
          return;
        }
        setState(() => _seconds = 180 - timer.tick);
        if (polling || !_route.isCurrent) return;
        polling = true;
        try {
          final scan = await code.poll();
          if (!_active(generation)) return;
          if (scan.expired) {
            _stop('二维码已过期');
            return;
          }
          setState(() => _message = scan.message);
          if (scan.save case final save?) {
            timer.cancel();
            setState(() => _phase = .saving);
            await save();
            if (_active(generation)) _stop('登录成功', signedIn: true);
          }
        } catch (_) {
          if (_active(generation)) _stop('登录失败，请刷新重试');
        } finally {
          polling = false;
        }
      });
    } catch (_) {
      if (_active(generation)) _stop('获取失败，请刷新重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == .signedIn && _route.isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _route.isCurrent) Navigator.pop(context, true);
      });
    }
    return PopScope<bool>(
      canPop: _phase != .saving && _phase != .signedIn,
      child: _content(),
    );
  }

  Widget _content() => TvRemote(
    onKey: (event) {
      if (event.logicalKey.isConfirm) _refresh();
    },
    child: Dialog(
      backgroundColor: const Color(0xff242a3d),
      child: FittedBox(
        fit: .scaleDown,
        child: SizedBox(
          width: 690,
          height: 318,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                if (_url case final url?) ...[
                  Container(
                    width: 270,
                    height: 270,
                    padding: const EdgeInsets.all(16),
                    color: Colors.white,
                    child: PrettyQrView.data(data: url),
                  ),
                  const SizedBox(width: 24),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: .center,
                    children: [
                      const Text(
                        '扫码登录',
                        style: TextStyle(color: Colors.white, fontSize: 26),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _url == null ? _message : '$_message · $_seconds 秒',
                        textAlign: .center,
                        maxLines: 2,
                        overflow: .ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _sameAccount
                            ? '同步用于主账号、观看记录、推荐和视频取流'
                            : '切换主账号，保留其他账号分工',
                        textAlign: .center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_phase != .signedIn)
                        TvHighlight(
                          active: true,
                          onTap: _refresh,
                          child: Text(_phase == .ready ? '确定刷新二维码' : '请稍候'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
