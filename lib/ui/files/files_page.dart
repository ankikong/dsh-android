import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/connection.dart';
import '../../state/files.dart';
import '../chat/chat_session_scope.dart';
import '../chat/markdown_view.dart';
import '../common/backdrop.dart';
import '../common/format.dart';
import '../theme/theme.dart';
import 'download_open.dart';

class FilesPage extends ConsumerWidget {
  const FilesPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceFilesProvider(sessionId));
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(AppIcons.back),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('工作区文件', style: text.titleSmall),
                          Text(
                            state.path.isEmpty ? '/' : '/${state.path}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.monoLabel(
                              color: colors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (state.path.isNotEmpty)
                      IconButton(
                        tooltip: '上一级',
                        onPressed: () => ref
                            .read(workspaceFilesProvider(sessionId).notifier)
                            .up(),
                        icon: const Icon(AppIcons.keyUp, size: 20),
                      ),
                    IconButton(
                      tooltip: '刷新',
                      onPressed: () => ref
                          .read(workspaceFilesProvider(sessionId).notifier)
                          .refresh(),
                      icon: const Icon(AppIcons.refresh, size: 20),
                    ),
                  ],
                ),
              ),
              Expanded(child: _body(context, ref, state)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, WorkspaceFilesState state) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    if (state.loading) return const Center(child: CircularProgressIndicator());
    if (state.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.warning, size: 30, color: colors.danger),
              const SizedBox(height: 12),
              Text(
                '${state.error}',
                style: text.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => ref
                    .read(workspaceFilesProvider(sessionId).notifier)
                    .refresh(),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (state.entries.isEmpty) {
      return Center(
        child: Text(
          '这个目录是空的',
          style: text.bodySmall?.copyWith(color: colors.textTertiary),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: state.entries.length + (state.truncated ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(height: 2),
          itemBuilder: (context, index) {
            if (index == state.entries.length) {
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '目录项过多，已截断。',
                  style: text.labelSmall?.copyWith(color: colors.textTertiary),
                ),
              );
            }
            final entry = state.entries[index];
            return _EntryRow(
              entry: entry,
              onTap: () {
                if (entry.isDirectory) {
                  ref
                      .read(workspaceFilesProvider(sessionId).notifier)
                      .openDirectory(entry.name);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FilePreviewPage(
                        sessionId: sessionId,
                        path: joinPath(state.path, entry.name),
                        name: entry.name,
                      ),
                    ),
                  );
                }
              },
            );
          },
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.onTap});

  final DshWorkspaceEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final icon = entry.isDirectory
        ? AppIcons.folderOpen
        : _fileIcon(entry.name);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppShape.sm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: entry.isDirectory ? colors.warning : colors.textTertiary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium,
                ),
              ),
              if (entry.size != null)
                Text(
                  formatBytes(entry.size),
                  style: text.labelSmall?.copyWith(color: colors.textDisabled),
                ),
              if (entry.isDirectory) ...[
                const SizedBox(width: 4),
                Icon(AppIcons.disclosure, size: 15, color: colors.textDisabled),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static IconData _fileIcon(String name) {
    final lower = name.toLowerCase();
    if (RegExp(r'\.(png|jpe?g|webp|gif|svg)$').hasMatch(lower)) {
      return AppIcons.image;
    }
    return AppIcons.document;
  }
}

class FilePreviewPage extends ConsumerStatefulWidget {
  const FilePreviewPage({
    super.key,
    required this.sessionId,
    required this.path,
    required this.name,
  });

  final String sessionId;
  final String path;
  final String name;

  @override
  ConsumerState<FilePreviewPage> createState() => _FilePreviewPageState();
}

/// 当前文件所在目录，用于解析渲染后 Markdown 里的相对链接/图片：
/// `docs/notes.md` → `docs`，根目录文件 → `''`，绝对路径保留原根。
String _parentDirectory(String path) {
  final normalized = path.replaceAll('\\', '/');
  final cut = normalized.lastIndexOf('/');
  if (cut < 0) return '';
  if (cut == 0) return '/';
  return normalized.substring(0, cut);
}

