import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../app_info.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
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
                    Text('关于', style: text.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                AppIcons.command,
                                size: 30,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(appDisplayName, style: text.headlineSmall),
                                Text(
                                  '版本 $appVersion',
                                  style: text.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('只连远程 dsh web', style: text.titleSmall),
                              const SizedBox(height: 6),
                              Text(
                                '地址和 token 由你填写；没有本地引擎、SSH、中继、手机操控、语音或联网搜索。'
                                '消息、工具调用、文件和终端都在你的主机上处理。',
                                style: text.bodySmall?.copyWith(
                                  color: colors.textTertiary,
                                  height: 1.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        GlassCard(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            children: [
                              ListTile(
                                leading: const Icon(AppIcons.document),
                                title: const Text('第三方声明'),
                                subtitle: const Text('dsh_client / 字体 / 主题来源'),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const ThirdPartyNoticesPage(),
                                  ),
                                ),
                              ),
                              ListTile(
                                leading: const Icon(AppIcons.redacted),
                                title: const Text('开源许可'),
                                subtitle: const Text('Flutter 与依赖许可'),
                                onTap: () => showLicensePage(
                                  context: context,
                                  applicationName: appDisplayName,
                                  applicationVersion: appVersion,
                                  applicationLegalese: 'AGPL-3.0',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '本项目是非官方客户端，与 DeepSeek、dsh-Go 上游没有隶属关系。',
                          style: text.labelSmall?.copyWith(
                            color: colors.textDisabled,
                          ),
                        ),
                      ],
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

class ThirdPartyNoticesPage extends StatelessWidget {
  const ThirdPartyNoticesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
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
                    Text('第三方声明', style: text.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<String>(
                  future: rootBundle.loadString(
                    'assets/licenses/THIRD_PARTY_NOTICES.md',
                  ),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colors.codeWellBg,
                              borderRadius: BorderRadius.circular(AppShape.md),
                            ),
                            child: SelectionArea(
                              child: Text(
                                snapshot.data!,
                                style: text.bodySmall?.copyWith(
                                  color: colors.codeWellFg,
                                  height: 1.6,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
