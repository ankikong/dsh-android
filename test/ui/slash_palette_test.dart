import 'package:dsh_android/state/commands.dart';
import 'package:dsh_android/ui/chat/slash_palette.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('指令面板显示名称/说明，点击回调', (tester) async {
    SlashCommandInfo? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: SlashPalette(
            commands: builtinSlashCommands,
            token: 'c',
            onPick: (c) => picked = c,
          ),
        ),
      ),
    );
    expect(find.textContaining('压缩'), findsWidgets);
    expect(find.textContaining('/compact'), findsOneWidget);
    expect(find.text('压缩以上对话内容，腾出上下文'), findsOneWidget);
    await tester.tap(find.textContaining('/compact'));
    expect(picked?.name, 'compact');
  });
}
