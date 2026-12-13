import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/settings.dart';
import 'ui/shell/notification_tap_handler.dart';
import 'ui/shell/root_gate.dart';
import 'ui/theme/theme.dart';

class DshAndroidApp extends ConsumerWidget {
  const DshAndroidApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final accent = AppAccent.preset(settings.accentId);
    final light = buildLightTheme(
      accent: accent,
      glassBlur: settings.glassBlur,
      instantPages: settings.instantPages,
    );
    final dark = buildDarkTheme(
      accent: accent,
      glassBlur: settings.glassBlur,
      instantPages: settings.instantPages,
    );
    return MaterialApp(
      title: 'DSH 远程',
      debugShowCheckedModeBanner: false,
      // 中文单语：不提供语言切换，也不生成 ARB。
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: light,
      darkTheme: dark,
      themeMode: ref.watch(themeModeProvider),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: dshSystemOverlay(Theme.of(context).brightness),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const NotificationTapHandler(child: RootGate()),
    );
  }
}
