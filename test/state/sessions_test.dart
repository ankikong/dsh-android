import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

SessionSummary summary(
  String id, {
  required DateTime updatedAt,
  bool running = false,
  String? origin,
  String? title,
  String? cwd,
  SessionProjections? projections,
  bool blank = false,
}) => SessionSummary(
  sessionId: id,
  updatedAt: updatedAt,
  running: running,
  blank: blank,
  agentAvailable: true,
  origin: origin,
  cwd: cwd,
  projections:
      projections ??
      (title == null
          ? SessionProjections.empty
          : SessionProjections(0, {'title': title})),
);

void main() {
  test('visible 去掉归档/子代理，置顶优先、其余按时间倒序', () {
    final now = DateTime(2026, 12, 8, 1);
    final state = SessionsState(
      all: [
        summary(
          'a',
          updatedAt: now.subtract(const Duration(minutes: 1)),
          title: 'A',
        ),
        summary(
          'b',
          updatedAt: now.subtract(const Duration(minutes: 5)),
          title: 'B',
        ),
        summary(
          'c',
          updatedAt: now.subtract(const Duration(hours: 1)),
          title: 'C',
        ),
        summary('archived', updatedAt: now, title: 'X'),
        summary('sub', updatedAt: now, title: 'S', origin: 'subagent'),
      ],
      archived: {'archived'},
      pinned: {'b'},
    );
    expect(state.visible.map((s) => s.sessionId), ['b', 'a', 'c']);
  });

  test('archivedSessions 按时间倒序', () {
    final now = DateTime(2026, 12, 8, 1);
    final state = SessionsState(
      all: [
        summary('old', updatedAt: now.subtract(const Duration(days: 1))),
        summary('new', updatedAt: now),
      ],
      archived: {'old', 'new'},
    );
    expect(state.archivedSessions.map((s) => s.sessionId), ['new', 'old']);
  });

  test('sessionDirectories 按 cwd 分组、忽略子代理和空 cwd', () {
    final now = DateTime(2026, 12, 8);
    final sessions = [
      summary('a', updatedAt: now, cwd: '/home/me/alpha'),
      summary('b', updatedAt: now, cwd: '/home/me/alpha/'),
      summary('c', updatedAt: now, cwd: '/home/me/beta'),
      summary('sub', updatedAt: now, origin: 'subagent', cwd: '/home/me/alpha'),
      summary('none', updatedAt: now),
    ];
    final dirs = sessionDirectories(sessions);
    expect(dirs.map((d) => (d.path, d.label, d.count)), [
      ('/home/me/alpha', 'alpha', 2),
      ('/home/me/beta', 'beta', 1),
    ]);
    expect(
      sessionsInDirectory(sessions, '/home/me/alpha').map((s) => s.sessionId),
      ['a', 'b', 'sub'],
    );
    expect(sessionsInDirectory(sessions, null).length, 5);
    expect(sessionDirectoryLabel('/home/me/alpha/'), 'alpha');
    expect(normalizeSessionCwd('/'), '/');
  });

  test('目录筛选默认跟随当前会话，显式选择保持不变', () {
    final now = DateTime(2026, 12, 8);
    final sessions = SessionsState(
      all: [
        summary('a', updatedAt: now, cwd: '/home/me/alpha/'),
        summary('b', updatedAt: now, cwd: '/home/me/beta'),
      ],
    );

    // 默认：当前页会话的 cwd（去尾斜杠）；没有当前会话时是全部目录。
    expect(
      resolveSessionDirectoryFilter(
        SessionDirectoryFilter.follow,
        sessions,
        'a',
      ),
      '/home/me/alpha',
    );
    expect(
      resolveSessionDirectoryFilter(
        SessionDirectoryFilter.follow,
        sessions,
        null,
      ),
      isNull,
    );
    expect(
      resolveSessionDirectoryFilter(
        SessionDirectoryFilter.follow,
        sessions,
        'missing',
      ),
      isNull,
    );

    // 手动选目录后固定，不随当前会话切换。
    const beta = SessionDirectoryFilter(
      followSelected: false,
      path: '/home/me/beta',
    );
    expect(resolveSessionDirectoryFilter(beta, sessions, 'a'), '/home/me/beta');
    expect(resolveSessionDirectoryFilter(beta, sessions, 'b'), '/home/me/beta');
  });

  test('session/control 基线更新标题、模式、模型和 blank', () {
    final now = DateTime(2026, 12, 9);
    var state = SessionsState(
      all: [
        summary('a', updatedAt: now, blank: true),
        summary('b', updatedAt: now, blank: true),
      ],
    );
    state = applySessionControl(
      state,
      SessionControlBaseline({
        'a': SessionProjections(4, {
          'title': '修复标题',
          'agentPreset': 'ptc',
          'modelSelection': {
            'next': {
              'provider': 'deepseek-official',
              'model': 'deepseek-flash',
            },
          },
          'sessionListMetadata': {'blank': false},
        }),
        'missing': SessionProjections(2, {'title': '不该出现'}),
      }),
    );

    final a = state.byId('a')!;
    expect(a.title, '修复标题');
    expect(a.blank, isFalse);
    expect(a.projections.agentPreset, 'ptc');
    expect(a.projections.nextModel?.model, 'deepseek-flash');
    expect(state.byId('b')!.title, isNull);
    expect(state.byId('missing'), isNull);
  });

  test('session/control 增量更新标题，并忽略逐 token 投影', () {
    final now = DateTime(2026, 12, 9);
    final state = SessionsState(
      all: [summary('a', updatedAt: now, blank: true)],
    );
    final titled = applySessionControl(
      state,
      const SessionControlProjection('a', 'title', '实时标题', 5),
    );
    expect(titled.byId('a')!.title, '实时标题');
    expect(titled.byId('a')!.blank, isTrue);

    final started = applySessionControl(
      titled,
      const SessionControlProjection('a', 'sessionListMetadata', {
        'blank': false,
        'lastPromptAt': null,
      }, 6),
    );
    expect(started.byId('a')!.blank, isFalse);

    final retitled = applySessionControl(
      started,
      const SessionControlProjection('a', 'title', '另一个标题', 7),
    );
    expect(retitled.byId('a')!.blank, isFalse);

    final ignored = applySessionControl(
      retitled,
      const SessionControlProjection('a', 'contextPressure', {
        'contextWindow': 1000,
      }, 8),
    );
    expect(identical(ignored, retitled), isTrue);
  });

  test('目录刷新不会用较旧的快照盖掉较新的投影', () {
    final now = DateTime(2026, 12, 9);
    final current = SessionsState(
      all: [
        summary(
          'a',
          updatedAt: now,
          projections: SessionProjections(5, {'title': '实时标题'}),
        ),
      ],
    );
    final fresh = mergeSessionDirectory(
      current: current.all,
      fresh: [
        summary(
          'a',
          updatedAt: now,
          projections: SessionProjections(1, {'agentPreset': 'standard'}),
        ),
      ],
    );
    expect(fresh.single.title, '实时标题');
    expect(fresh.single.projections.agentPreset, 'standard');
  });
}
