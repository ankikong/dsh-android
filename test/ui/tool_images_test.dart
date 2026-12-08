import 'dart:convert';

import 'package:dsh_android/state/attachments.dart';
import 'package:dsh_android/ui/chat/tool_images.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

void main() {
  testWidgets('工具图片缩略图可打开全屏预览', (tester) async {
    const attachment = ImageAttachment(
      attachmentId: 'sha256:test',
      mediaType: 'image/png',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [toolImageProvider.overrideWith((ref, key) async => _png)],
        child: MaterialApp(
          theme: buildLightTheme(),
          home: const Scaffold(
            body: ToolImagesPreview(sessionId: 's1', images: [attachment]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
