import 'dart:typed_data';

import 'package:dsh_android/state/files.dart';
import 'package:dsh_android/ui/files/files_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrap(FilePreview preview) => ProviderScope(
  overrides: [filePreviewProvider.overrideWith((ref, target) async => preview)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: const FilePreviewPage(
      sessionId: 'session-1',
      path: 'artifacts/a.bin',
      name: 'a.bin',
    ),
  ),
);

void main() {
  testWidgets('不能预览的二进制文件显示用其他应用打开', (tester) async {
    await tester.pumpWidget(
      wrap(
        FilePreview(
          data: Uint8List.fromList([0, 1, 2, 3]),
          note: '二进制文件，共 4 字节，暂不支持预览。',
          absolutePath: '/data/src/demo/artifacts/a.bin',
          size: 4,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('二进制文件，共 4 字节，暂不支持预览。'), findsOneWidget);
    expect(find.text('用其他应用打开'), findsOneWidget);
    expect(find.text('保存到其他目录'), findsOneWidget);
    expect(find.byIcon(AppIcons.openExternal), findsOneWidget);
  });

  testWidgets('文本预览不显示打开按钮', (tester) async {
    await tester.pumpWidget(wrap(const FilePreview(text: 'hello', size: 5)));
    await tester.pumpAndSettle();

    expect(find.text('hello'), findsOneWidget);
    expect(find.text('用其他应用打开'), findsNothing);
    expect(find.text('保存到其他目录'), findsNothing);
  });
}
