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

  int? get contextTokens => projectedTokens ?? pressureTokens;

  double? get contextFraction {
    final window = contextWindow;
    final tokens = contextTokens;
    if (window == null || window <= 0 || tokens == null) return null;
    return (tokens / window).clamp(0.0, 1.0);
  }

  bool get hasTokens => input > 0 || output > 0;
}
