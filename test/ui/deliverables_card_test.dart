import 'package:dsh_android/ui/chat/deliverables_card.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PresentedFile file(String path, {String? description, int index = 0}) =>
    PresentedFile(
      path: path,
      seq: 25,
      index: index,
      turn: 1,
      callId: 'call-1',
      description: description,
    );

void main() {
  testWidgets('交付卡默认折叠，点开显示文件，点文件触发打开', (tester) async {
    PresentedFile? opened;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: DeliverablesCard(
            files: [
              file('/home/me/project/report.md', description: '调研报告'),
              file('/home/me/project/chart.pdf', index: 1),
            ],
            onOpen: (value) => opened = value,
          ),
        ),
      ),
    );

    expect(find.text('交付文件'), findsOneWidget);
    expect(find.text('2 个文件'), findsOneWidget);
    expect(find.text('report.md'), findsNothing);
    expect(find.text('调研报告'), findsNothing);

    await tester.tap(find.text('交付文件'));
    await tester.pumpAndSettle();

    expect(find.text('report.md'), findsOneWidget);
    expect(find.text('调研报告'), findsOneWidget);
    expect(find.text('chart.pdf'), findsOneWidget);
    // 没有说明时回退到扩展名。
    expect(find.text('PDF'), findsOneWidget);

    await tester.tap(find.text('report.md'));
    expect(opened?.path, '/home/me/project/report.md');

    await tester.tap(find.text('交付文件'));
    await tester.pumpAndSettle();
    expect(find.text('report.md'), findsNothing);
  });

  testWidgets('说明末尾的括号补充不显示', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: DeliverablesCard(
            files: [file('/tmp/a.md', description: '周报（自动生成）')],
            onOpen: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('交付文件'));
    await tester.pumpAndSettle();
    expect(find.text('周报'), findsOneWidget);
    expect(find.text('周报（自动生成）'), findsNothing);
  });
}
