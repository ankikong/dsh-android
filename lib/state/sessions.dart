import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

/// 会话目录 + 归档/置顶集合 + 工作区。只保留顶层会话（子代理折叠）。
class SessionsState {
  const SessionsState({
    this.all = const [],
    this.archived = const {},
    this.pinned = const {},
    this.workspaces = const [],
    this.loading = false,
    this.error,
  });

  static const empty = SessionsState();

  final List<SessionSummary> all;
  final Set<String> archived;
  final Set<String> pinned;
  final List<Workspace> workspaces;
  final bool loading;
  final Object? error;

  /// 侧栏默认显示的会话：非归档、非子代理，置顶在前，其余按更新时间倒序。
  List<SessionSummary> get visible {
    final list = [
      for (final s in all)
        if (!s.isSubagent && !archived.contains(s.sessionId)) s,
    ];
    list.sort((a, b) {
      final ap = pinned.contains(a.sessionId);
      final bp = pinned.contains(b.sessionId);
      if (ap != bp) return ap ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  List<SessionSummary> get archivedSessions => [
    for (final s in all)
      if (!s.isSubagent && archived.contains(s.sessionId)) s,
  ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  SessionSummary? byId(String id) {
    for (final s in all) {
      if (s.sessionId == id) return s;
    }
    return null;
  }

  SessionsState copyWith({
    List<SessionSummary>? all,
    Set<String>? archived,
    Set<String>? pinned,
    List<Workspace>? workspaces,
    bool? loading,
    Object? error,
    bool clearError = false,
  }) => SessionsState(
    all: all ?? this.all,
    archived: archived ?? this.archived,
    pinned: pinned ?? this.pinned,
    workspaces: workspaces ?? this.workspaces,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );
}

class SessionsController extends AsyncNotifier<SessionsState> {
  @override
  Future<SessionsState> build() async {
    final conn = ref.watch(connectionProvider).value;
    if (conn == null) return SessionsState.empty;
    final client = conn.client;

    final summary = await client.listSessions();
    if (!ref.mounted) return SessionsState.empty;
    var current = SessionsState(all: summary);

    final subs = <StreamSubscription<Object?>>[];
    subs.add(
      client.hostEvents.listen((event) {
        if (!ref.mounted) return;
        final next = _applyHostEvent(state.value ?? current, event);
        if (next != null) {
          current = next;
          state = AsyncData(next);
        }
      }),
    );
    subs.add(
      client.watchWorkspaces().listen(
        (update) {
          if (!ref.mounted) return;
          final next = _applyWorkspace(state.value ?? current, update);
          if (next != null) {
            current = next;
            state = AsyncData(next);
          }
        },
        onError: (Object _) {
          // 工作区是辅助信息；失败不阻断会话列表。归档集合保持空。
        },
      ),
    );
    // 重连后 Host 可能已经有了新会话：重新拉一次目录（watch 流自身不会补目录）。
    subs.add(
      client.mux.generations.listen((_) {
        if (!ref.mounted) return;
        unawaited(_refresh(client));
      }),
    );
    ref.onDispose(() {
      for (final sub in subs) {
        unawaited(sub.cancel());
      }
    });
    return current;
  }

  Future<void> _refresh(DshClient client) async {
    try {
      final list = await client.listSessions();
      if (!ref.mounted) return;
      final value = state.value;
      if (value == null) return;
      state = AsyncData(value.copyWith(all: list));
    } catch (_) {
      // 保留旧目录；下一次事件或手动刷新再试。
    }
  }

  SessionsState? _applyHostEvent(SessionsState value, HostEvent event) {
    switch (event) {
      case SessionAddedEvent(:final summary):
        return value.copyWith(all: _upsert(value.all, summary));
      case SessionRemovedEvent(:final sessionId):
        return value.copyWith(
          all: [
            for (final s in value.all)
              if (s.sessionId != sessionId) s,
          ],
        );
      case SessionStatusEvent(:final sessionId, :final running):
        final old = value.byId(sessionId);
        if (old == null) return null;
        return value.copyWith(
          all: _replace(
            value.all,
            old.copyWith(running: running, updatedAt: DateTime.now()),
          ),
        );
      case SessionActivityEvent(:final sessionId, :final updatedAt):
        final old = value.byId(sessionId);
        if (old == null) return null;
        return value.copyWith(
          all: _replace(value.all, old.copyWith(updatedAt: updatedAt)),
        );
      default:
        return null;
    }
  }

  SessionsState? _applyWorkspace(SessionsState value, WorkspaceUpdate update) {
    switch (update) {
      case WorkspaceBaseline(
        :final workspaces,
        :final archivedSessionIds,
        :final pinnedSessionIds,
      ):
        return value.copyWith(
          workspaces: workspaces,
          archived: archivedSessionIds.toSet(),
          pinned: pinnedSessionIds.toSet(),
        );
      case WorkspaceArchivedUpdate(:final archivedSessionIds):
        return value.copyWith(archived: archivedSessionIds.toSet());
      case WorkspacePinnedUpdate(:final pinnedSessionIds):
        return value.copyWith(pinned: pinnedSessionIds.toSet());
      case WorkspaceUpsert(:final workspace):
        final list = [...value.workspaces];
        final i = list.indexWhere(
          (w) => w.workspaceId == workspace.workspaceId,
        );
        if (i >= 0) {
          list[i] = workspace;
        } else {
          list.add(workspace);
        }
        return value.copyWith(workspaces: list);
      case WorkspaceRemoved(:final workspaceId):
        return value.copyWith(
          workspaces: [
            for (final w in value.workspaces)
              if (w.workspaceId != workspaceId) w,
          ],
        );
      case WorkspaceOrder() || UnknownWorkspaceUpdate():
        return null;
    }
  }

  List<SessionSummary> _upsert(
    List<SessionSummary> list,
    SessionSummary summary,
  ) {
    final i = list.indexWhere((s) => s.sessionId == summary.sessionId);
    if (i < 0) return [summary, ...list];
    final next = [...list];
    next[i] = summary;
    return next;
  }

  List<SessionSummary> _replace(
    List<SessionSummary> list,
    SessionSummary summary,
  ) {
    final i = list.indexWhere((s) => s.sessionId == summary.sessionId);
    if (i < 0) return list;
    final next = [...list];
    next[i] = summary;
    return next;
  }

  Future<void> refresh() async {
    final conn = state.value == null
        ? null
        : ref.read(connectionProvider).value;
    if (conn == null) return;
    state = AsyncData(
      (state.value ?? SessionsState.empty).copyWith(
        loading: true,
        clearError: true,
      ),
    );
    try {
      final list = await conn.client.listSessions();
      if (!ref.mounted) return;
      state = AsyncData(
        (state.value ?? SessionsState.empty).copyWith(
          all: list,
          loading: false,
          clearError: true,
        ),
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(
        (state.value ?? SessionsState.empty).copyWith(loading: false, error: e),
      );
    }
  }

  Future<void> rename(String sessionId, String title) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    await conn.client.renameSession(sessionId, title);
    await refresh();
  }

  Future<void> archive(String sessionId) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final archived = await conn.client.archiveSession(sessionId);
    final value = state.value;
    if (value != null) {
      state = AsyncData(value.copyWith(archived: archived.toSet()));
    }
  }

  Future<void> unarchive(String sessionId) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final archived = await conn.client.unarchiveSession(sessionId);
    final value = state.value;
    if (value != null) {
      state = AsyncData(value.copyWith(archived: archived.toSet()));
    }
  }

  Future<bool> canDelete() async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) return false;
    try {
      return await conn.client.supportsSessionDeletion();
    } catch (_) {
      return false;
    }
  }

