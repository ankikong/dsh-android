import 'package:flutter/material.dart';

/// 底部弹层的列表骨架：标题固定，列表自己滚动，弹层最高 70% 屏高。
///
/// 弹层默认最高只有屏幕的 9/16，列表一长就会 RenderFlex 溢出（debug 下是
/// 黄黑条纹，release 下是最后几项被裁掉）。调用方给 `showModalBottomSheet`
/// 传 `isScrollControlled: true`，这里的 70% 限高才会生效。
class ListSheet extends StatelessWidget {
  const ListSheet({
    super.key,
    required this.title,
    this.trailing,
    required this.children,
  });

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Row(
                children: [
                  Text(title, style: text.titleMedium),
                  const Spacer(),
                  ?trailing,
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
