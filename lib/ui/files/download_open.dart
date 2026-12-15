import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../state/files.dart';

const _channel = MethodChannel('dsh/files');

/// 把工作区文件下载到应用缓存目录，返回可直接交给系统打开的文件。
///
/// 同一 `(sessionId, path, version)` 会复用已完成的下载：重复点「用其他应用
/// 打开」不再重新下载（APK 动辄几十 MB）。版本变化或缓存过期才重新下载。
/// 每个版本放在独立子目录里，避免覆盖另一个应用正在读取的旧文件。
Future<File> downloadToTemp({
  required DshClient client,
  required String sessionId,
  required String path,
  required String name,
  String? version,
  required void Function(int received, int? total) onProgress,
}) async {
  final cache = await getTemporaryDirectory();
  final root = Directory('${cache.path}/open');
  await root.create(recursive: true);
  await _cleanOld(root);

  final store = DownloadCache(root);
  final cached = await store.find(
    sessionId: sessionId,
    path: path,
    name: name,
    version: version,
  );
  if (cached != null) return cached;

  final file = await store.begin(
    sessionId: sessionId,
    path: path,
    name: name,
    version: version,
  );
  final raf = await file.open(mode: FileMode.write);
  var written = false;
  var bytes = 0;
  try {
    await client.readFile(
      sessionId,
      path,
      onChunk: (chunk) async {
        bytes += chunk.length;
        await raf.writeFrom(chunk);
      },
      onProgress: onProgress,
    );
    await raf.flush();
    written = true;
  } finally {
    await raf.close();
    if (!written) {
      try {
        await file.parent.delete(recursive: true);
      } on FileSystemException {
        // 清理失败不影响把原始下载错误交给页面。
      }
    }
  }
  await store.finish(
    file: file,
    sessionId: sessionId,
    path: path,
    name: name,
    version: version,
    bytes: bytes,
  );
  return file;
}

/// 下载缓存：目录名由会话/路径与 Host 的 version 稳定算出。
///
/// 文件只有写完 [`meta.json`] 才算完成；半截下载不会被复用。
class DownloadCache {
  const DownloadCache(this.root);

  final Directory root;

  static const _metaName = 'meta.json';