class _FilePreviewPageState extends ConsumerState<FilePreviewPage> {
  bool _showSource = false;

  @override
  Widget build(BuildContext context) {
    final sessionId = widget.sessionId;
    final path = widget.path;
    final name = widget.name;
    final preview = ref.watch(
      filePreviewProvider((sessionId: sessionId, path: path)),
    );
    final info = preview.value;
    final displayPath = (info?.absolutePath?.isNotEmpty ?? false)
        ? info!.absolutePath!
        : path;
    final size = info?.size;
    final markdown = isMarkdownPath(path);
    final fileText = info?.text;
    final canRenderMarkdown =
        markdown && fileText != null && fileText.isNotEmpty;
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(AppIcons.back),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall,
                          ),
                          Text(
                            size == null
                                ? displayPath
                                : '$displayPath · ${formatBytes(size)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.monoLabel(
                              color: colors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canRenderMarkdown)
                      TextButton(
                        onPressed: () =>
                            setState(() => _showSource = !_showSource),
                        child: Text(_showSource ? '预览' : '源码'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: preview.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(AppIcons.warning, size: 30, color: colors.danger),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            filePreviewErrorText(e),
                            style: textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: () => ref.invalidate(
                            filePreviewProvider((
                              sessionId: sessionId,
                              path: path,
                            )),
                          ),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                  data: (value) {
                    if (value.data != null) {
                      if (value.mediaType != null &&
                          value.mediaType!.startsWith('image/')) {
                        return InteractiveViewer(
                          maxScale: 5,
                          child: Center(
                            child: Image.memory(
                              value.data!,
                              fit: BoxFit.contain,
                            ),
                          ),
                        );
                      }
                      return BinaryPreview(
                        sessionId: sessionId,
                        path: path,
                        name: name,
                        note: value.note,
                        version: value.version,
                      );
                    }
                    if (value.text == null || value.text!.isEmpty) {
                      return Center(
                        child: Text(
                          '这个文件是空的',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      );
                    }
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (markdown && !_showSource)
                                SizedBox(
                                  width: double.infinity,
                                  child: ChatSessionScope(
                                    sessionId: sessionId,
                                    baseDir: _parentDirectory(path),
                                    child: MarkdownView(text: value.text!),
                                  ),
                                )
                              else
                                _CodePreview(text: value.text!, colors: colors),
                              if (value.note != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  value.note!,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.textDisabled,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 不能预览的二进制文件：说明 + 下载到缓存后交给其他应用打开。
///
/// APK 会先确认系统允许本应用「安装未知应用」；没有权限时先引导去设置，
/// 不白下载几十 MB。下载按 Host 的 version 缓存，重复点不会重新下载。
class BinaryPreview extends ConsumerStatefulWidget {
  const BinaryPreview({
    super.key,
    required this.sessionId,
    required this.path,
    required this.name,
    required this.note,
    this.version,
  });

  final String sessionId;
  final String path;
  final String name;
  final String? note;
  final String? version;

  @override
  ConsumerState<BinaryPreview> createState() => _BinaryPreviewState();
}

enum _BinaryAction { open, save }

class _BinaryPreviewState extends ConsumerState<BinaryPreview> {
  _BinaryAction? _running;

  /// 下载完成、正等系统界面接手（打开或另存）。
  bool _handingOff = false;
  int _received = 0;
  int? _total;

  bool get _busy => _running != null;

  bool get _isApk => isApkName(widget.name) || isApkName(widget.path);

  String get _openButtonLabel {
    if (_running != _BinaryAction.open) {
      return _isApk ? '下载并安装' : '用其他应用打开';
    }
    if (_handingOff) return _isApk ? '正在打开安装器…' : '正在打开…';
    return _progressLabel;
  }

  String get _saveButtonLabel {
    if (_running != _BinaryAction.save) return '保存到其他目录';
    return _handingOff ? '正在保存…' : _progressLabel;
  }

  String get _progressLabel {
    final total = _total;
    if (total != null && total > 0) {
      final percent = (_received * 100 / total)
          .clamp(0, 100)
          .toStringAsFixed(0);
      return '下载中 $percent%';
    }
    if (_received > 0) return '下载中 ${formatBytes(_received)}';
    return '准备下载…';
  }

  Future<void> _openWithSystem() async {
    if (_busy) return;
    if (_isApk) {
      final allowed = await canInstallPackages();
      if (!mounted) return;
      if (!allowed) {
        await _askInstallPermission();
        return;
      }
    }
    await _downloadThen(_BinaryAction.open);
  }

  Future<void> _saveToDirectory() async {
    if (_busy) return;
    await _downloadThen(_BinaryAction.save);
  }

  /// 下载到缓存后交给系统：打开走选择器/安装器，保存走「另存为」。
  Future<void> _downloadThen(_BinaryAction action) async {
    final client = ref.read(connectionProvider).value?.client;
    if (client == null) {
      _showMessage('未连接主机，连接后再试。');
      return;
    }

    setState(() {
      _running = action;
      _handingOff = false;
      _received = 0;
      _total = null;
    });

    try {
      final file = await downloadToTemp(
        client: client,
        sessionId: widget.sessionId,
        path: widget.path,
        name: widget.name,
        version: widget.version,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      if (!mounted) return;
      setState(() => _handingOff = true);
      if (action == _BinaryAction.open) {
        await openWithSystem(file);
      } else {
        final saved = await saveFileToDirectory(file: file, name: widget.name);
        if (!mounted) return;
        if (saved) _showMessage('已保存到所选目录。');
      }
    } catch (e) {
      if (!mounted) return;
      if (action == _BinaryAction.open &&
          e is PlatformException &&
          e.code == 'install-permission') {
        await _askInstallPermission();
      } else {
        _showMessage(
          action == _BinaryAction.open
              ? openWithErrorText(e)
              : saveFileErrorText(e),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _running = null;
          _handingOff = false;
        });
      }
    }
  }

  /// 系统「安装未知应用」是逐应用授权；引导一次，授权后回来再点即可。
  Future<void> _askInstallPermission() async {
    final goSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('需要允许安装应用'),
        content: const Text(
          '系统还没有允许「DSH 远程」安装 APK。请在设置里打开「允许安装未知应用」，'
          '返回后再点一次。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('去设置'),
          ),
        ],
      ),
    );
    if (goSettings != true) return;
    try {
      await openInstallSettings();
      if (!mounted) return;
      _showMessage('已打开设置；允许「安装未知应用」后返回再点一次。');
    } catch (e) {
      if (mounted) _showMessage(openWithErrorText(e));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _spinner(DshColors colors) => SizedBox(
    width: 16,
    height: 16,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: colors.textTertiary,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.document, size: 32, color: colors.textTertiary),
            const SizedBox(height: 12),
            Text(
              widget.note ?? '二进制文件，暂不支持预览，可下载后用其他应用打开，或保存到其他目录。',
              style: text.bodySmall?.copyWith(color: colors.textTertiary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _openWithSystem,
                  icon: _running == _BinaryAction.open
                      ? _spinner(colors)
                      : const Icon(AppIcons.openExternal, size: 18),
                  label: Text(_openButtonLabel),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _saveToDirectory,
                  icon: _running == _BinaryAction.save
                      ? _spinner(colors)
                      : const Icon(AppIcons.save, size: 18),
                  label: Text(_saveButtonLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 带行号的代码/文本井。行号固定，内容横向滚动；选区只包含正文。
class _CodePreview extends StatelessWidget {
  const _CodePreview({required this.text, required this.colors});

  final String text;
  final DshColors colors;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final numbers = List.generate(lines.length, (i) => '${i + 1}').join('\n');
    final code = AppType.monoSmall(color: colors.codeWellFg)
        .copyWith(height: 1.5, fontFeatures: AppType.monoFeatures);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: colors.codeWellBg,
        borderRadius: BorderRadius.circular(AppShape.md),
        border: Border.all(color: colors.codeWellBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            numbers,
            textAlign: TextAlign.right,
            style: code.copyWith(color: colors.lineNumberFg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectionArea(
                child: Text(text, softWrap: false, style: code),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
