import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/hosts.dart';
import '../../state/sessions.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';
import 'host_form.dart';

/// 首次启动/没有主机时的落地页。
class WelcomePage extends ConsumerWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final colors = DshColors.of(context);
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 36, 20, 32),
            child: ReadingColumn(
              maxWidth: 460,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Brand(),
                  const SizedBox(height: 36),
                  GlassCard(
                    borderRadius: AppShape.radiusXl,
                    child: HostForm(
                      onSubmit: (submission) async {
                        await ref
                            .read(hostsProvider.notifier)
                            .add(
                              name: submission.name ?? submission.baseUri.host,
                              baseUri: submission.baseUri,
                              token: submission.token,
                            );
                        ref.read(selectedSessionProvider.notifier).clear();
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        AppIcons.verified,
                        size: 14,
                        color: colors.textDisabled,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'token 只保存在本机安全存储，不写入日志。',
                          style: text.labelSmall?.copyWith(
                            color: colors.textDisabled,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(
                AppIcons.command,
                size: 26,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Text('DSH', style: AppType.wordmark(size: 24)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.infoContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '远程',
                style: text.labelSmall?.copyWith(color: colors.onInfoContainer),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('把 Harness 带到手机上', style: AppType.display(size: 30)),
        const SizedBox(height: 10),
        Text(
          '输入你自己主机上的 dsh web 地址，直连会话、工具与工作区。没有本地引擎，也没有多余权限。',
          style: text.bodyMedium?.copyWith(
            color: colors.textTertiary,
            height: 1.65,
          ),
        ),
      ],
    );
  }
}
