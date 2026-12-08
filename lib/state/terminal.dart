import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart' show Terminal;

import 'connection.dart';

class TerminalState {
  const TerminalState({
    this.terminal,
    this.info,
    this.writable = false,
    this.connecting = true,
    this.error,
    this.ended = false,
  });

  final Terminal? terminal;
  final TerminalInfo? info;
  final bool writable;
  final bool connecting;
  final Object? error;
  final bool ended;
}

/// 一个会话的终端：列出/创建 PTY → attach → 快照/输出帧。
///
/// 不保留页签列表；本期只恢复第一个可运行终端，没有就新建一个。离开页面
/// 只 detach，PTY 继续在主机上运行。
class TerminalController extends Notifier<TerminalState> {
  TerminalController(this.sessionId);

  final String sessionId;

  TerminalAttachment? _attachment;
  StreamSubscription<TerminalFrame>? _frames;
  bool _started = false;

  @override
  TerminalState build() {
    final conn = ref.watch(connectionProvider).value;
    ref.onDispose(() {
      unawaited(_detach());
    });
    if (conn == null) {
      return const TerminalState(connecting: false, error: '未连接主机');
    }
    if (!_started) {
      _started = true;
      unawaited(Future<void>.microtask(_connect));
    }
    return const TerminalState();
  }

  DshClient? get _client => ref.read(connectionProvider).value?.client;

  Future<void> _connect() async {
    final client = _client;
    if (client == null || !ref.mounted) return;
    state = const TerminalState();
    try {
      var infos = await client.listTerminals(sessionId);
      if (!ref.mounted) return;
      TerminalInfo? info = _pick(infos);
      if (info == null) {
        final id = newTerminalId();
        info = await client.createTerminal(
          sessionId,
          id: id,
          cols: 80,
          rows: 24,
        );
        if (!ref.mounted) return;
      }
      final environment = await client.terminalEnvironment(sessionId);
      if (!ref.mounted) return;
      final attachment = client.attachTerminal(
        sessionId,
        info.id,
        environment: environment,
      );
      _attachment = attachment;
      _frames = attachment.frames.listen(
        (frame) {
          if (!ref.mounted) return;
          switch (frame) {
            case TerminalSnapshot():
              final terminal = Terminal(maxLines: 10000);
              terminal.onOutput = (data) => attachment.write(data);
              terminal.onResize = (cols, rows, _, _) =>
                  attachment.resize(cols, rows);
              if (frame.screen.isNotEmpty) terminal.write(frame.screen);
              state = TerminalState(
                terminal: terminal,
                info: frame.info,
                writable: frame.writable,
                connecting: false,
              );
            case TerminalOutput(:final data):
              state.terminal?.write(data);
            case TerminalStatus(:final info, :final writable):
              state = TerminalState(
                terminal: state.terminal,
                info: info,
                writable: writable,
                connecting: false,
                ended: !info.running,
              );
            case TerminalAck():
              break;
          }
        },
        onError: (Object error, StackTrace _) {
          if (!ref.mounted) return;
          state = TerminalState(
            terminal: state.terminal,
            info: state.info,
            connecting: false,
            error: '终端连接中断：$error',
            ended: true,
          );
        },
        onDone: () {
          if (!ref.mounted) return;
          state = TerminalState(
            terminal: state.terminal,
            info: state.info,
            connecting: false,
            ended: true,
          );
        },
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = TerminalState(connecting: false, error: _friendly(e));
    }
  }

  static TerminalInfo? _pick(List<TerminalInfo> infos) {
    for (final t in infos) {
      if (t.running) return t;
    }
    return infos.isEmpty ? null : infos.first;
  }

  Future<void> write(String data) async {
    final attachment = _attachment;
    if (attachment == null || !attachment.writable) return;
    attachment.write(data);
  }

  Future<void> paste(String text) => write(text);

  Future<void> closeTerminal() async {
    final client = _client;
    final info = state.info;
    if (client == null || info == null) return;
    try {
      await client.closeTerminal(sessionId, info.id);
      await _detach();
      if (!ref.mounted) return;
      state = TerminalState(
        terminal: state.terminal,
        info: info,
        connecting: false,
        ended: true,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = TerminalState(
        terminal: state.terminal,
        info: info,
        connecting: false,
        error: '关闭终端失败：$e',
      );
    }
  }

  Future<void> reconnect() async {
    await _detach();
    if (!ref.mounted) return;
    await _connect();
  }

  Future<void> _detach() async {
    await _frames?.cancel();
    _frames = null;
    await _attachment?.close();
    _attachment = null;
  }

  String _friendly(Object e) {
    if (e is DshRemoteException) {
      return switch (e.code) {
        'terminal/limit' => '终端数量已达上限，先关闭一个再试。',
        'terminal/unavailable' => '主机没有可用的终端服务。',
        _ => '终端不可用：${e.message}',
      };
    }
    if (e is DshHttpException && e.statusCode == 404) return '主机不支持终端。';
    return '终端连接失败：$e';
  }
}

final terminalProvider = NotifierProvider.autoDispose
    .family<TerminalController, TerminalState, String>(TerminalController.new);
