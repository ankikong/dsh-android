import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../client/web_host.dart';
import '../../state/connection.dart';
import '../../state/hosts.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';
import 'host_form.dart';

class HostAddPage extends ConsumerWidget {
  const HostAddPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _HostPageScaffold(
      title: '添加主机',
      child: HostForm(
        onSubmit: (submission) async {
          await ref
              .read(hostsProvider.notifier)
              .add(
                name: submission.name ?? submission.baseUri.host,
                baseUri: submission.baseUri,
                token: submission.token,
                headers: submission.headers,
              );
          if (context.mounted) Navigator.of(context).pop();
        },
      ),
    );
  }
}

class HostEditPage extends ConsumerStatefulWidget {
  const HostEditPage({super.key, required this.host});

  final WebHost host;

  @override
  ConsumerState<HostEditPage> createState() => _HostEditPageState();
}

class _HostEditPageState extends ConsumerState<HostEditPage> {
  @override
  Widget build(BuildContext context) {
    return _HostPageScaffold(
      title: '编辑主机',
      child: HostForm(
        initialAddress: widget.host.url,
        initialName: widget.host.name,
        hostId: widget.host.id,
        submitLabel: '保存',
        onSubmit: (submission) async {
          final changed = submission.baseUri.toString() != widget.host.url;
          await ref
              .read(hostsProvider.notifier)
              .update(
                widget.host.copyWith(
                  url: submission.address,
                  name: submission.name ?? widget.host.name,
                ),
                token: submission.token,
                headers: submission.headers,
                addressChanged: changed,
              );
          final active = ref.read(hostsProvider).activeId == widget.host.id;
          if (!changed && active) {
            ref.read(connectionProvider.notifier).retry();
          }
          if (context.mounted) Navigator.of(context).pop();
        },
      ),
    );
  }
}

class _HostPageScaffold extends StatelessWidget {
  const _HostPageScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(AppIcons.back),
                    ),
                    const SizedBox(width: 4),
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  child: ReadingColumn(
                    maxWidth: 460,
                    child: GlassCard(
                      borderRadius: AppShape.radiusXl,
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
