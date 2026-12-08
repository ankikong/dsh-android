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
}) => SessionSummary(
  sessionId: id,
  updatedAt: updatedAt,
  running: running,
  blank: false,
  agentAvailable: true,
  origin: origin,
  cwd: cwd,
  projections: title == null
      ? SessionProjections.empty
      : SessionProjections(0, {'title': title}),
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
}
