import 'package:dsh_client/dsh_client.dart' show Workspace;
import 'package:flutter/material.dart';

import '../common/sheet_list.dart';
import '../theme/theme.dart';

/// [showWorkspacePicker] 里「空白会话」的返回值。
const blankWorkspaceChoice = '__blank__';

/// 新建会话时选择工作区的底部弹层。
///
/// 取消返回 `null`，空白会话返回 [blankWorkspaceChoice]，其余是工作区 id。
Future<String?> showWorkspacePicker(
  BuildContext context,
  List<Workspace> workspaces,
) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => WorkspacePickerSheet(workspaces: workspaces),
  );
}

class WorkspacePickerSheet extends StatelessWidget {
  const WorkspacePickerSheet({super.key, required this.workspaces});

  final List<Workspace> workspaces;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return ListSheet(
      title: '新建会话',
      trailing: Text(
        '选择工作区',
        style: text.labelSmall?.copyWith(color: colors.textTertiary),
      ),
      children: [
        ListTile(
          leading: const Icon(AppIcons.chat),
          title: const Text('空白会话'),
          subtitle: const Text('不绑定工作区'),
          onTap: () => Navigator.of(context).pop(blankWorkspaceChoice),
        ),
        for (final ws in workspaces)
          ListTile(
            leading: const Icon(AppIcons.folderOpen),
            title: Text(ws.title.isEmpty ? ws.path : ws.title),
            subtitle: Text(
              ws.path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => Navigator.of(context).pop(ws.workspaceId),
          ),
      ],
    );
  }
}
