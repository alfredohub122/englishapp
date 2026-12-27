import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Material 2-style indeterminate loader with a single rounded arc.
/// The arc grows and contracts through four timed phases while its orbit speed
/// changes between phases. It never morphs into another shape.
class BrowseItLoader extends StatefulWidget {
  const BrowseItLoader({
    super.key,
    this.size = 48,
    this.strokeWidth = 4,
    this.color,
  });

  final double size;
  final double strokeWidth;
  final Color? color;

  @override
  State<BrowseItLoader> createState() => _BrowseItLoaderState();
}

class _BrowseItLoaderState extends State<BrowseItLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1680),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the legacy color argument in the public constructor so existing
    // call sites remain source-compatible. The loader itself follows the app
    // theme consistently: white in dark mode and black in light mode.
    final effectiveColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _MaterialTwoArcPainter(
            progress: _controller.value,
            color: effectiveColor,
            strokeWidth: widget.strokeWidth,
          ),
        ),
      ),
    );
  }
}

class _MaterialTwoArcPainter extends CustomPainter {
  const _MaterialTwoArcPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strokeWidth <= 0) return;

    final phasePosition = (progress.clamp(0.0, 1.0) * 4).toDouble();
    final phase = phasePosition.floor().clamp(0, 3).toInt();
    final rawPhaseProgress = phasePosition - phase.toDouble();
    final phaseProgress = switch (phase) {
      0 => Curves.easeInOutCubic.transform(rawPhaseProgress),
      1 => Curves.fastOutSlowIn.transform(rawPhaseProgress),
      2 => Curves.easeInOutSine.transform(rawPhaseProgress),
      _ => Curves.easeOutCubic.transform(rawPhaseProgress),
    };

    final degrees = switch (phase) {
      0 => _lerp(34, 112, phaseProgress),
      1 => _lerp(112, 276, phaseProgress),
      2 => _lerp(276, 188, phaseProgress),
      _ => _lerp(188, 34, phaseProgress),
    };

    final turns = switch (phase) {
      0 => _lerp(0, .34, phaseProgress),
      1 => _lerp(.34, .66, phaseProgress),
      2 => _lerp(.66, .96, phaseProgress),
      _ => _lerp(.96, 2, phaseProgress),
    };

    final shortestSide = math.min(size.width, size.height).toDouble();
    final radius = math.max(0.0, (shortestSide - strokeWidth) / 2).toDouble();
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final startAngle = -math.pi / 2 + turns * math.pi * 2;
    final sweepAngle = degrees * math.pi / 180;
    canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
  }

  double _lerp(double begin, double end, double t) => begin + (end - begin) * t;

  @override
  bool shouldRepaint(covariant _MaterialTwoArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}
