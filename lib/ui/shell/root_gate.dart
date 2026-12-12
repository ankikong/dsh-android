import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../client/web_host.dart';

import '../../client/connection.dart';
import '../../state/connection.dart';
import '../../state/hosts.dart';
import '../../state/notifications.dart';
import '../../state/sessions.dart';
import '../hosts/connection_pages.dart';
import '../hosts/welcome_page.dart';
import 'home_shell.dart';

/// 应用落地判定：无主机 → 欢迎页；有主机 → 连接中/错误/主壳。
class RootGate extends ConsumerStatefulWidget {
  const RootGate({super.key});

  @override
  ConsumerState<RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<RootGate>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(connectionProvider.notifier).reconnectNow();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<WebHost?>(activeHostProvider, (previous, next) {
      if (previous?.id != next?.id) {
        // 会话选择由 selectedSessionProvider 按主机 id 自己恢复/清空；
        // 这里只复位侧栏的目录筛选。
        ref.read(sessionDirectoryFilterProvider.notifier).clear();
      }
    });
    ref.watch(notificationsProvider);
    final hosts = ref.watch(hostsProvider);
    final active = hosts.active;
    if (active == null) return const WelcomePage();

    final connection = ref.watch(connectionProvider);
    return connection.when(
      data: (value) => value == null ? const WelcomePage() : const HomeShell(),
      loading: () => const ConnectingPage(),
      error: (error, _) => ConnectionErrorPage(
        failure: error is ConnectionFailure
            ? error
            : ConnectionFailure(
                ConnectionFailureKind.other,
                '连接失败',
                detail: '$error',
              ),
      ),
    );
  }
}
