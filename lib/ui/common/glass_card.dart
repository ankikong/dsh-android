import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 躺在页面上的半透明卡片（不模糊），用于表单、错误说明、设置分组。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = AppShape.radiusLg,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context) => GlassSurface(
    tier: GlassTier.card,
    borderRadius: borderRadius,
    padding: padding,
    // ListTile/InkWell 需要在卡片内部找到 Material 祖先，否则 debug 下会报
    // “background color or ink splashes may be invisible”。
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// 顶部的小标题（eyebrow）。
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppType.eyebrow(color: color ?? DshColors.of(context).textTertiary),
  );
}
