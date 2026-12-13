import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';
import 'hosts.dart';
import 'session_selection.dart';

/// 会话目录需要的投影。逐 token 的投影（contextPressure、contextBreakdown、
/// inbox 等）不合并进目录，避免流式输出时整棵列表反复重建。
const sessionSummaryProjectionKeys = <String>{
  'title',
  'agentPreset',
  'modelSelection',
  'sessionListMetadata',
  'permissions',
};

/// 合并同一会话的两次投影值。较新的 seq 覆盖旧值，同 seq 时 incoming 优先；
/// 两次快照覆盖的 key 可能不同，所以按 key 取并集而不是整体替换。
SessionProjections mergeSessionProjections(
  SessionProjections base,
  SessionProjections incoming,
) {
  if (incoming.asOfSeq < base.asOfSeq) {
    // 较旧的快照不能覆盖新值，但可能补上本地从未收到过的 key（例如列表里
    // 的 agentPreset）；补缺时仍以 base 为准。
    return SessionProjections(base.asOfSeq, {
      ...incoming.values,
      ...base.values,
    });
  }
  if (incoming.asOfSeq == base.asOfSeq && incoming.values.isEmpty) return base;
  return SessionProjections(incoming.asOfSeq, {
    ...base.values,
    ...incoming.values,
  });
}

List<SessionSummary> replaceSessionSummary(
  List<SessionSummary> list,
  SessionSummary summary,
) {
  final index = list.indexWhere((s) => s.sessionId == summary.sessionId);
  if (index < 0) return list;
  final next = [...list];
  next[index] = summary;
  return next;
}

/// 投影更新后重建 `blank`。`SessionSummary.blank` 是构造时的独立字段
/// （`session/list` 的顶层 `blank`），不会随 `projections` 自动变化；
/// `session/control` 只给 `sessionListMetadata.blank`，必须显式同步。
SessionSummary sessionWithProjections(
  SessionSummary summary,
  SessionProjections projections,
) => summary.copyWith(
  projections: projections,
  blank: projections.blank ?? summary.blank,
);

/// `session/list` 刷新时保留本地较新的投影（例如刚由 `session/control`
/// 更新的标题），较旧的列表快照不能把它们盖回空值。
List<SessionSummary> mergeSessionDirectory({
  required List<SessionSummary> current,
  required List<SessionSummary> fresh,
}) {
  final byId = {for (final session in current) session.sessionId: session};
  return [
    for (final session in fresh)
      if (byId[session.sessionId] case final old?)
        session.copyWith(
          projections: mergeSessionProjections(
            old.projections,
            session.projections,
          ),
          projectionsKind: session.projectionsKind ?? old.projectionsKind,
        )
      else
        session,
  ];
}

