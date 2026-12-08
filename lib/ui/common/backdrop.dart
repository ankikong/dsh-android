import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 页面背景：竖向渐变 + 两团低透明度光晕（与 dsh-Go 的雾蓝玻璃一致）。
///
/// 光晕不接收指针事件，也不滚动；所有页面共用同一套令牌。
class DshBackdrop extends StatelessWidget {
  const DshBackdrop({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final surfaces = DshSurfaces.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [surfaces.backdropTop, surfaces.backdropBottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -180,
            right: -120,
            child: IgnorePointer(
              child: Container(
                width: 380,
                height: 380,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      surfaces.glowPrimary,
                      surfaces.glowPrimary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -220,
            left: -150,
            child: IgnorePointer(
              child: Container(
                width: 420,
                height: 420,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      surfaces.glowSecondary,
                      surfaces.glowSecondary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (padding == null)
            child
          else
            Padding(padding: padding!, child: child),
        ],
      ),
    );
  }
}

/// 页面级最大阅读宽度（平板/横屏居中）。
class ReadingColumn extends StatelessWidget {
  const ReadingColumn({
    super.key,
    required this.child,
    this.maxWidth = 460,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    ),
  );
}
