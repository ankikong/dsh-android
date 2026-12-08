import 'dart:convert';
import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../../state/chat.dart';
import '../common/format.dart';
import '../theme/theme.dart';
import 'markdown_view.dart';
import 'tool_images.dart';

class UserMessageRow extends StatelessWidget {
  const UserMessageRow({super.key, required this.item});

  final UserChatItem item;

  @override
  Widget build(BuildContext context) {
    return _UserBubble(
      text: item.text,
      time: item.time,
      attachments: [
        for (final image in item.images) image.name ?? image.mediaType,
        for (final file in item.files) file.name ?? '附件',
      ],
    );
  }
}

class PendingPromptRow extends StatelessWidget {
  const PendingPromptRow({super.key, required this.prompt});

  final PendingPrompt prompt;

  @override
  Widget build(BuildContext context) => _UserBubble(
    text: prompt.text,
    time: prompt.time,
    attachments: prompt.fileNames,
    pending: true,
  );
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({
    required this.text,
    required this.time,
    required this.attachments,
    this.pending = false,
  });

  final String text;
  final DateTime time;
  final List<String> attachments;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final surfaces = DshSurfaces.of(context);
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.82;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth.clamp(280, 620)),
        margin: const EdgeInsets.only(top: 12, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final name in attachments)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: surfaces.card.fill,
                          borderRadius: BorderRadius.circular(AppShape.sm),
                          border: Border.all(color: surfaces.card.hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              AppIcons.document,
                              size: 13,
                              color: colors.textTertiary,
                            ),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 180),
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (text.trim().isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: surfaces.userBubble,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(AppShape.lg),
                    topRight: Radius.circular(AppShape.lg),
                    bottomLeft: Radius.circular(AppShape.lg),
                    bottomRight: Radius.circular(AppShape.xs),
                  ),
                ),
                child: SelectableText(
                  text,
                  style: AppType.chatBody(
                    context,
                    color: surfaces.onUserBubble,
                    height: 1.55,
                  ),
                ),
              ),
            if (pending) ...[
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '发送中…',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 4),
              Text(
                clockTime(time),
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textDisabled,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class AssistantMessageRow extends StatelessWidget {
  const AssistantMessageRow({super.key, required this.item});

  final AssistantChatItem item;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.reasoning.trim().isNotEmpty ||
              (item.streaming && item.text.trim().isEmpty))
            _ReasoningBlock(
              text: item.reasoning,
              streaming: item.streaming,
              active: item.streaming && item.text.trim().isEmpty,
            ),
          if (item.text.trim().isNotEmpty)
            MarkdownView(text: item.text, streaming: item.streaming)
          else if (item.streaming)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: _StreamingCursor(),
            ),
          if (item.streaming && item.text.trim().isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: _StreamingCursor(),
            ),
          if (item.interrupted)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.warning, size: 13, color: colors.warning),
                  const SizedBox(width: 5),
                  Text(
                    '回复已中断',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.warning,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ReasoningBlock extends StatefulWidget {
  const _ReasoningBlock({
    required this.text,
    required this.streaming,
    required this.active,
  });

  final String text;
  final bool streaming;

  /// 还在思考、正文尚未开始：自动展开实时思考窗口（dsh-Go 的 ThinkingPill）。
  final bool active;

  @override
  State<_ReasoningBlock> createState() => _ReasoningBlockState();
}

class _ReasoningBlockState extends State<_ReasoningBlock> {
  bool _expanded = false;
  final _scroll = ScrollController();

  bool get _open => widget.active || _expanded;

  @override
  void didUpdateWidget(_ReasoningBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 一轮结束：手动展开的全文也收回去，留一行预览。
    if (oldWidget.streaming && !widget.streaming) {
      _expanded = false;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _followLiveWindow() {
    if (!widget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  static String _preview(String text) {
    final trimmed = text.trimLeft();
    final newline = trimmed.indexOf('\n');
    final first = newline == -1 ? trimmed : trimmed.substring(0, newline);
    return first.replaceAll('**', '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final open = _open;
    final preview = open ? '' : _preview(widget.text);
    _followLiveWindow();
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.tip, size: 14, color: colors.textTertiary),
                  const SizedBox(width: 6),
                  Text(
                    widget.active ? '思考中' : '思考',
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                        color: colors.textDisabled,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.textDisabled,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(
                    open ? AppIcons.collapse : AppIcons.expand,
                    size: 12,
                    color: colors.textDisabled,
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.quick,
            alignment: Alignment.topCenter,
            child: open
                ? Container(
                    margin: const EdgeInsets.only(top: 4, bottom: 6),
                    padding: const EdgeInsets.only(left: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: colors.codeWellBorder,
                          width: 2,
                        ),
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 96),
                      child: SingleChildScrollView(
                        controller: _scroll,
                        child: widget.active
                            ? Text(
                                widget.text.isEmpty ? '正在思考…' : widget.text,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.textTertiary,
                                  height: 1.6,
                                ),
                              )
                            : SelectableText(
                                widget.text,
                                style: textTheme.bodySmall?.copyWith(
                                  color: colors.textTertiary,
                                  height: 1.6,
                                ),
                              ),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}

class _StreamingCursor extends StatefulWidget {
  const _StreamingCursor();

  @override
  State<_StreamingCursor> createState() => _StreamingCursorState();
}

class _StreamingCursorState extends State<_StreamingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: 2.5,
        height: 18,
        color: color.withValues(alpha: 0.35 + 0.65 * _c.value),
      ),
    );
  }
}

/// 等待模型首个 token（或下一步开始）时的轻量提示。
class WaitingForModelRow extends StatefulWidget {
  const WaitingForModelRow({super.key});

  @override
  State<WaitingForModelRow> createState() => _WaitingForModelRowState();
}

class _WaitingForModelRowState extends State<WaitingForModelRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.textTertiary.withValues(
                          alpha:
                              0.25 +
                              0.75 *
                                  (0.5 +
                                      0.5 *
                                          math.sin(
                                            (_c.value * 2 * math.pi) - i * 0.8,
                                          )),
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '等待模型响应…',
            style: textTheme.labelSmall?.copyWith(color: colors.textTertiary),
          ),
        ],
      ),
    );
  }
}

