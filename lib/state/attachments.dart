import 'dart:typed_data';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

class ToolImageKey {
  const ToolImageKey(this.sessionId, this.attachment);

  final String sessionId;
  final ImageAttachment attachment;

  @override
  bool operator ==(Object other) =>
      other is ToolImageKey &&
      other.sessionId == sessionId &&
      other.attachment == attachment;

  @override
  int get hashCode => Object.hash(sessionId, attachment);
}

/// Durable image bytes referenced by a tool result (`session/attachment`).
final toolImageProvider = FutureProvider.autoDispose
    .family<Uint8List, ToolImageKey>((ref, key) async {
      final client = ref.watch(connectionProvider).value?.client;
      if (client == null) throw StateError('未连接主机');
      final result = await client.attachment(key.sessionId, key.attachment);
      return result.bytes;
    });
