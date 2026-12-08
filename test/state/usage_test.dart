import 'package:dsh_android/state/usage.dart';
import 'package:dsh_android/ui/common/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('从 projections 读取上下文与 token 总量', () {
    final usage = SessionUsage.fromValues({
      'tokenUsage': {
        'uncachedInputTokens': 100,
        'outputTokens': 20,
        'cacheReadTokens': 80,
        'cacheWriteTokens': 5,
      },
      'contextPressure': {
        'pressureTokens': 200,
        'projectedTokens': 250,
        'contextWindow': 1000,
      },
      'contextBreakdown': {
        'systemTokens': 10,
        'toolsTokens': 20,
        'messageTokens': 220,
      },
      'sessionStats': {'turns': 3, 'llmMs': 1200, 'toolMs': 300},
    });
    expect(usage.input, 185);
    expect(usage.total, 205);
    expect(usage.contextTokens, 250);
    expect(usage.contextFraction, 0.25);
    expect(usage.turns, 3);
    expect(formatTokens(250), '250');
    expect(formatTokens(1500), '1.5K');
    expect(formatPercent(0.25), '25%');
    expect(formatDuration(const Duration(seconds: 47)), '47 秒');
    expect(formatDuration(const Duration(seconds: 83)), '1 分 23 秒');
  });
}
