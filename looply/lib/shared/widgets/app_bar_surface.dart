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

/// Compatibility wrapper for screens migrated to the normal Scaffold layout.
/// The Scaffold reserves the status-bar inset and AppBar height automatically;
/// this widget must not add another top offset or the body will be displaced.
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
  Widget build(BuildContext context) => child;
}
