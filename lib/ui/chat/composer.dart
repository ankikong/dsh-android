import 'dart:async';
import 'dart:typed_data';

import 'package:dsh_client/dsh_client.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../../state/commands.dart';
import '../../state/drafts.dart';
import '../../state/hosts.dart';
import '../../state/sessions.dart';
import '../../state/usage.dart';
import '../theme/theme.dart';
import 'agent_preset_chip.dart';
import 'model_sheet.dart';
import 'permission_sheet.dart';
import 'slash_palette.dart';
import 'usage_sheet.dart';

class Composer extends ConsumerStatefulWidget {
  const Composer({
    super.key,
    required this.sessionId,
    required this.running,
    required this.inboxCount,
    required this.model,
    required this.usage,
    required this.permissionPreset,
    required this.agentPreset,
    required this.agentPresetLocked,
    required this.defaultMode,
  });

  final String sessionId;
  final bool running;
  final int inboxCount;
  final ModelSelection? model;
  final SessionUsage usage;
  final String? permissionPreset;
  final String? agentPreset;
  final bool agentPresetLocked;
  final PromptMode defaultMode;

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _attachments = <_DraftAttachment>[];
  bool _uploading = false;
  bool _forceExpanded = false;
  bool _keyboardVisible = false;
  late PromptMode _mode;
  bool _modePicked = false;
  Timer? _draftTimer;
  late final String? _draftHostId;

  String? get _hostId => _draftHostId;

