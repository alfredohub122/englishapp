import 'package:flutter/widgets.dart';

/// Compatibility wrapper for page content in the primary navigation.
/// Switching between Home, Tools and Profile is intentionally immediate.
/// The tabs-grid Container Transform is implemented separately and is untouched.
class StaggeredTabItem extends StatelessWidget {
  const StaggeredTabItem({
    super.key,
    required this.active,
    required this.index,
    required this.child,
    this.delayStep = const Duration(milliseconds: 42),
    this.duration = const Duration(milliseconds: 280),
  });

  final bool active;
  final int index;
  final Widget child;
  final Duration delayStep;
  final Duration duration;

  @override
  Widget build(BuildContext context) => child;
}
