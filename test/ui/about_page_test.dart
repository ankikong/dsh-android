import 'package:dsh_android/ui/settings/about_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrap(Widget child) => MaterialApp(theme: buildLightTheme(), home: child);

void main() {
  testWidgets('关于页显示版本、远程-only 说明和许可入口', (tester) async {
    await tester.pumpWidget(wrap(const AboutPage()));
    expect(find.text('DSH 远程'), findsOneWidget);
    expect(find.text('版本 1.0.0'), findsOneWidget);
    expect(find.text('只连远程 dsh web'), findsOneWidget);
    expect(find.text('第三方声明'), findsOneWidget);
    expect(find.text('开源许可'), findsOneWidget);
  });

  testWidgets('第三方声明读取内置资源', (tester) async {
    await tester.pumpWidget(wrap(const ThirdPartyNoticesPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Third-party notices'), findsOneWidget);
  });
}
