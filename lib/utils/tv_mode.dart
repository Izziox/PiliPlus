import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum TvMode {
  auto('自动'),
  on('开启'),
  off('关闭');

  const TvMode(this.label);
  final String label;

  bool enabled(Map<String, Object?> features) => switch (this) {
    auto => features['television'] == true || features['leanback'] == true,
    on => true,
    off => false,
  };
}

abstract final class TvSettings {
  static const channel = MethodChannel('piliplus/tv');
  static final enabled = ValueNotifier(false);
  static TvMode mode = TvMode.auto;
  static Map<String, Object?> _features = const {};

  static String? get deviceInfo => switch (_features) {
    {'system': final String system, 'abis': final String abis} =>
      '$system · $abis',
    _ => null,
  };

  static bool get promptOnDirection =>
      mode == .auto && _features['touchscreen'] == false && !enabled.value;

  static Future<void> init() async {
    try {
      _features =
          await channel.invokeMapMethod<String, Object?>('features') ??
          const {};
    } on MissingPluginException {
      _features = const {};
    } on PlatformException {
      _features = const {};
    }
    final saved = GStorage.setting.get(SettingBoxKey.tvMode);
    mode = TvMode.values.asNameMap()[saved] ?? .auto;
    enabled.value = mode.enabled(_features);
  }

  static Future<void> setMode(TvMode value) async {
    await GStorage.setting.put(SettingBoxKey.tvMode, value.name);
    mode = value;
    enabled.value = mode.enabled(_features);
  }
}
