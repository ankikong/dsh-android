import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('玻璃模糊默认关闭，显式开启才启用', () {
    expect(buildLightTheme().extension<DshSurfaces>()!.blurEnabled, isFalse);
    expect(buildDarkTheme().extension<DshSurfaces>()!.blurEnabled, isFalse);
    expect(
      buildLightTheme(glassBlur: true).extension<DshSurfaces>()!.blurEnabled,
      isTrue,
    );
    expect(
      buildDarkTheme(glassBlur: true).extension<DshSurfaces>()!.blurEnabled,
      isTrue,
    );
  });
}
