import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Translucent, blurred surface used by every pinned and standard app bar.
///
/// The overlay tint keeps labels readable in both themes while the backdrop
/// filter softens scrolling content moving underneath the toolbar.
class FrostedAppBarBackground extends StatelessWidget {
  const FrostedAppBarBackground({
    super.key,
    this.blurSigma = 24,
  });

  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = pageBg(context);
    final divider = lineColor(context);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background.withOpacity(dark ? .74 : .78),
            border: Border(
              bottom: BorderSide(
                color: divider.withOpacity(dark ? .28 : .38),
                width: .6,
              ),
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Keeps the first body item below a transparent, overlaying app bar.
///
/// The body itself remains scrollable through this top spacer, allowing its
/// content to move behind the blurred toolbar. Existing SafeArea widgets inside
/// [child] have their top padding removed because this widget already accounts
/// for the status-bar and toolbar heights.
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
