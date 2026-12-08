import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

/// 主机级模型目录。切换主机/重连后自动重读；失败由 UI 的 AsyncValue 展示。
///
/// DSH 0.2.1 用 `session/modelCatalog`（dsh_client 封装）；0.2.3-alpha.4 起改为
/// `models/catalog`。两者返回结构一致，这里对 404 做一次兼容回退。
final modelCatalogProvider = FutureProvider.autoDispose<ModelCatalog>((
  ref,
) async {
  final conn = ref.watch(connectionProvider).value;
  if (conn == null) throw StateError('未连接主机');
  try {
    return await conn.client.listModels();
  } on DshHttpException catch (e) {
    if (e.statusCode != 404) rethrow;
    final value = await conn.client.rpc.call('models/catalog');
    return ModelCatalog.fromJson(value);
  }
});
