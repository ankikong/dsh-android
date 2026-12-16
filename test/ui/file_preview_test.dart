import 'dart:typed_data';

import 'package:dsh_android/state/files.dart';
import 'package:dsh_android/ui/chat/markdown_view.dart';
import 'package:dsh_android/ui/files/files_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

Widget wrap(
  FilePreview preview, {
  String path = 'artifacts/a.bin',
  String name = 'a.bin',
}) => ProviderScope(
  overrides: [filePreviewProvider.overrideWith((ref, target) async => preview)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: FilePreviewPage(sessionId: 'session-1', path: path, name: name),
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

  testWidgets('Markdown 默认渲染，并可切回源码', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FilePreview(text: '# 标题\n\n正文', size: 10),
        path: 'docs/notes.md',
        name: 'notes.md',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MarkdownView), findsOneWidget);
    expect(find.text('# 标题\n\n正文'), findsNothing);
    expect(find.text('源码'), findsOneWidget);

    await tester.tap(find.text('源码'));
    await tester.pumpAndSettle();

    expect(find.byType(MarkdownView), findsNothing);
    expect(find.text('# 标题\n\n正文'), findsOneWidget);
    expect(find.text('预览'), findsOneWidget);

    await tester.tap(find.text('预览'));
    await tester.pumpAndSettle();

    expect(find.byType(MarkdownView), findsOneWidget);
    expect(find.text('源码'), findsOneWidget);
  });

  testWidgets('非 Markdown 文件仍显示源码且没有切换', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FilePreview(text: '# 标题', size: 4),
        path: 'docs/readme.txt',
        name: 'readme.txt',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('# 标题'), findsOneWidget);
    expect(find.byType(MarkdownView), findsNothing);
    expect(find.text('源码'), findsNothing);
  });

  testWidgets('渲染后的 Markdown 相对链接按文件所在目录解析', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FilePreview(text: '[说明](other.md)', size: 12),
        path: 'docs/notes.md',
        name: 'notes.md',
      ),
    );
    await tester.pumpAndSettle();

    final markdown = tester.widget<GptMarkdown>(find.byType(GptMarkdown));
    markdown.onLinkTap!('other.md', '');
    await tester.pumpAndSettle();

    final paths = tester
        .widgetList<FilePreviewPage>(find.byType(FilePreviewPage))
        .map((page) => page.path);
    expect(paths, contains('docs/other.md'));
  });
}
