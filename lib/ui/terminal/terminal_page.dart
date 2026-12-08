import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart'
    show TerminalView, TerminalTheme, TerminalStyle;

import '../../state/terminal.dart';
import '../common/backdrop.dart';
import '../theme/theme.dart';

class TerminalPage extends ConsumerWidget {
  const TerminalPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(terminalProvider(sessionId));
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
                          Text(
                            state.info?.title ?? '终端',
                            style: text.titleSmall,
                          ),
                          Text(
                            _status(state),
                            style: text.labelSmall?.copyWith(
                              color: colors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '重新连接',
                      onPressed: state.connecting
                          ? null
                          : () => ref
                                .read(terminalProvider(sessionId).notifier)
                                .reconnect(),
                      icon: const Icon(AppIcons.refresh, size: 20),
                    ),
                    IconButton(
                      tooltip: '关闭终端',
                      onPressed: state.info == null
                          ? null
                          : () => _close(context, ref),
                      icon: const Icon(AppIcons.close, size: 20),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.codeWellBg,
                      borderRadius: BorderRadius.circular(AppShape.lg),
                      border: Border.all(color: colors.codeWellBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _TerminalBody(state: state, sessionId: sessionId),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _status(TerminalState state) {
    if (state.connecting) return '连接中…';
    if (state.error != null) return '${state.error}';
    if (state.ended) return '已结束';
    if (state.writable) return '可输入';
    return '只读（另一个客户端持有输入权）';
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('关闭终端？'),
        content: const Text('会结束主机上的这个 shell 进程。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(terminalProvider(sessionId).notifier).closeTerminal();
    }
  }
}

class _TerminalBody extends ConsumerWidget {
  const _TerminalBody({required this.state, required this.sessionId});

  final TerminalState state;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = DshColors.of(context);
    final terminal = state.terminal;
    if (terminal == null) {
      if (state.connecting) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.terminal, size: 32, color: colors.textDisabled),
              const SizedBox(height: 12),
              Text(
                '${state.error ?? '终端还没有内容'}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textTertiary),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: TerminalView(
            terminal,
            theme: _theme(context, colors),
            textStyle: const TerminalStyle(
              fontSize: 13,
              fontFamily: AppType.monoFamily,
              fontFamilyFallback: AppType.monoFallback,
            ),
            backgroundOpacity: 0,
            padding: const EdgeInsets.all(8),
            autofocus: state.writable,
          ),
        ),
        _KeyBar(sessionId: sessionId, writable: state.writable && !state.ended),
      ],
    );
  }

  TerminalTheme _theme(BuildContext context, DshColors colors) => TerminalTheme(
    cursor: Theme.of(context).colorScheme.primary,
    selection: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
    foreground: colors.codeWellFg,
    background: colors.codeWellBg,
    black: const Color(0xFF1B1E24),
    red: const Color(0xFFE69089),
    green: const Color(0xFF8BCCA6),
    yellow: const Color(0xFFE6BD7C),
    blue: const Color(0xFF8CBDE8),
    magenta: const Color(0xFFC6A8E8),
    cyan: const Color(0xFF8FD4D0),
    white: const Color(0xFFE6E9F0),
    brightBlack: const Color(0xFF71747D),
    brightRed: const Color(0xFFF0A9A3),
    brightGreen: const Color(0xFFA6DFBB),
    brightYellow: const Color(0xFFF0CF9D),
    brightBlue: const Color(0xFFA9D0F2),
    brightMagenta: const Color(0xFFD8C1F0),
    brightCyan: const Color(0xFFADE4E1),
    brightWhite: const Color(0xFFFFFFFF),
    searchHitBackground: const Color(0x66FFE082),
    searchHitBackgroundCurrent: const Color(0xAAFFB300),
    searchHitForeground: const Color(0xFF111318),
  );
}

class _KeyBar extends ConsumerWidget {
  const _KeyBar({required this.sessionId, required this.writable});

  final String sessionId;
  final bool writable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = DshColors.of(context);
    final notifier = ref.read(terminalProvider(sessionId).notifier);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.codeWellBorder)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        children: [
          _Key(
            label: 'Esc',
            enabled: writable,
            onTap: () => notifier.write('\x1b'),
          ),
          _Key(
            label: 'Tab',
            enabled: writable,
            onTap: () => notifier.write('\t'),
          ),
          _Key(
            label: 'Ctrl-C',
            enabled: writable,
            onTap: () => notifier.write('\x03'),
          ),
          _Key(
            label: '↑',
            enabled: writable,
            onTap: () => notifier.write('\x1b[A'),
          ),
          _Key(
            label: '↓',
            enabled: writable,
            onTap: () => notifier.write('\x1b[B'),
          ),
          const Spacer(),
          _Key(
            label: '粘贴',
            enabled: writable,
            onTap: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              final text = data?.text;
              if (text != null && text.isNotEmpty) await notifier.paste(text);
            },
          ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.enabled, required this.onTap});

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: TextButton(
        onPressed: enabled ? onTap : null,
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 34),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: colors.codeWellFg,
          disabledForegroundColor: colors.textDisabled,
          backgroundColor: colors.codeWellHeader,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppShape.xs),
          ),
        ),
        child: Text(
          label,
          style: AppType.monoSmall(
            color: enabled ? colors.codeWellFg : colors.textDisabled,
          ),
        ),
      ),
    );
  }
}
