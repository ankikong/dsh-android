import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/theme.dart';

/// 聊天正文 Markdown。使用 gpt_markdown 的渲染器，颜色/字体接 dsh-Go 令牌。
class MarkdownView extends StatelessWidget {
  const MarkdownView({super.key, required this.text, this.streaming = false});

  final String text;
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final textTheme = theme.textTheme;
    final body = AppType.chatBody(context);
    final data = GptMarkdownThemeData(
      brightness: theme.brightness,
      highlightColor: colors.codeWellHeader,
      h1: textTheme.headlineLarge,
      h2: textTheme.headlineMedium,
      h3: textTheme.headlineSmall,
      h4: textTheme.titleLarge,
      h5: textTheme.titleMedium,
      h6: textTheme.titleSmall,
      linkColor: theme.colorScheme.primary,
      linkHoverColor: theme.colorScheme.primary.withValues(alpha: 0.8),
      inlineCode: InlineCodeStyle(
        fontFamily: AppType.monoFamily,
        fontFamilyFallback: AppType.monoFallback,
        backgroundColor: colors.codeWellBg,
        color: colors.codeWellFg,
        borderColor: colors.codeWellBorder,
        borderRadius: const Radius.circular(AppShape.xs),
      ),
      styleSheet: GptMarkdownStyleSheet(
        blockSpacing: 10,
        codeBlock: CodeBlockStyle(
          backgroundColor: colors.codeWellBg,
          borderColor: colors.codeWellBorder,
          textColor: colors.codeWellFg,
          fontFamily: AppType.monoFamily,
          fontSize: 13,
          borderRadius: const Radius.circular(AppShape.md),
          copyLabel: '复制代码',
          copiedLabel: '已复制',
        ),
      ),
    );
    return GptMarkdownTheme(
      gptThemeData: data,
      child: GptMarkdown(
        text,
        style: body,
        isStreaming: streaming,
        animation: GptMarkdownAnimation.none,
        blockAnimation: GptMarkdownBlockAnimation.none,
        onLinkTap: (url, title) => _open(context, url),
      ),
    );
  }

  Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开链接')));
    }
  }
}