  Future<void> deletePermanently(String sessionId) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    await conn.client.deleteSessionPermanently(sessionId);
    final value = state.value;
    if (value != null) {
      state = AsyncData(
        value.copyWith(
          all: [
            for (final s in value.all)
              if (s.sessionId != sessionId) s,
          ],
          archived: {...value.archived}..remove(sessionId),
          pinned: {...value.pinned}..remove(sessionId),
        ),
      );
    }
  }

  Future<({Workspace workspace, bool created})> createWorkspace(
    String path,
  ) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final result = await conn.client.createWorkspace(path);
    final value = state.value;
    if (value != null) {
      final list = [...value.workspaces];
      final i = list.indexWhere(
        (w) => w.workspaceId == result.workspace.workspaceId,
      );
      if (i >= 0) {
        list[i] = result.workspace;
      } else {
        list.add(result.workspace);
      }
      state = AsyncData(value.copyWith(workspaces: list));
    }
    return result;
  }

  Future<void> renameWorkspace(String id, String title) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final workspace = await conn.client.renameWorkspace(id, title);
    final value = state.value;
    if (value != null) {
      state = AsyncData(
        value.copyWith(
          workspaces: [
            for (final w in value.workspaces)
              if (w.workspaceId == id) workspace else w,
          ],
        ),
      );
    }
  }

  Future<void> deleteWorkspace(String id) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    await conn.client.deleteWorkspace(id);
    final value = state.value;
    if (value != null) {
      state = AsyncData(
        value.copyWith(
          workspaces: [
            for (final w in value.workspaces)
              if (w.workspaceId != id) w,
          ],
        ),
      );
    }
  }

  Future<SessionCreated> create({String? workspaceId, String? cwd}) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final created = await conn.client.createSession(
      workspaceId: workspaceId,
      cwd: cwd,
    );
    await refresh();
    return created;
  }
}

