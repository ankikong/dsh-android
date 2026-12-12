import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('玻璃模糊默认关闭，显式开启后重启仍保留', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final first = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(first.dispose);
    expect(first.read(settingsProvider).glassBlur, isFalse);

    first.read(settingsProvider.notifier).setGlassBlur(true);
    expect(first.read(settingsProvider).glassBlur, isTrue);

    // 模拟重启：同一份 prefs 新建容器，显式选择不能被默认值覆盖。
    final second = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(second.dispose);
    expect(second.read(settingsProvider).glassBlur, isTrue);
  });
}