class ToolMessageRow extends StatefulWidget {
  const ToolMessageRow({
    super.key,
    required this.item,
    required this.sessionId,
    this.onOpenSubagent,
  });

  final ToolChatItem item;
  final String sessionId;
  final ValueChanged<String>? onOpenSubagent;

  @override
  State<ToolMessageRow> createState() => _ToolMessageRowState();
}

class _ToolMessageRowState extends State<ToolMessageRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final (icon, label) = _toolVisual(item.name);
    final status = _statusLabel(item.status);
    final statusColor = _statusColor(item.status, colors);
    final argsMap = _decodeArgs(item.arguments);
    final args = _prettyJson(item.arguments);
    final result = item.resultText.trim();
    final images = [
      for (final part in item.resultParts)
        if (part is ImagePart) part.attachment,
    ];
    final command = argsMap?['command'] is String
        ? argsMap!['command'] as String
        : '';
    final description = argsMap?['description'] is String
        ? argsMap!['description'] as String
        : '';
    final timeout = _timeoutLabel(argsMap);
    final hasDetail = args.isNotEmpty || result.isNotEmpty || images.isNotEmpty;
    final summary = _summary(item, argsMap, description: description);
    final childId = _subagentId(item, argsMap);
    final showStatus = item.status != ToolStatus.succeeded;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppShape.sm),
              onTap: hasDetail ? () => setState(() => _open = !_open) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: colors.textTertiary),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            color: colors.textTertiary,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (childId != null && widget.onOpenSubagent != null) ...[
                      const SizedBox(width: 2),
                      Tooltip(
                        message: '打开子代理',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => widget.onOpenSubagent!(childId),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 3,
                            ),
                            child: Icon(
                              AppIcons.subagents,
                              size: 15,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (showStatus) ...[
                      const SizedBox(width: 6),
                      Text(
                        status,
                        style: textTheme.labelSmall?.copyWith(
                          color: statusColor,
                        ),
                      ),
                    ],
                    if (hasDetail) ...[
                      const SizedBox(width: 2),
                      Icon(
                        _open ? AppIcons.collapse : AppIcons.expand,
                        size: 12,
                        color: colors.textDisabled,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (item.status == ToolStatus.awaitingApproval)
            Padding(
              padding: const EdgeInsets.only(top: 1, left: 30),
              child: Text(
                '等待你的批准',
                style: textTheme.labelSmall?.copyWith(color: colors.warning),
              ),
            ),
          AnimatedSize(
            duration: AppMotion.quick,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.only(top: 4, left: 30, bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (command.isNotEmpty)
                          _DetailBlock(
                            title: '命令',
                            text: command,
                            trailingText: timeout,
                          )
                        else if (args.isNotEmpty)
                          _DetailBlock(title: '参数', text: args),
                        if (images.isNotEmpty)
                          ToolImagesPreview(
                            sessionId: widget.sessionId,
                            images: images,
                          ),
                        if (result.isNotEmpty)
                          _DetailBlock(title: '结果', text: result),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }

  static String? _subagentId(ToolChatItem item, Map<String, Object?>? args) {
    if (item.name == 'subagent' || item.name == 'subagent_fork') {
      final meta = item.meta;
      if (meta is Map &&
          meta['subagentId'] is String &&
          (meta['subagentId'] as String).isNotEmpty) {
        return meta['subagentId'] as String;
      }
      return RegExp(r'started subagent ([\w:.-]+)')
          .firstMatch(item.resultText)
          ?.group(1);
    }
    if (item.name == 'send_message' || item.name == 'interrupt_agent') {
      final id = args?['agent_id'] ?? args?['subagent_id'];
      return id is String && id.isNotEmpty ? id : null;
    }
    return null;
  }

  static Map<String, Object?>? _decodeArgs(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map<String, Object?> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String? _timeoutLabel(Map<String, Object?>? args) {
    final raw = args?['timeoutMs'];
    if (raw is num && raw > 0) {
      final seconds = (raw / 1000).round();
      return '超时 ${seconds >= 60 ? '${seconds ~/ 60} 分${seconds % 60 == 0 ? '' : ' ${seconds % 60} 秒'}' : '$seconds 秒'}';
    }
    return null;
  }

  static String _summary(
    ToolChatItem item,
    Map<String, Object?>? args, {
    String description = '',
  }) {
    if (args == null) return '';
    if (item.name == 'bash' || item.name == 'pwsh') {
      if (description.trim().isNotEmpty) {
        return maskSecrets(description.replaceAll(RegExp(r'\s+'), ' ').trim());
      }
      final command = args['command'];
      if (command is String && command.trim().isNotEmpty) {
        return maskSecrets(command.replaceAll(RegExp(r'\s+'), ' ').trim());
      }
      return '';
    }
    for (final key in [
      'file_path',
      'path',
      'pattern',
      'query',
      'description',
    ]) {
      final value = args[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.replaceAll(RegExp(r'\s+'), ' ').trim();
      }
    }
    return '';
  }

  static (IconData, String) _toolVisual(String name) => switch (name) {
    'bash' || 'pwsh' => (AppIcons.terminal, '运行'),
    'read' => (AppIcons.document, '读取'),
    'read_image' => (AppIcons.image, '查看图片'),
    'write' => (AppIcons.edit, '写入'),
    'edit' || 'str_replace_editor' => (AppIcons.edit, '编辑'),
    'grep' => (AppIcons.search, '搜索'),
    'glob' => (AppIcons.folderOpen, '查找'),
    'web_fetch' => (AppIcons.web, '打开网页'),
    'web_search' => (AppIcons.webSearch, '联网搜索'),
    'subagent' || 'send_message' => (AppIcons.subagents, '子代理'),
    'workflow' => (AppIcons.workflow, '工作流'),
    'skill' => (AppIcons.skill, '技能'),
    'todo_write' => (AppIcons.todo, '待办'),
    'ask_user_question' => (AppIcons.question, '向你提问'),
    _ => (AppIcons.tool, name),
  };

  static String _statusLabel(ToolStatus status) => switch (status) {
    ToolStatus.streaming => '准备参数',
    ToolStatus.running => '运行中',
    ToolStatus.awaitingApproval => '等待批准',
    ToolStatus.succeeded => '完成',
    ToolStatus.failed => '失败',
    ToolStatus.denied => '已拒绝',
    ToolStatus.cancelled => '已取消',
  };

  static Color _statusColor(ToolStatus status, DshColors colors) =>
      switch (status) {
        ToolStatus.streaming || ToolStatus.running => colors.info,
        ToolStatus.awaitingApproval => colors.warning,
        ToolStatus.succeeded => colors.success,
        ToolStatus.failed || ToolStatus.denied => colors.danger,
        ToolStatus.cancelled => colors.textDisabled,
      };

  static String _prettyJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    try {
      final decoded = jsonDecode(trimmed);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return trimmed;
    }
  }
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({
    required this.title,
    required this.text,
    this.trailingText,
  });

  final String title;
  final String text;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final safe = maskSecrets(text);
    final clipped = safe.length > 6000
        ? '${safe.substring(0, 6000)}\n…（已截断）'
        : safe;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              if (trailingText != null) ...[
                const Spacer(),
                Text(
                  trailingText!,
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.textDisabled,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 240),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.codeWellBg,
              borderRadius: BorderRadius.circular(AppShape.sm),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                clipped,
                style: AppType.monoSmall(color: colors.codeWellFg),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NoticeMessageRow extends StatelessWidget {
  const NoticeMessageRow({super.key, required this.item});

  final NoticeChatItem item;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final danger = item.kind == 'error' || item.kind == 'blocked';
    final warning =
        item.kind == 'aborted' ||
        item.kind == 'max-tokens' ||
        item.kind == 'interrupted';
    final color = danger
        ? colors.danger
        : (warning ? colors.warning : colors.textTertiary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(danger ? AppIcons.error : AppIcons.info, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: SelectableText(
              item.text,
              style: textTheme.labelSmall?.copyWith(color: color, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
