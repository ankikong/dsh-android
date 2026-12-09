import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/chat/chat_session_scope.dart';
import 'package:dsh_android/ui/chat/markdown_view.dart';
import 'package:dsh_android/ui/files/files_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;

Widget wrap(Widget child, {List<NavigatorObserver> observers = const []}) =>
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        theme: buildLightTheme(),
        navigatorObservers: observers,
        home: Scaffold(body: child),
      ),
    );

void tapLink(WidgetTester tester, String url) {
  tester.widget<GptMarkdown>(find.byType(GptMarkdown)).onLinkTap!(url, '');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('聊天里的文件链接打开预览页', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ChatSessionScope(
          sessionId: 's1',
          baseDir: '/root/work',
          child: MarkdownView(text: '[说明](docs/notes.md)'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tapLink(tester, 'docs/notes.md');
    await tester.pumpAndSettle();

    final page = tester.widget<FilePreviewPage>(find.byType(FilePreviewPage));
    expect(page.sessionId, 's1');
    expect(page.path, '/root/work/docs/notes.md');
    expect(page.name, 'notes.md');
    // 没有连接时预览页要显示可行动的失败，而不是一直转圈（Riverpod 默认
    // 会重试失败的 provider，文件读取必须关掉）。
    expect(find.text('未连接主机，连接后重试。'), findsOneWidget);
  });

  testWidgets('没有会话上下文时不猜文件属于哪个会话', (tester) async {
    await tester.pumpWidget(
      wrap(const MarkdownView(text: '[说明](docs/notes.md)')),
    );
    await tester.pumpAndSettle();

    tapLink(tester, 'docs/notes.md');
    await tester.pumpAndSettle();

    expect(find.byType(FilePreviewPage), findsNothing);
  });

  testWidgets('裸域名先确认再开浏览器', (tester) async {
    await tester.pumpWidget(
      wrap(const MarkdownView(text: '[官网](example.com)')),
    );
    await tester.pumpAndSettle();

    tapLink(tester, 'example.com');
    await tester.pumpAndSettle();

    expect(find.text('在浏览器打开 example.com？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('在浏览器打开 example.com？'), findsNothing);
  });
}