  /// 找到同一版本且已完成的缓存；版本未知、元数据不符或文件缺失都返回 null。
  Future<File?> find({
    required String sessionId,
    required String path,
    required String name,
    String? version,
  }) async {
    if (version == null || version.isEmpty) return null;
    final dir = _directory(sessionId, path, version);
    final file = File('${dir.path}/${tempFileName(name)}');
    final meta = File('${dir.path}/$_metaName');
    if (!await file.exists() || !await meta.exists()) return null;
    try {
      final decoded = jsonDecode(await meta.readAsString());
      if (decoded is! Map) return null;
      if (decoded['sessionId'] != sessionId ||
          decoded['path'] != path ||
          decoded['name'] != name ||
          decoded['version'] != version) {
        return null;
      }
      return file;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// 建好这一版本的空目录并返回写入目标；同版本未完成的旧文件先清掉。
  Future<File> begin({
    required String sessionId,
    required String path,
    required String name,
    String? version,
  }) async {
    final dir = _directory(sessionId, path, version);
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return File('${dir.path}/${tempFileName(name)}');
  }

  /// 写完元数据才算完成；之后 [find] 才能复用。
  Future<void> finish({
    required File file,
    required String sessionId,
    required String path,
    required String name,
    required String? version,
    required int bytes,
  }) async {
    await File('${file.parent.path}/$_metaName').writeAsString(
      jsonEncode({
        'sessionId': sessionId,
        'path': path,
        'name': name,
        'version': version,
        'bytes': bytes,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  Directory _directory(String sessionId, String path, String? version) {
    final key = _stableKey('$sessionId\u0000$path');
    final versionKey = version == null || version.isEmpty
        ? DateTime.now().microsecondsSinceEpoch.toRadixString(16)
        : _stableKey(version);
    return Directory('${root.path}/dl-$key-$versionKey');
  }
}

/// 32 位 FNV-1a：跨进程/重启稳定，只用来分目录；meta.json 会再核对一次源。
String _stableKey(String value) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(value)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// 交给系统打开：普通文件走选择器，APK 由原生侧直接进安装器。
Future<void> openWithSystem(File file) =>
    _channel.invokeMethod<void>('openFile', {'path': file.path});

/// 保存到用户选择的其他目录：原生侧弹系统「另存为」界面，复制缓存文件。
///
/// 走 Storage Access Framework（`ACTION_CREATE_DOCUMENT`），不需要存储权限；
/// 用户可以改目录和文件名。返回 false 表示用户取消。
Future<bool> saveFileToDirectory({
  required File file,
  required String name,
}) async {
  final saved = await _channel.invokeMethod<bool>('saveFile', {
    'path': file.path,
    'name': name,
  });
  return saved ?? false;
}

/// 文件名是不是 APK（安装前要先检查「安装未知应用」）。
bool isApkName(String name) => name.toLowerCase().endsWith('.apk');

/// 本应用是否已被允许安装 APK；没有原生实现时按允许处理，交给系统拦。
Future<bool> canInstallPackages() async {
  try {
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
  } on MissingPluginException {
    return true;
  } on PlatformException {
    return true;
  }
}

/// 打开系统里本应用的「安装未知应用」设置页。
Future<void> openInstallSettings() =>
    _channel.invokeMethod<void>('openInstallSettings');

/// 临时文件只用文件名的最后一段，并去掉控制字符。
String tempFileName(String name) {
  final base = name.split(RegExp(r'[/\\]')).last.trim();
  final cleaned = base.replaceAll(RegExp(r'[\x00-\x1f]'), '_');
  if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'download';
  return cleaned;
}

/// 下载/打开失败时给用户看的中文说明。
String openWithErrorText(Object error) {
  if (error is MissingPluginException) return '当前平台不支持打开文件。';
  if (error is PlatformException) {
    return switch (error.code) {
      'no-app' => '手机上没有能打开这个文件的应用。',
      'install-permission' => '没有安装应用的权限，请到设置里允许「安装未知应用」后再试。',
      'no-settings' => '没有找到「安装未知应用」设置页，请到系统设置里手动允许。',
      'not-found' => '临时文件已不存在，请重试。',
      'bad-path' => '临时文件路径无效，请重试。',
      'denied' => '系统拒绝了文件访问权限，请重试。',
      _ => '打开失败：${error.message ?? error.code}',
    };
  }
  if (error is MissingPlatformDirectoryException) {
    return '无法访问临时目录，检查存储空间后重试。';
  }
  if (error is FileSystemException) {
    return '写入临时文件失败，检查存储空间后重试。';
  }
  return fileDownloadErrorText(error);
}

/// 保存到其他目录失败时给用户看的中文说明。
String saveFileErrorText(Object error) {
  if (error is MissingPluginException) return '当前平台不支持保存文件。';
  if (error is PlatformException) {
    return switch (error.code) {
      'no-save' => '手机上没有可用的保存界面。',
      'not-found' => '临时文件已不存在，请重试。',
      'bad-path' => '临时文件路径无效，请重试。',
      'denied' => '系统拒绝了文件访问权限，请重试。',
      'save-failed' => '写入所选位置失败，检查存储空间后重试。',
      'busy' => '上一次保存还没结束，请稍候再试。',
      _ => '保存失败：${error.message ?? error.code}',
    };
  }
  if (error is MissingPlatformDirectoryException) {
    return '无法访问临时目录，检查存储空间后重试。';
  }
  if (error is FileSystemException) {
    return '写入临时文件失败，检查存储空间后重试。';
  }
  return fileDownloadErrorText(error);
}

/// 只清理一天前的下载，避免缓存无限增长；正在被其他应用读取的文件不动。
Future<void> _cleanOld(Directory root) async {
  final cutoff = DateTime.now().subtract(const Duration(days: 1));
  try {
    await for (final entry in root.list()) {
      try {
        final stat = await entry.stat();
        if (stat.modified.isBefore(cutoff)) {
          await entry.delete(recursive: true);
        }
      } on FileSystemException {
        // 另一个应用可能还开着它；留给系统缓存回收。
      }
    }
  } on FileSystemException {
    // 缓存清理是尽力而为，不能挡住下载。
  }
}
