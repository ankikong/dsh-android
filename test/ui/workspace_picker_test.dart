import 'package:dsh_android/ui/session/workspace_picker.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Workspace workspace(String id, String title, String path) =>
    Workspace(workspaceId: id, path: path, title: title, sessionIds: const []);

void main() {
  final workspaces = [
    for (var i = 0; i < 8; i++)
      workspace('ws-$i', '工作区 $i', '/data/src/workspace-$i'),
  ];

  testWidgets('工作区多时弹层限高并可滚动，不出现溢出', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  picked = await showWorkspacePicker(context, workspaces);
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('新建会话'), findsOneWidget);
    expect(find.text('空白会话'), findsOneWidget);
    expect(
      tester.getSize(find.byType(WorkspacePickerSheet)).height,
      lessThanOrEqualTo(800 * 0.7),
    );

    await tester.scrollUntilVisible(
      find.text('工作区 7'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('工作区 7'));
    await tester.pumpAndSettle();

    expect(picked, 'ws-7');
  });

  testWidgets('空白会话返回约定值', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  picked = await showWorkspacePicker(context, workspaces);
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('空白会话'));
    await tester.pumpAndSettle();

    expect(picked, blankWorkspaceChoice);
  });
}
