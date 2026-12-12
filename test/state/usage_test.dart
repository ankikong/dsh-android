import 'package:dsh_android/state/usage.dart';
import 'package:dsh_android/ui/common/format.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SessionUsage 按值相等，供 select 去重', () {
    const a = SessionUsage(
      uncachedInput: 1,
      output: 2,
      pressureTokens: 3,
      contextWindow: 100,
    );
    const b = SessionUsage(
      uncachedInput: 1,
      output: 2,
      pressureTokens: 3,
      contextWindow: 100,
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const SessionUsage(uncachedInput: 1, output: 2)));
  });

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
    expect(usage.uncachedInput, 100);
    expect(usage.cacheHitRate, closeTo(80 / 185, 1e-9));
    expect(usage.contextTokens, 250);
    expect(usage.contextFraction, 0.25);
    expect(usage.turns, 3);
    expect(formatTokens(250), '250');
    expect(formatTokens(1500), '1.5K');
    expect(formatPercent(0.25), '25%');
    expect(formatDuration(const Duration(seconds: 47)), '47 秒');
    expect(formatDuration(const Duration(seconds: 83)), '1 分 23 秒');
  });

  test('缓存命中率按输入的三个桶算，没有缓存流量就不显示', () {
    const noTraffic = SessionUsage(uncachedInput: 120, output: 8);
    expect(noTraffic.hasCacheActivity, isFalse);
    expect(noTraffic.cacheHitRate, isNull);

    // 只有未缓存输入时命中率是 0（有缓存字段但这次没命中）。
    const miss = SessionUsage(uncachedInput: 120, cacheWrite: 10, output: 8);
    expect(miss.cacheHitRate, 0);

    const hit = SessionUsage(
      uncachedInput: 20,
      cacheRead: 180,
      cacheWrite: 10,
      output: 8,
    );
    expect(hit.input, 210);
    expect(hit.cacheHitRate, closeTo(180 / 210, 1e-9));
    expect(formatPercent(hit.cacheHitRate!), '86%');

    // 分母含缓存读，所以全是缓存读时正好 100%。
    const allCached = SessionUsage(uncachedInput: 0, cacheRead: 990);
    expect(allCached.cacheHitRate, 1);

    expect(const SessionUsage().cacheHitRate, isNull);
  });

  group('打开会话叠 session/control 增量帧', () {
    test('打开时没有 contextPressure，首帧到达后圆环有值', () {
      final live = LiveUsageProjections();
      final base = SessionProjections(10, {'title': '新会话'});

      expect(
        SessionUsage.fromValues(live.valuesOver(base)).contextFraction,
        isNull,
      );

      expect(
        live.applyFrame('contextPressure', {
          'pressureTokens': 300,
          'contextWindow': 1200,
        }, 11),
        isTrue,
      );
      final usage = SessionUsage.fromValues(live.valuesOver(base));
      expect(usage.contextTokens, 300);
      expect(usage.contextFraction, 0.25);
    });

    test('比打开快照旧的帧不生效，新的快照盖过旧帧', () {
      final live = LiveUsageProjections();
      live.applyFrame('contextPressure', {
        'pressureTokens': 100,
        'contextWindow': 1000,
      }, 5);

      final base = SessionProjections(20, {
        'contextPressure': {'pressureTokens': 600, 'contextWindow': 1200},
      });
      final usage = SessionUsage.fromValues(live.valuesOver(base));
      expect(usage.contextFraction, 0.5);
    });

    test('同键只认较新的 seq', () {
      final live = LiveUsageProjections();
      final base = SessionProjections.empty;
      live.applyFrame('contextPressure', {
        'pressureTokens': 250,
        'contextWindow': 1000,
      }, 30);
      expect(
        live.applyFrame('contextPressure', {
          'pressureTokens': 900,
          'contextWindow': 1000,
        }, 29),
        isFalse,
      );
      expect(
        SessionUsage.fromValues(live.valuesOver(base)).contextFraction,
        0.25,
      );
    });

    test('基线先铺四个用量键，非用量键不关心', () {
      final live = LiveUsageProjections();
      live.applyBaseline(
        SessionProjections(40, {
          'title': '会话',
          'contextPressure': {'pressureTokens': 120, 'contextWindow': 1000},
          'sessionStats': {'turns': 2},
        }),
      );
      expect(live.applyFrame('title', '新标题', 41), isFalse);
      final usage = SessionUsage.fromValues(
        live.valuesOver(SessionProjections(40, const {})),
      );
      expect(usage.contextFraction, 0.12);
      expect(usage.turns, 2);
      // 标题等其它键仍由快照决定。
      expect(
        live.valuesOver(SessionProjections(40, {'title': '快照标题'}))['title'],
        '快照标题',
      );
    });

    test('切会话时清空', () {
      final live = LiveUsageProjections();
      live.applyFrame('contextPressure', {
        'pressureTokens': 250,
        'contextWindow': 1000,
      }, 30);
      live.clear();
      expect(
        SessionUsage.fromValues(live.valuesOver(SessionProjections.empty))
            .contextFraction,
        isNull,
      );
    });
  });
}
