// 连接探针：验证 vendored dsh_client 能对真实 dsh web 完成登录并列出会话。
// 用法：
//   dart run tool/probe.dart "dsh web: http://127.0.0.1:3080/?token=..."
// 凭据只用于本次进程，不写入磁盘。
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.trim().isEmpty) {
    stderr.writeln(
      '用法: dart run tool/probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."',
    );
    exitCode = 64;
    return;
  }
  final launch = DshLaunchUrl.tryParse(raw);
  if (launch == null) {
    stderr.writeln('无法解析启动地址（需要 http(s) URL + token query）');
    exitCode = 64;
    return;
  }
  stdout.writeln('连接 ${launch.baseUri} ...');
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  try {
    stdout.writeln('mux ready: ${client.mux.state.name}');
    final sessions = await client.listSessions();
    stdout.writeln('会话数: ${sessions.length}');
    for (final s in sessions.take(5)) {
      stdout.writeln(
        '- ${s.sessionId}  ${s.title ?? '(无标题)'}  running=${s.running}',
      );
    }
    try {
      final models = await client.listModels();
      stdout.writeln(
        '模型目录: ${models.groups.length} 个 provider, ${models.models.length} 个模型',
      );
    } on DshHttpException catch (e) {
      if (e.statusCode != 404) rethrow;
      final value = await client.rpc.call('models/catalog');
      final models = ModelCatalog.fromJson(value);
      stdout.writeln(
        '模型目录(models/catalog): ${models.groups.length} 个 provider, ${models.models.length} 个模型',
      );
    }
    try {
      final section = await client.settingsSection('ui-conversation');
      stdout.writeln('busyEnter: ${section?.value['busyEnter'] ?? '(未提供)'}');
    } on DshException catch (e) {
      stdout.writeln('busyEnter: 读取失败（${e.message}）');
    }
  } finally {
    await client.close();
  }
  exitCode = 0;
}
