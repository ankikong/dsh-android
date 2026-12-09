import 'dart:typed_data';

import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/chat/chat_session_scope.dart';
import 'package:dsh_android/ui/chat/markdown_image.dart';
import 'package:dsh_android/ui/chat/markdown_view.dart';
import 'package:dsh_android/ui/files/files_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;

Widget wrap(Widget child) => ProviderScope(
  overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('图片链接分类', () {
    test('网络图片', () {
      final source = classifyMarkdownImage('https://example.com/a.png');
      expect(source, isA<MarkdownNetworkImage>());
      expect(
        (source as MarkdownNetworkImage).uri,
        Uri.parse('https://example.com/a.png'),
      );
      expect(
        classifyMarkdownImage('<http://example.com/a.png>'),
        isA<MarkdownNetworkImage>(),
      );
    });

    test('data 图片只认 image/', () {
      expect(
        classifyMarkdownImage('data:image/png;base64,AAAA'),
        isA<MarkdownDataImage>(),
      );
      expect(
        classifyMarkdownImage('data:text/plain,hello'),
        isA<MarkdownUnsupportedImage>(),
      );
    });

    test('工作区图片解析相对路径', () {
      final source = classifyMarkdownImage(
        'charts/a.png',
        baseDir: '/root/work',
      );
      expect(source, isA<MarkdownWorkspaceImage>());
      expect(
        (source as MarkdownWorkspaceImage).path,
        '/root/work/charts/a.png',
      );
      expect(
        (classifyMarkdownImage(
          'file:///root/a.png',
        ) as MarkdownWorkspaceImage).path,
        '/root/a.png',
      );
      expect(
        (classifyMarkdownImage('C:/A/a.png') as MarkdownWorkspaceImage).path,
        'C:/A/a.png',
      );
    });

    test('未知 scheme 不加载', () {
      for (final url in [
        '#图片',
        'javascript:alert(1)',
        'intent://image',
        '//example.com/a.png',
      ]) {
        expect(
          classifyMarkdownImage(url),
          isA<MarkdownUnsupportedImage>(),
          reason: url,
        );
      }
    });
  });

  test('data URL 解码', () {
    final bytes = cachedDataImage('data:image/png;base64,$_onePixelPng');
    expect(bytes, isNotNull);
    expect(bytes, isA<Uint8List>());
    expect(bytes!.length, greaterThan(8));
    expect(cachedDataImage('data:image/png;base64,!!!'), isNull);
    expect(cachedDataImage('data:text/plain,hello'), isNull);
  });

  testWidgets('Markdown 图片只显示入口，点击才进预览页', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MarkdownView(
          text: '看图：\n\n![一像素](data:image/png;base64,$_onePixelPng)',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('内嵌图片'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.tap(find.text('内嵌图片'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ImagePreviewPage), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('工作区图片点击后进文件预览页', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ChatSessionScope(
          sessionId: 's1',
          baseDir: '/root/work',
          child: MarkdownView(text: '![图](notes.png)'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('notes.png'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.byType(FilePreviewPage), findsNothing);

    await tester.ensureVisible(find.text('notes.png'));
    await tester.tap(find.text('notes.png'));
    await tester.pumpAndSettle();
    expect(find.byType(FilePreviewPage), findsOneWidget);
  });

  testWidgets('网络图片也只显示入口', (tester) async {
    await tester.pumpWidget(
      wrap(const MarkdownView(text: '![图](https://example.com/a.png)')),
    );
    await tester.pump();
    expect(find.text('a.png'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
