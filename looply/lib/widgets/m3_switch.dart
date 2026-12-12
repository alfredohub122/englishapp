
import 'package:flutter/material.dart';

/// Switch compacto fiel ao design HTML original.
class M3ExpressiveSwitch extends StatefulWidget {
  const M3ExpressiveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<M3ExpressiveSwitch> createState() =>
      _M3ExpressiveSwitchState();
}

class _M3ExpressiveSwitchState extends State<M3ExpressiveSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _checkController;
  late final Animation<double> _checkAnimation;

  bool _pressed = false;
  bool _showCheck = false;
  int _animationGeneration = 0;

  static const Color _activeColor = Color(0xFF007AFF);
  static const Color _inactiveColor = Color(0xFFE9E9EB);

  static const Duration _trackDuration =
      Duration(milliseconds: 300);

  static const Duration _positionDuration =
      Duration(milliseconds: 350);

  static const Duration _knobDuration =
      Duration(milliseconds: 150);

  static const Curve _bounceCurve =
      Cubic(0.34, 1.3, 0.4, 1);

  @override
  void initState() {
    super.initState();

    _showCheck = widget.value;

    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: widget.value ? 1 : 0,
    );

    _checkAnimation = CurvedAnimation(
      parent: _checkController,
      curve: Curves.ease,
    );
  }

  @override
  void didUpdateWidget(covariant M3ExpressiveSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.value != widget.value) {
      _animateCheck(widget.value);
    }
  }

  void _animateCheck(bool enabled) {
    final generation = ++_animationGeneration;

    if (!enabled) {
      _showCheck = false;
      _checkController.reverse();
      return;
    }

    // O HTML original inicia o desenho do check após 100ms.
    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted ||
          generation != _animationGeneration ||
          !widget.value) {
        return;
      }

      setState(() => _showCheck = true);
      _checkController.forward();
    });
  }

  void _setPressed(bool pressed) {
    if (_pressed != pressed) {
      setState(() => _pressed = pressed);
    }
  }

  @override
  void dispose() {
    _checkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.value;

    return Semantics(
      toggled: enabled,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: () => widget.onChanged(!enabled),
        child: SizedBox(
          width: 44,
          height: 24,
          child: AnimatedContainer(
            duration: _trackDuration,
            curve: Curves.ease,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: enabled ? _activeColor : _inactiveColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox(
              width: 40,
              height: 20,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedPositioned(
                    duration: _positionDuration,
                    curve: _bounceCurve,
                    left: enabled
                        ? (_pressed ? 16 : 20)
                        : 0,
                    top: _pressed ? -0.5 : 0,
                    child: AnimatedContainer(
                      duration: _knobDuration,
                      curve: Curves.ease,
                      width: _pressed ? 24 : 20,
                      height: _pressed ? 21 : 20,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        gradient: const LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [
                            Color(0xFFFFFFFF),
                            Color(0xFFF2F2F2),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.18),
                            offset: const Offset(0, 2),
                            blurRadius: 5,
                          ),
                          BoxShadow(
                            color: Colors.black.withOpacity(0.12),
                            offset: const Offset(0, 1),
                            blurRadius: 1,
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Brilho interno do botão.
                          Positioned(
                            top: 1,
                            left: 4,
                            right: 4,
                            child: Container(
                              height: 1,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.9),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),

                          // Ícone de confirmação.
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 100),
                            opacity: _showCheck ? 1 : 0,
                            child: AnimatedBuilder(
                              animation: _checkAnimation,
                              builder: (context, child) {
                                return CustomPaint(
                                  size: const Size(12, 12),
                                  painter: _SwitchIconPainter(
                                    type: _SwitchIconType.check,
                                    progress: _checkAnimation.value,
                                  ),
                                );
                              },
                            ),
                          ),

                          // Ícone negativo.
                          AnimatedOpacity(
                            duration: _knobDuration,
                            opacity: enabled ? 0 : 1,
                            child: const CustomPaint(
                              size: Size(12, 12),
                              painter: _SwitchIconPainter(
                                type: _SwitchIconType.minus,
                                progress: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _SwitchIconType {
  check,
  minus,
}

/// Desenha os mesmos caminhos SVG utilizados no HTML.
class _SwitchIconPainter extends CustomPainter {
  const _SwitchIconPainter({
    required this.type,
    required this.progress,
  });

  final _SwitchIconType type;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();

    if (type == _SwitchIconType.check) {
      path
        ..moveTo(3, 8.5)
        ..lineTo(6.5, 12)
        ..lineTo(13, 4.5);
    } else {
      path
        ..moveTo(3, 8)
        ..lineTo(13, 8);
    }

    final paint = Paint()
      ..color = type == _SwitchIconType.check
          ? const Color(0xFF007AFF)
          : const Color(0xFF8E8E93)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();

    // ViewBox SVG original: 16 × 16.
    // Dimensão apresentada: 12 × 12.
    canvas.scale(size.width / 16, size.height / 16);

    if (type == _SwitchIconType.check) {
      for (final metric in path.computeMetrics()) {
        final visiblePath = metric.extractPath(
          0,
          metric.length * progress.clamp(0.0, 1.0),
        );

        canvas.drawPath(visiblePath, paint);
      }
    } else {
      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SwitchIconPainter oldDelegate) {
    return oldDelegate.type != type ||
        oldDelegate.progress != progress;
  }
}
