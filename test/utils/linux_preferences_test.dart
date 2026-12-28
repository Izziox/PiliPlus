import 'dart:io';

import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-pref-test-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  setUp(() => GStorage.setting.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('the fork refresh preference takes precedence', () async {
    await GStorage.setting.put(SettingBoxKey.showRefreshFAB, false);
    expect(Pref.homeRefreshFab, isFalse);
    await GStorage.setting.put(SettingBoxKey.homeRefreshFab, true);
    expect(Pref.homeRefreshFab, isTrue);
    await GStorage.setting.put(SettingBoxKey.showRefreshFAB, true);
    await GStorage.setting.put(SettingBoxKey.homeRefreshFab, false);
    expect(Pref.homeRefreshFab, isFalse);
  });

  test('Linux defaults enable refresh and prefer AVC and HEVC', () {
    expect(Pref.homeRefreshFab, isTrue);
    expect(Pref.enableHA, isTrue);
    expect(Pref.preferCodecs, [
      VideoDecodeFormatType.AVC,
      VideoDecodeFormatType.HEVC,
    ]);
    expect(Pref.preferCodecsCellular, Pref.preferCodecs);
  }, skip: !Platform.isLinux);

  test('explicit codecs and decoder override the defaults', () async {
    await GStorage.setting.putAll({
      SettingBoxKey.preferCodecs: ['AV1', 'AVC'],
      SettingBoxKey.preferCodecsCellular: ['HEVC'],
      SettingBoxKey.hardwareDecoding: 'no',
      SettingBoxKey.enableHA: false,
    });
    expect(Pref.preferCodecs, [
      VideoDecodeFormatType.AV1,
      VideoDecodeFormatType.AVC,
    ]);
    expect(Pref.preferCodecsCellular, [VideoDecodeFormatType.HEVC]);
    expect(Pref.hardwareDecoding, 'no');
    expect(Pref.enableHA, isFalse);
  });
}
