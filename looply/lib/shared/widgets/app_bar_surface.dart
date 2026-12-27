import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Solid Material surface shared by standard and pinned AppBars.
/// The name remains for compatibility with existing screen imports.
class FrostedAppBarBackground extends StatelessWidget {
  const FrostedAppBarBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pageBg(context),
        border: Border(
          bottom: BorderSide(
            color: lineColor(context).withOpacity(.45),
            width: .6,
          ),
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// Reserves the same vertical space occupied by a standard primary AppBar.
/// This keeps the original body position unchanged below the solid AppBar.
class FrostedAppBarBody extends StatelessWidget {
  const FrostedAppBarBody({
    super.key,
    required this.toolbarHeight,
    this.bottomHeight = 0,
    required this.child,
  });

  final double toolbarHeight;
  final double bottomHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).viewPadding.top;

    return Padding(
      padding: EdgeInsets.only(
        top: topInset + toolbarHeight + bottomHeight,
      ),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: child,
      ),
    );
  }
}