/// 把一帧 `session/control` 合并进会话目录。
SessionsState applySessionControl(
  SessionsState value,
  SessionControlUpdate update,
) {
  switch (update) {
    case SessionControlBaseline(:final projections):
      var next = value;
      for (final entry in projections.entries) {
        final old = next.byId(entry.key);
        if (old == null) continue;
        final merged = mergeSessionProjections(old.projections, entry.value);
        if (identical(merged, old.projections)) continue;
        next = next.copyWith(
          all: replaceSessionSummary(
            next.all,
            sessionWithProjections(old, merged),
          ),
        );
      }
      return next;
    case SessionControlProjection(
      :final sessionId,
      :final key,
      value: final projectionValue,
      :final seq,
    ):
      if (!sessionSummaryProjectionKeys.contains(key)) return value;
      final old = value.byId(sessionId);
      if (old == null) return value;
      final merged = old.projections.withValue(key, projectionValue, seq);
      if (identical(merged, old.projections)) return value;
      // 只有 sessionListMetadata 帧能改变 blank；title/model 等帧带来的
      // 旧 sessionListMetadata 不能把已开始会话重置回空白。
      final updated = key == 'sessionListMetadata'
          ? sessionWithProjections(old, merged)
          : old.copyWith(projections: merged);
      return value.copyWith(all: replaceSessionSummary(value.all, updated));
  }
}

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

  /// 侧栏要显示的会话：非归档、非子代理，置顶在前，其余按更新时间倒序。
  ///
  /// 空白会话只在它是当前会话时出现（与 DSH Web 一致），并置顶；这样
  /// 点「新建会话」后切到别的会话，列表里不会一直堆着「新会话」行。
  List<SessionSummary> visibleFor(String? selectedId) {
    final list = [
      for (final s in all)
        if (!s.isSubagent &&
            !archived.contains(s.sessionId) &&
            (!s.blank || s.sessionId == selectedId))
          s,
    ];
    list.sort(_byPinThenTime);
    if (selectedId == null) return list;
    final index = list.indexWhere((s) => s.sessionId == selectedId);
    if (index > 0 && list[index].blank) {
      list.insert(0, list.removeAt(index));
    }
    return list;
  }

  /// 没有选中态时的列表；空白会话全部隐藏。
  List<SessionSummary> get visible => visibleFor(null);

  /// 归档列表；空白会话同样只保留当前选中的那条。
  List<SessionSummary> archivedSessionsFor(String? selectedId) {
    return [
      for (final s in all)
        if (!s.isSubagent &&
            archived.contains(s.sessionId) &&
            (!s.blank || s.sessionId == selectedId))
          s,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  List<SessionSummary> get archivedSessions => archivedSessionsFor(null);

  int _byPinThenTime(SessionSummary a, SessionSummary b) {
    final ap = pinned.contains(a.sessionId);
    final bp = pinned.contains(b.sessionId);
    if (ap != bp) return ap ? -1 : 1;
    return b.updatedAt.compareTo(a.updatedAt);
  }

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

/// 找一个可复用的空白会话，供「新建会话」传给 `session/create` 的
/// `sessionId` 直接复用。
///
/// 与 DSH Web 的 New Session 一致：同工作区（或同 cwd）里还没开始第一轮的
/// 空白会话可以直接接着用，草稿和已选模式都保留，Host 上也不会每点一次
/// 「新建会话」就多一条永远不用的空白会话。
///
/// 没给工作区/cwd 时（Host 默认目录）只挑不属于任何工作区的空白会话；
/// Host 判定目录不一致会返回 `session/conflict`，调用方放弃复用再新建。
SessionSummary? reusableBlank({
  required SessionsState state,
  String? workspaceId,
  String? cwd,
}) {
  Workspace? workspace;
  if (workspaceId != null) {
    for (final item in state.workspaces) {
      if (item.workspaceId == workspaceId) {
        workspace = item;
        break;
      }
    }
    if (workspace == null) return null;
  }
  final target = normalizeSessionCwd(workspace?.path ?? cwd);
  if (workspace != null && target == null) return null;
  final members = workspace?.sessionIds.toSet();
  SessionSummary? best;
  for (final session in state.all) {
    if (!session.blank || session.isSubagent) continue;
    if (state.archived.contains(session.sessionId)) continue;
    if (members != null && !members.contains(session.sessionId)) continue;
    final sessionCwd = normalizeSessionCwd(session.cwd);
    if (target != null) {
      if (sessionCwd != target) continue;
    } else {
      // Host 默认目录：只复用不挂在任何工作区下的空白会话。
      if (sessionCwd == null) continue;
      if (state.workspaces.any(
        (w) => w.sessionIds.contains(session.sessionId),
      )) {
        continue;
      }
    }
    // 有多个空白会话时挑最近活跃的，优先回到刚离开的那条（草稿也最新）。
    if (best == null || session.updatedAt.isAfter(best.updatedAt)) {
      best = session;
    }
  }
  return best;
}

class SessionsController extends AsyncNotifier<SessionsState> {
  @override
  Future<SessionsState> build() async {
    final conn = ref.watch(connectionProvider).value;
    if (conn == null) return SessionsState.empty;
    final client = conn.client;

    final summary = await client.listSessions();
    if (!ref.mounted) return SessionsState.empty;
    _dropMissingSelection(summary);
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
    // 标题、模式、模型和 blank 由 Host 的投影帧推送；不订这个流，侧栏会一直
    // 停在创建时的「新会话」，输入框也拿不到首轮之后写入的模型。
    subs.add(
      client.watchSessionControl().listen(
        (update) {
          if (!ref.mounted) return;
          final before = state.value ?? current;
          final next = applySessionControl(before, update);
          if (identical(next, before)) return;
          current = next;
          state = AsyncData(next);
        },
        onError: (Object _) {
          // 投影是会话目录的补充；流失败不阻断已加载的列表。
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
      _dropMissingSelection(list);
      final value = state.value;
      if (value == null) return;
      state = AsyncData(
        value.copyWith(
          all: mergeSessionDirectory(current: value.all, fresh: list),
        ),
      );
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
          all: replaceSessionSummary(
            value.all,
            old.copyWith(running: running, updatedAt: DateTime.now()),
          ),
        );
      case SessionActivityEvent(:final sessionId, :final updatedAt):
        final old = value.byId(sessionId);
        if (old == null) return null;
        return value.copyWith(
          all: replaceSessionSummary(
            value.all,
            old.copyWith(updatedAt: updatedAt),
          ),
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
    final old = list[i];
    next[i] = summary.copyWith(
      projections: mergeSessionProjections(
        old.projections,
        summary.projections,
      ),
      projectionsKind: summary.projectionsKind ?? old.projectionsKind,
    );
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
      _dropMissingSelection(list);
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
    final value = state.value;
    final blank = value == null
        ? null
        : reusableBlank(state: value, workspaceId: workspaceId, cwd: cwd);
    SessionCreated created;
    try {
      created = await conn.client.createSession(
        workspaceId: workspaceId,
        cwd: cwd,
        sessionId: blank?.sessionId,
      );
    } on DshRemoteException catch (e) {
      if (blank == null || e.code != 'session/conflict') rethrow;
      // 复用的空白会话目录和本次请求不一致（例如 Host 默认目录变了）：
      // 放弃复用，按普通新建重试一次。冲突发生在建会话之前，不会重复。
      created = await conn.client.createSession(
        workspaceId: workspaceId,
        cwd: cwd,
      );
    }
    await refresh();
    return created;
  }

  /// 在空白会话上切换 Agent 预设（模式）。会话第一轮开始后 Host 会以
  /// `agent-preset/locked` 拒绝，调用方要把错误展示给用户。
  Future<String> selectAgentPreset(String sessionId, String preset) async {
    final conn = ref.read(connectionProvider).value;
    if (conn == null) throw StateError('未连接主机');
    final committed = await conn.client.selectAgentPreset(sessionId, preset);
    final value = state.value;
    final old = value?.byId(sessionId);
    if (value != null && old != null) {
      final projections = old.projections.withValue(
        'agentPreset',
        committed,
        old.projections.asOfSeq,
      );
      state = AsyncData(
        value.copyWith(
          all: replaceSessionSummary(
            value.all,
            old.copyWith(projections: projections),
          ),
        ),
      );
    }
    return committed;
  }

  /// 目录刷新后确认恢复出来的会话还在 Host 上；删掉的会话不能继续占着选择。
  void _dropMissingSelection(List<SessionSummary> sessions) {
    ref
        .read(selectedSessionProvider.notifier)
        .dropIfMissing(sessions.map((session) => session.sessionId));
  }
}

final sessionsProvider =
    AsyncNotifierProvider<SessionsController, SessionsState>(
      SessionsController.new,
    );

/// 当前打开的会话 id；null = 显示空状态/欢迎。
///
/// 选择按主机存进普通偏好：返回桌面或进程被杀后重开，仍回到上次打开的会话；
/// 换主机时不会沿用别的主机的 id。
class SelectedSessionController extends Notifier<String?> {
  @override
  String? build() {
    // 只跟主机 id：改名、最近使用时间变化不应该重置选择。
    final hostId = ref.watch(activeHostProvider.select((host) => host?.id));
    if (hostId == null) return null;
    final saved = ref.read(sessionSelectionStoreProvider).read();
    if (saved == null || saved.hostId != hostId) return null;
    return saved.sessionId;
  }

  void select(String id) {
    state = id;
    _persist(id);
  }

  void clear() {
    if (state == null) return;
    state = null;
    _persist(null);
  }

  /// 会话已不在 Host 的目录里（例如在别的客户端删掉了）：清掉悬空的选择。
  void dropIfMissing(Iterable<String> sessionIds) {
    final current = state;
    if (current == null) return;
    for (final id in sessionIds) {
      if (id == current) return;
    }
    clear();
  }

  void _persist(String? sessionId) {
    final hostId = ref.read(activeHostProvider)?.id;
    if (hostId == null) return;
    unawaited(
      ref
          .read(sessionSelectionStoreProvider)
          .write(SessionSelection(hostId: hostId, sessionId: sessionId)),
    );
  }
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

/// 侧栏目录筛选偏好。
///
/// 默认 [followSelected]：筛选值取当前打开会话的 cwd，所以从聊天页打开侧栏
/// 时只看到同目录的会话。用户手动选目录或「全部目录」后固定为显式选择；
/// 选「跟随当前会话」或切换主机恢复默认。
class SessionDirectoryFilter {
  const SessionDirectoryFilter({this.followSelected = true, this.path});

  static const follow = SessionDirectoryFilter();

  final bool followSelected;

  /// 显式选择的目录；仅在 [followSelected] 为 false 时生效，null = 全部目录。
  final String? path;

  @override
  bool operator ==(Object other) =>
      other is SessionDirectoryFilter &&
      other.followSelected == followSelected &&
      other.path == path;

  @override
  int get hashCode => Object.hash(followSelected, path);
}

/// 把偏好解析成实际生效的目录筛选（null = 全部目录）。
String? resolveSessionDirectoryFilter(
  SessionDirectoryFilter preference,
  SessionsState sessions,
  String? selectedSessionId,
) {
  if (!preference.followSelected) return preference.path;
  if (selectedSessionId == null) return null;
  return normalizeSessionCwd(sessions.byId(selectedSessionId)?.cwd);
}

class SessionDirectoryFilterController
    extends Notifier<SessionDirectoryFilter> {
  @override
  SessionDirectoryFilter build() => SessionDirectoryFilter.follow;

  /// 固定到某个目录；[directory] 为 null 表示「全部目录」。
  void select(String? directory) => state = SessionDirectoryFilter(
    followSelected: false,
    path: normalizeSessionCwd(directory),
  );

  /// 恢复默认：跟随当前会话的 cwd。
  void followCurrent() => state = SessionDirectoryFilter.follow;

  void clear() => followCurrent();
}

final sessionDirectoryFilterProvider =
    NotifierProvider<SessionDirectoryFilterController, SessionDirectoryFilter>(
      SessionDirectoryFilterController.new,
    );

/// 侧栏实际应用的目录筛选：默认跟随 [selectedSessionProvider] 的 cwd。
final activeSessionDirectoryFilterProvider = Provider<String?>((ref) {
  final preference = ref.watch(sessionDirectoryFilterProvider);
  final selectedId = ref.watch(selectedSessionProvider);
  final sessions = ref.watch(sessionsProvider).value ?? SessionsState.empty;
  return resolveSessionDirectoryFilter(preference, sessions, selectedId);
});
