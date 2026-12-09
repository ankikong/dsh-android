import 'package:dsh_android/state/agent_presets.dart';
import 'package:dsh_android/ui/chat/agent_preset_chip.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _presets = [
  AgentPresetInfo(id: 'standard', isDefault: true),
  AgentPresetInfo(id: 'ptc'),
  AgentPresetInfo(id: 'minimal'),
];

Widget _wrap({required bool locked, String? presetId = 'ptc'}) => ProviderScope(
  overrides: [agentPresetProvider.overrideWith((ref) async => _presets)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: Scaffold(
      body: Center(
        child: AgentPresetChip(
          sessionId: 's1',
          presetId: presetId,
          locked: locked,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('模式胶囊显示中文模式名并可打开选择弹层', (tester) async {
    await tester.pumpWidget(_wrap(locked: false));
    await tester.pumpAndSettle();
    expect(find.text('PTC 模式'), findsOneWidget);

    await tester.tap(find.text('PTC 模式'));
    await tester.pumpAndSettle();
    expect(find.text('选择模式'), findsOneWidget);
    expect(find.text('开始前可切换'), findsOneWidget);
    expect(find.text('标准模式'), findsOneWidget);
    expect(find.text('极简模式'), findsOneWidget);
    expect(find.textContaining('批量调用工具'), findsOneWidget);
  });

  testWidgets('已开始的会话打开弹层只解释原因，不提供可选行', (tester) async {
    await tester.pumpWidget(_wrap(locked: true));
    await tester.pumpAndSettle();
    expect(find.text('PTC 模式'), findsOneWidget);

    await tester.tap(find.text('PTC 模式'));
    await tester.pumpAndSettle();
    expect(find.text('选择模式'), findsOneWidget);
    expect(find.text('已固定'), findsOneWidget);
    expect(find.textContaining('这个会话已经开始'), findsOneWidget);

    await tester.tap(find.text('标准模式'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('选择模式'), findsOneWidget);
  });
}
