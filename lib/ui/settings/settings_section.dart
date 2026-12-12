import 'package:flutter/material.dart';

import '../common/glass_card.dart';

/// 设置类页面的分组小标题（eyebrow），与设置一级页保持同一套间距。
class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Eyebrow(text),
  );
}
