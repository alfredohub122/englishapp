import 'dart:async';

import 'package:flutter/material.dart';

/// Reveals a single page element in a short staggered sequence whenever its
/// parent tab becomes active. Keeps the child's layout unchanged.
class StaggeredTabItem extends StatefulWidget {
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
  State<StaggeredTabItem> createState() => _StaggeredTabItemState();
}

class _StaggeredTabItemState extends State<StaggeredTabItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _offset = Tween<Offset>(
      begin: const Offset(0, .055),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(covariant StaggeredTabItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || oldWidget.index != widget.index) {
      if (widget.active) {
        _reveal();
      } else {
        _generation++;
        _controller.stop();
        _controller.value = 0;
      }
    }
  }

  void _reveal() {
    final generation = ++_generation;
    _controller.stop();
    _controller.value = 0;
    final milliseconds = (widget.delayStep.inMilliseconds * widget.index)
        .clamp(0, 320);
    unawaited(Future<void>.delayed(Duration(milliseconds: milliseconds)).then((_) {
      if (!mounted || generation != _generation || !widget.active) return;
      _controller.forward();
    }));
  }

  @override
  void dispose() {
    _generation++;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _offset, child: widget.child),
      );
}
