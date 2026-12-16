import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/foundation.dart';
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

/// 文件预览是否按渲染后的 Markdown 显示（按扩展名判断，不猜内容）。
bool isMarkdownPath(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final ext = _ext(name);
  return ext == 'md' || ext == 'markdown';
}

final workspaceFilesProvider = NotifierProvider.autoDispose
    .family<WorkspaceFilesController, WorkspaceFilesState, String>(
      WorkspaceFilesController.new,
    );

class FilePreview {
  const FilePreview({
    this.text,
    this.data,
    this.mediaType,
    this.note,
    this.absolutePath,
    this.size,
    this.version,
  });

  final String? text;
  final Uint8List? data;
  final String? mediaType;
  final String? note;

  /// Host 解析出的绝对路径；读取失败时为空。
  final String? absolutePath;

  /// 整个文件的字节数，Host 能报时才有。
  final int? size;

  /// Host 给的内容版本，用来复用已下载的缓存文件。
  final String? version;
}

typedef FileTarget = ({String sessionId, String path});

final filePreviewProvider = FutureProvider.autoDispose
    .family<FilePreview, FileTarget>(
      (ref, target) async {
        final conn = ref.watch(connectionProvider).value;
        if (conn == null) throw StateError('未连接主机');
        final client = conn.client;
        final ext = _ext(target.path);
        if (_imageMediaTypes.containsKey(ext)) {
          final window = await client
              .readWorkspaceWindow(
                target.sessionId,
                target.path,
                length: 2 * 1024 * 1024,
              )
              .timeout(const Duration(seconds: 15));
          return FilePreview(
            data: window.data,
            mediaType: _imageMediaTypes[ext],
            absolutePath: window.absolutePath,
            size: window.bytes,
            version: window.version,
          );
        }
        try {
          final text = await client
              .readWorkspaceText(target.sessionId, target.path, limit: 800)
              .timeout(const Duration(seconds: 15));
          return FilePreview(
            text: text.text,
            note: text.eof ? null : '仅显示前 ${text.lines} 行（文件还有更多内容）。',
            absolutePath: text.absolutePath,
            size: text.bytes,
            version: text.version,
          );
        } on DshRemoteException catch (e) {
          if (e.code != 'workspace-file/not-text' &&
              e.code != 'workspace-file/too-large') {
            rethrow;
          }
          final window = await client
              .readWorkspaceWindow(
                target.sessionId,
                target.path,
                length: 2 * 1024 * 1024,
              )
              .timeout(const Duration(seconds: 15));
          return FilePreview(
            data: window.data,
            note:
                '二进制文件，共 ${window.bytes ?? window.data.length} 字节，暂不支持预览，可下载后用其他应用打开，或保存到其他目录。',
            absolutePath: window.absolutePath,
            size: window.bytes,
            version: window.version,
          );
        }
      },
      retry: (_, _) {
        // 文件不存在/无权限重试也不会变；交给页面显示错误和「重试」。
        return null;
      },
    );

/// 文件预览失败时给用户看的中文说明，并给出下一步。
String filePreviewErrorText(Object error) {
  if (error is TimeoutException) return '读取超时，检查主机连接后重试。';
  if (error is StateError && error.message == '未连接主机') {
    return '未连接主机，连接后重试。';
  }
  if (error is DshRemoteException) {
    return switch (error.code) {
      'workspace-file/not-found' => '文件不存在或已被移动。',
      'workspace-file/not-allowed' => '主机不允许读取这个文件。',
      'workspace-file/not-regular-file' => '这是一个文件夹，不是文件。',
      'workspace-file/unsupported' => '主机不支持读取文件。',
      'workspace-file/too-large' => '文件太大，无法预览。',
      _ => '读取失败：${error.message}',
    };
  }
  return '读取失败：$error';
}

/// 下载失败时给用户看的中文说明，并给出下一步。
String fileDownloadErrorText(Object error) {
  if (error is StateError && error.message == '未连接主机') {
    return '未连接主机，连接后重试。';
  }
  if (error is DshRemoteException) {
    return switch (error.code) {
      'workspace-file/not-found' => '文件不存在或已被移动。',
      'workspace-file/not-allowed' => '主机不允许读取这个文件。',
      'workspace-file/too-large' => '文件太大，无法下载。',
      'workspace-file/unsupported' => '主机不支持下载文件。',
      'workspace-file/changed' => '文件在下载过程中被修改，请重试。',
      _ => '下载失败：${error.message}',
    };
  }
  return '下载失败：$error';
}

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