  @override
  void initState() {
    super.initState();
    _mode = widget.defaultMode;
    _draftHostId = ref.read(activeHostProvider)?.id;
    final hostId = _hostId;
    if (hostId != null) {
      final draft = ref.read(draftStoreProvider).read(hostId, widget.sessionId);
      if (draft != null) {
        _text.text = draft;
        _text.selection = TextSelection.collapsed(offset: draft.length);
      }
    }
    _text.addListener(_onTextChanged);
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focus.hasFocus) {
      _forceExpanded = true;
    } else if (_text.text.isEmpty && _attachments.isEmpty) {
      _forceExpanded = false;
    }
    setState(() {});
  }

  void _expandComposer() {
    setState(() => _forceExpanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _onTextChanged() {
    setState(() {});
    final hostId = _hostId;
    if (hostId == null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), () {
      ref.read(draftStoreProvider).write(hostId, widget.sessionId, _text.text);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (_keyboardVisible && !visible) {
      // 输入法收起：即使焦点还在，也回到折叠态。
      _forceExpanded = false;
      _focus.unfocus();
    }
    _keyboardVisible = visible;
  }

  @override
  void didUpdateWidget(covariant Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.running) {
      // 一轮结束后回到 Host 默认发送方式：用户本轮手动的切换只对这一轮有效。
      _modePicked = false;
      _mode = widget.defaultMode;
      return;
    }
    // 运行中 Host 改了默认方式（例如在 DSH Web 设置里）时，未手动切换就跟随；
    // 手动切过则保留到本轮结束。
    if (!_modePicked && oldWidget.defaultMode != widget.defaultMode) {
      _mode = widget.defaultMode;
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    final hostId = _hostId;
    if (hostId != null) {
      unawaited(
        ref
            .read(draftStoreProvider)
            .write(hostId, widget.sessionId, _text.text),
      );
    }
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _clearDraft() async {
    final hostId = _hostId;
    if (hostId != null) {
      await ref.read(draftStoreProvider).clear(hostId, widget.sessionId);
    }
  }

  bool get _canSend =>
      !_uploading && (_text.text.trim().isNotEmpty || _attachments.isNotEmpty);

  /// 生成中没有可发送内容时，主键才是停止；一有文字/附件就变回发送，
  /// 走「排队」或「插话」，不再让用户只能干等本轮结束。
  bool get _showStop => widget.running && !_canSend;

  String get _hintText => widget.running ? '生成中 · 输入后可插话或排队' : '给 DSH 发消息…';

  String get _sendTooltip => !widget.running
      ? '发送'
      : _mode == PromptMode.steer
      ? '插话发送'
      : '排队发送';

  Future<void> _pickFiles() async {
    if (_uploading) return;
    _unfocus();
    final files = await FilePicker.pickFiles();
    for (final file in files) {
      final length = await file.length();
      if (length != null && length > 30 * 1024 * 1024) {
        _toast('${file.name} 超过 30 MB，未添加');
        continue;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(
        () => _attachments.add(_DraftAttachment(name: file.name, bytes: bytes)),
      );
    }
  }

  List<SlashCommandInfo> get _slashCommands =>
      ref.read(slashCommandsProvider(widget.sessionId)).value ??
      builtinSlashCommands;

  Future<void> _runSlash(String line) async {
    _text.clear();
    await _clearDraft();
    try {
      final result = await ref
          .read(chatProvider(widget.sessionId).notifier)
          .executeCommand(line);
      final message = result.text?.trim();
      _toast(message == null || message.isEmpty ? '已执行' : message);
    } catch (e) {
      _toast('命令失败：$e');
    }
  }

  Future<void> _pickCommand(SlashCommandInfo command) async {
    if (command.kind == SlashCommandKind.app) {
      switch (command.name) {
        case 'new':
          final created = await ref
              .read(sessionsProvider.notifier)
              .create(cwd: ref.read(activeSessionDirectoryFilterProvider));
          if (!mounted) return;
          ref.read(selectedSessionProvider.notifier).select(created.sessionId);
          return;
        case 'model':
          _text.clear();
          await _clearDraft();
          if (!mounted) return;
          _unfocus();
          await showModelSheet(context, ref, widget.sessionId, widget.model);
          return;
      }
      return;
    }
    if (command.takesInput) {
      _text.text = '/${command.name} ';
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
      _focus.requestFocus();
      return;
    }
    await _runSlash('/${command.name}');
  }

  Future<bool> _trySlash() async {
    final text = _text.text.trim();
    if (!text.startsWith('/')) return false;
    final token = slashToken(_text.text);
    if (token != null && token.isEmpty) return true;
    if (token != null) {
      final matches = filterSlashCommands(_slashCommands, token);
      if (matches.isNotEmpty) {
        final resolved = resolveSlashCommand(matches, token);
        final command = resolved == null
            ? matches.first
            : matches.firstWhere((c) => c.name == resolved);
        await _pickCommand(command);
        return true;
      }
    }
    await _runSlash(text);
    return true;
  }

  Future<void> _send() async {
    if (!_canSend) return;
    if (await _trySlash()) return;
    final text = _text.text;
    final files = List<_DraftAttachment>.of(_attachments);
    setState(() => _uploading = true);
    try {
      final images = <PromptImage>[];
      final receipts = <String>[];
      final names = <String>[];
      for (final file in files) {
        final mime = _imageMime(file.name);
        if (mime != null) {
          images.add(
            PromptImage.fromBytes(file.bytes, mediaType: mime, name: file.name),
          );
        } else {
          final receipt = await ref
              .read(chatProvider(widget.sessionId).notifier)
              .uploadAttachment(file.bytes, file.name);
          receipts.add(receipt.receiptId);
        }
        names.add(file.name);
      }
      await ref
          .read(chatProvider(widget.sessionId).notifier)
          .send(
            text: text,
            images: images,
            receiptIds: receipts,
            fileNames: names,
            mode: widget.running ? _mode : PromptMode.queue,
          );
      if (!mounted) return;
      _text.clear();
      await _clearDraft();
      setState(() => _attachments.clear());
    } catch (e) {
      if (!mounted) return;
      _toast('发送失败：$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _stop() async {
    try {
      await ref.read(chatProvider(widget.sessionId).notifier).stop();
    } catch (e) {
      if (!mounted) return;
      _toast('停止失败：$e');
    }
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final token = slashToken(_text.text);
    final slashCommands =
        ref.watch(slashCommandsProvider(widget.sessionId)).value ??
        builtinSlashCommands;
    final matches = token == null
        ? const <SlashCommandInfo>[]
        : filterSlashCommands(slashCommands, token);
    final viewport =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final paletteMax = (viewport * 0.35).clamp(120.0, 240.0);
    final collapsed =
        !_forceExpanded &&
        !_focus.hasFocus &&
        _text.text.isEmpty &&
        _attachments.isEmpty &&
        !_uploading;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (token != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: paletteMax),
              child: SlashPalette(
                commands: matches,
                token: token,
                onPick: _pickCommand,
              ),
            ),
          if (!collapsed &&
              (widget.permissionPreset != null || widget.agentPreset != null))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.agentPreset != null)
                      AgentPresetChip(
                        sessionId: widget.sessionId,
                        presetId: widget.agentPreset,
                        locked: widget.agentPresetLocked,
                      ),
                    if (widget.agentPreset != null &&
                        widget.permissionPreset != null)
                      const SizedBox(width: 8),
                    if (widget.permissionPreset != null)
                      PermissionChip(
                        preset: widget.permissionPreset,
                        onTap: () {
                          _unfocus();
                          showPermissionSheet(
                            context,
                            ref,
                            sessionId: widget.sessionId,
                            current: widget.permissionPreset,
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: GlassSurface(
              tier: GlassTier.chrome,
              borderRadius: AppShape.radiusXl,
              padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
              child: collapsed
                  ? _collapsedComposer(context, colors, textTheme, scheme)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_attachments.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: 6,
                              left: 2,
                              right: 2,
                            ),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final file in _attachments)
                                  InputChip(
                                    label: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 180,
                                      ),
                                      child: Text(
                                        file.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    onDeleted: _uploading
                                        ? null
                                        : () => setState(
                                            () => _attachments.remove(file),
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        TextField(
                          controller: _text,
                          focusNode: _focus,
                          minLines: 1,
                          maxLines: 5,
                          textInputAction: TextInputAction.newline,
                          keyboardType: TextInputType.multiline,
                          style: textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                            height: 1.4,
                          ),
                          decoration: InputDecoration(
                            hintText: _hintText,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              8,
                              6,
                              8,
                              2,
                            ),
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: '添加附件',
                              onPressed: _uploading ? null : _pickFiles,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 36,
                                height: 36,
                              ),
                              icon: const Icon(AppIcons.add, size: 21),
                            ),
                            // 占满中间剩余宽度再左对齐：模型名太长或屏幕太窄时
                            // 只压缩胶囊里的文字，不会把右侧模式/发送键挤出屏幕。
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => showModelSheet(
                                    context,
                                    ref,
                                    widget.sessionId,
                                    widget.model,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.codeWellHeader.withValues(
                                        alpha: 0.7,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          AppIcons.generating,
                                          size: 12,
                                          color: colors.textTertiary,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 130,
                                            ),
                                            child: Text(
                                              widget.model?.model ?? '选择模型',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: colors.textTertiary,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          AppIcons.dropdown,
                                          size: 11,
                                          color: colors.textDisabled,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ContextRing(
                              usage: widget.usage,
                              onTap: () {
                                _unfocus();
                                showUsageSheet(
                                  context,
                                  usage: widget.usage,
                                  model: widget.model,
                                );
                              },
                            ),
                            if (widget.running)
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(() {
                                  _mode = _mode == PromptMode.queue
                                      ? PromptMode.steer
                                      : PromptMode.queue;
                                  _modePicked = true;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _mode == PromptMode.queue
                                            ? AppIcons.queued
                                            : AppIcons.steer,
                                        size: 12,
                                        color: colors.textTertiary,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        _mode == PromptMode.queue ? '排队' : '插话',
                                        style: textTheme.labelSmall?.copyWith(
                                          color: colors.textTertiary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (widget.inboxCount > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '${widget.inboxCount} 条等待中',
                                style: textTheme.labelSmall?.copyWith(
                                  color: colors.warning,
                                ),
                              ),
                            ],
                            const SizedBox(width: 2),
                            if (_showStop)
                              _CircleButton(
                                tooltip: '停止',
                                background: colors.dangerContainer,
                                foreground: colors.onDangerContainer,
                                onTap: _stop,
                                icon: AppIcons.stopGenerating,
                              )
                            else
                              _CircleButton(
                                tooltip: _sendTooltip,
                                background: _canSend
                                    ? scheme.primary
                                    : scheme.onSurface.withValues(alpha: 0.10),
                                foreground: _canSend
                                    ? scheme.onPrimary
                                    : colors.textDisabled,
                                onTap: _canSend ? _send : null,
                                icon: AppIcons.send,
                              ),
                          ],
                        ),
                        if (_uploading)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 3, 8, 2),
                            child: Row(
                              children: [
                                const SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '处理附件中…',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _collapsedComposer(
    BuildContext context,
    DshColors colors,
    TextTheme textTheme,
    ColorScheme scheme,
  ) {
    return Row(
      children: [
        IconButton(
          tooltip: '添加附件',
          onPressed: _uploading ? null : _pickFiles,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: const Icon(AppIcons.add, size: 21),
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: _expandComposer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              child: Text(
                _hintText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
          ),
        ),
        ContextRing(
          usage: widget.usage,
          onTap: () {
            _unfocus();
            showUsageSheet(context, usage: widget.usage, model: widget.model);
          },
        ),
        if (_showStop)
          _CircleButton(
            tooltip: '停止',
            background: colors.dangerContainer,
            foreground: colors.onDangerContainer,
            onTap: _stop,
            icon: AppIcons.stopGenerating,
          )
        else
          _CircleButton(
            tooltip: '发送',
            background: scheme.onSurface.withValues(alpha: 0.08),
            foreground: colors.textDisabled,
            onTap: null,
            icon: AppIcons.send,
          ),
      ],
    );
  }

  static String? _imageMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return null;
  }
}

class _DraftAttachment {
  const _DraftAttachment({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.tooltip,
    required this.background,
    required this.foreground,
    required this.onTap,
    required this.icon,
  });

  final String tooltip;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: foreground),
        ),
      ),
    ),
  );
}