final sessionsProvider =
    AsyncNotifierProvider<SessionsController, SessionsState>(
      SessionsController.new,
    );

/// 当前打开的会话 id；null = 显示空状态/欢迎。
class SelectedSessionController extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String id) => state = id;

  void clear() => state = null;
}

final selectedSessionProvider =
    NotifierProvider<SelectedSessionController, String?>(
      SelectedSessionController.new,
    );

/// One directory shown in the sidebar's 目录 filter.
class SessionDirectory {
  const SessionDirectory({
    required this.path,
    required this.label,
    required this.count,
  });

  final String path;
  final String label;
  final int count;
}

/// Normalize a cwd for grouping/filtering: no trailing separators; null when
/// the Host gave no cwd.
String? normalizeSessionCwd(String? cwd) {
  if (cwd == null) return null;
  final trimmed = cwd.trim().replaceAll(RegExp(r'[/\\]+$'), '');
  if (trimmed.isEmpty) return cwd.trim().isEmpty ? null : '/';
  return trimmed;
}

/// Last path segment (`/home/me/project` → `project`).
String sessionDirectoryLabel(String path) {
  final normalized = normalizeSessionCwd(path);
  if (normalized == null || normalized == '/') return '/';
  final cut = normalized.lastIndexOf(RegExp(r'[/\\]'));
  return normalized.substring(cut + 1);
}

/// Distinct cwds of top-level sessions, newest/most used first.
List<SessionDirectory> sessionDirectories(List<SessionSummary> sessions) {
  final counts = <String, int>{};
  for (final session in sessions) {
    if (session.isSubagent) continue;
    final cwd = normalizeSessionCwd(session.cwd);
    if (cwd == null) continue;
    counts[cwd] = (counts[cwd] ?? 0) + 1;
  }
  final directories = [
    for (final entry in counts.entries)
      SessionDirectory(
        path: entry.key,
        label: sessionDirectoryLabel(entry.key),
        count: entry.value,
      ),
  ];
  directories.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.label.compareTo(b.label);
  });
  return directories;
}

List<SessionSummary> sessionsInDirectory(
  List<SessionSummary> sessions,
  String? directory,
) {
  if (directory == null) return sessions;
  return [
    for (final session in sessions)
      if (normalizeSessionCwd(session.cwd) == directory) session,
  ];
}

class SessionDirectoryFilterController extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? directory) => state = directory;

  void clear() => state = null;
}

final sessionDirectoryFilterProvider =
    NotifierProvider<SessionDirectoryFilterController, String?>(
      SessionDirectoryFilterController.new,
    );
