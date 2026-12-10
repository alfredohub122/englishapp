import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Anel rotativo com gradiente e ponto superior, reproduzindo o loader pedido.
class BrowseItLoader extends StatefulWidget {
  const BrowseItLoader({
    super.key,
    this.size = 48,
    this.strokeWidth = 5,
    this.color = const Color(0xFF007AFF),
  });

  final double size;
  final double strokeWidth;
  final Color color;

  @override
  State<BrowseItLoader> createState() => _BrowseItLoaderState();
}

class _BrowseItLoaderState extends State<BrowseItLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation;

  @override
  void initState() {
    super.initState();
    _rotation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dotSize = widget.strokeWidth;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _rotation,
        builder: (context, _) => Transform.rotate(
          angle: -math.pi * 2 * _rotation.value,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _LoaderRingPainter(
                    color: widget.color,
                    strokeWidth: widget.strokeWidth,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: (widget.size - dotSize) / 2,
                child: Container(
                  width: dotSize,
                  height: dotSize,
                  decoration: BoxDecoration(
                    color: widget.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoaderRingPainter extends CustomPainter {
  const _LoaderRingPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: <Color>[Colors.transparent, color],
        stops: const <double>[0, 1],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _LoaderRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}
