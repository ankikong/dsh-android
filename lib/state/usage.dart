import 'package:dsh_client/dsh_client.dart';

/// 用量投影的四个键：圆环读 `contextPressure`，用量弹层再读其余三个。
const sessionUsageProjectionKeys = <String>{
  'tokenUsage',
  'contextPressure',
  'contextBreakdown',
  'sessionStats',
};

/// 打开中的会话自己叠的用量投影。
///
/// `watch()` 只在订阅时给一次完整投影，之后 Host 只通过 `session/control`
/// 推增量帧；不叠这些帧，圆环就停在打开那一刻，新会话（打开时还没有
/// `contextPressure`）则一直不出现。帧只在比打开快照的 `asOfSeq` 新时才生效，
/// 重连基线不会把更新的值盖回去。
class LiveUsageProjections {
  final _frames = <String, ({Object? value, int seq})>{};

  void clear() => _frames.clear();

  /// 重连基线：只收用量键；基线可能比打开会话的快照旧，读取时再按 seq 过滤。
  void applyBaseline(SessionProjections baseline) {
    for (final entry in baseline.values.entries) {
      if (!sessionUsageProjectionKeys.contains(entry.key)) continue;
      final old = _frames[entry.key];
      if (old != null && old.seq > baseline.asOfSeq) continue;
      _frames[entry.key] = (value: entry.value, seq: baseline.asOfSeq);
    }
  }

  /// 叠一帧增量；返回它是否改变了用量（非用量键、旧 seq 都返回 false）。
  bool applyFrame(String key, Object? value, int seq) {
    if (!sessionUsageProjectionKeys.contains(key)) return false;
    final old = _frames[key];
    if (old != null && seq < old.seq) return false;
    _frames[key] = (value: value, seq: seq);
    return true;
  }

  /// 打开会话快照 + 更新帧合成后的投影值，交给 [SessionUsage.fromValues]。
  Map<String, Object?> valuesOver(SessionProjections base) {
    final values = <String, Object?>{...base.values};
    for (final entry in _frames.entries) {
      if (entry.value.seq < base.asOfSeq) continue;
      values[entry.key] = entry.value.value;
    }
    return values;
  }
}

/// Token use and context pressure from DSH session projections.
class SessionUsage {
  const SessionUsage({
    this.uncachedInput = 0,
    this.output = 0,
    this.cacheRead = 0,
    this.cacheWrite = 0,
    this.pressureTokens,
    this.projectedTokens,
    this.contextWindow,
    this.systemTokens,
    this.toolsTokens,
    this.messageTokens,
    this.turns,
    this.llmMs,
    this.toolMs,
  });

  factory SessionUsage.fromValues(Map<String, Object?> values) {
    Map<String, Object?> map(String key) {
      final value = values[key];
      return value is Map<String, Object?> ? value : const {};
    }

    int? number(Map<String, Object?> source, String key) {
      final value = source[key];
      return value is num ? value.toInt() : null;
    }

    final tokens = map('tokenUsage');
    final pressure = map('contextPressure');
    final breakdown = map('contextBreakdown');
    final stats = map('sessionStats');
    return SessionUsage(
      uncachedInput: number(tokens, 'uncachedInputTokens') ?? 0,
      output: number(tokens, 'outputTokens') ?? 0,
      cacheRead: number(tokens, 'cacheReadTokens') ?? 0,
      cacheWrite: number(tokens, 'cacheWriteTokens') ?? 0,
      pressureTokens: number(pressure, 'pressureTokens'),
      projectedTokens: number(pressure, 'projectedTokens'),
      contextWindow: number(pressure, 'contextWindow'),
      systemTokens: number(breakdown, 'systemTokens'),
      toolsTokens: number(breakdown, 'toolsTokens'),
      messageTokens: number(breakdown, 'messageTokens'),
      turns: number(stats, 'turns'),
      llmMs: number(stats, 'llmMs'),
      toolMs: number(stats, 'toolMs'),
    );
  }

  static const empty = SessionUsage();

  final int uncachedInput;
  final int output;
  final int cacheRead;
  final int cacheWrite;
  final int? pressureTokens;
  final int? projectedTokens;
  final int? contextWindow;
  final int? systemTokens;
  final int? toolsTokens;
  final int? messageTokens;
  final int? turns;
  final int? llmMs;
  final int? toolMs;

  int get input => uncachedInput + cacheRead + cacheWrite;
  int get total => input + output;

  /// Host 报过缓存读写。全 0 时既可能是没有缓存流量，也可能是 provider 不报
  /// 缓存字段，两种情况下算命中率都没有意义。
  bool get hasCacheActivity => cacheRead > 0 || cacheWrite > 0;

  /// 缓存命中率：缓存读 ÷ 输入（未缓存 + 缓存读 + 缓存写）。
  ///
  /// 与 DSH Web 统计页的 `cacheHit` 同式；分母包含缓存读，所以结果天然在
  /// (0, 1]。
  double? get cacheHitRate {
    if (!hasCacheActivity || input <= 0) return null;
    return cacheRead / input;
  }

  int? get contextTokens => projectedTokens ?? pressureTokens;

  double? get contextFraction {
    final window = contextWindow;
    final tokens = contextTokens;
    if (window == null || window <= 0 || tokens == null) return null;
    return (tokens / window).clamp(0.0, 1.0);
  }

  bool get hasTokens => input > 0 || output > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SessionUsage &&
          other.uncachedInput == uncachedInput &&
          other.output == output &&
          other.cacheRead == cacheRead &&
          other.cacheWrite == cacheWrite &&
          other.pressureTokens == pressureTokens &&
          other.projectedTokens == projectedTokens &&
          other.contextWindow == contextWindow &&
          other.systemTokens == systemTokens &&
          other.toolsTokens == toolsTokens &&
          other.messageTokens == messageTokens &&
          other.turns == turns &&
          other.llmMs == llmMs &&
          other.toolMs == toolMs;

  @override
  int get hashCode => Object.hash(
    uncachedInput,
    output,
    cacheRead,
    cacheWrite,
    pressureTokens,
    projectedTokens,
    contextWindow,
    systemTokens,
    toolsTokens,
    messageTokens,
    turns,
    llmMs,
    toolMs,
  );
}
