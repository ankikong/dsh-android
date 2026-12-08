import 'dart:typed_data';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

class WorkspaceFilesState {
  const WorkspaceFilesState({
    this.path = '',
    this.entries = const [],
    this.loading = true,
    this.error,
    this.truncated = false,
  });

  final String path;
  final List<DshWorkspaceEntry> entries;
  final bool loading;
  final Object? error;
  final bool truncated;
}

/// 会话工作区文件浏览。路径是相对工作区根的 POSIX 路径，'' = 根。
class WorkspaceFilesController extends Notifier<WorkspaceFilesState> {
  WorkspaceFilesController(this.sessionId);

  final String sessionId;
  bool _started = false;

  @override
  WorkspaceFilesState build() {
    final conn = ref.watch(connectionProvider).value;
    if (conn == null) {
      return const WorkspaceFilesState(loading: false, error: '未连接主机');
    }
    if (!_started) {
      _started = true;
      Future<void>.microtask(() => load(''));
    }
    return const WorkspaceFilesState();
  }

  DshClient? get _client => ref.read(connectionProvider).value?.client;

  Future<void> load(String path) async {
    final client = _client;
    if (client == null) return;
    state = WorkspaceFilesState(path: path);
    try {
      final listing = await client.listWorkspace(sessionId, path);
      if (!ref.mounted) return;
      state = WorkspaceFilesState(
        path: path,
        entries: listing.entries,
        loading: false,
        truncated: listing.truncated,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = WorkspaceFilesState(
        path: path,
        loading: false,
        error: _friendly(e),
      );
    }
  }

  Future<void> refresh() => load(state.path);

  Future<void> openDirectory(String name) => load(joinPath(state.path, name));

  Future<void> up() {
    final path = state.path;
    if (path.isEmpty) return Future.value();
    final i = path.lastIndexOf('/');
    return load(i < 0 ? '' : path.substring(0, i));
  }

  String _friendly(Object e) {
    if (e is DshRemoteException) {
      return switch (e.code) {
        'workspace-file/not-found' => '目录不存在或已被移动。',
        'workspace-file/not-allowed' => '主机不允许访问这个目录。',
        'workspace-file/unsupported' => '主机不支持文件浏览。',
        _ => '读取目录失败：${e.message}',
      };
    }
    return '读取目录失败：$e';
  }
}

String joinPath(String base, String name) =>
    base.isEmpty ? name : '$base/$name';

final workspaceFilesProvider = NotifierProvider.autoDispose
    .family<WorkspaceFilesController, WorkspaceFilesState, String>(
      WorkspaceFilesController.new,
    );

class FilePreview {
  const FilePreview({this.text, this.bytes, this.mediaType, this.note});

  final String? text;
  final Uint8List? bytes;
  final String? mediaType;
  final String? note;
}

typedef FileTarget = ({String sessionId, String path});

final filePreviewProvider = FutureProvider.autoDispose
    .family<FilePreview, FileTarget>((ref, target) async {
      final conn = ref.watch(connectionProvider).value;
      if (conn == null) throw StateError('未连接主机');
      final client = conn.client;
      final ext = _ext(target.path);
      if (_imageMediaTypes.containsKey(ext)) {
        final bytes = await client.readWorkspaceWindow(
          target.sessionId,
          target.path,
          length: 2 * 1024 * 1024,
        );
        return FilePreview(bytes: bytes.data, mediaType: _imageMediaTypes[ext]);
      }
      try {
        final text = await client.readWorkspaceText(
          target.sessionId,
          target.path,
          limit: 800,
        );
        return FilePreview(
          text: text.text,
          note: text.eof ? null : '仅显示前 ${text.lines} 行（文件还有更多内容）。',
        );
      } on DshRemoteException catch (e) {
        if (e.code != 'workspace-file/not-text' &&
            e.code != 'workspace-file/too-large') {
          rethrow;
        }
        final bytes = await client.readWorkspaceWindow(
          target.sessionId,
          target.path,
          length: 2 * 1024 * 1024,
        );
        return FilePreview(
          bytes: bytes.data,
          note: '二进制文件，共 ${bytes.bytes ?? bytes.data.length} 字节。',
        );
      }
    });

String _ext(String path) {
  final i = path.lastIndexOf('.');
  if (i < 0 || i == path.length - 1) return '';
  return path.substring(i + 1).toLowerCase();
}

const _imageMediaTypes = <String, String>{
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'gif': 'image/gif',
};
