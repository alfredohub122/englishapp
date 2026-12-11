import 'package:flutter/material.dart';

/// Switch compacto com deslocamento progressivo e expansão do thumb ao ativar.
class M3ExpressiveSwitch extends StatelessWidget {
  const M3ExpressiveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  static const Color _activeColor = Color(0xFF007AFF);
  static const Color _inactiveColor = Color(0xFFCCCCCC);
  static const Duration _duration = Duration(milliseconds: 360);
  static const Curve _curve = Curves.easeInOutCubicEmphasized;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: SizedBox(
          width: 50,
          height: 30,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 8,
                height: 14,
                child: AnimatedContainer(
                  duration: _duration,
                  curve: _curve,
                  decoration: BoxDecoration(
                    color: value ? _activeColor : _inactiveColor,
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
              ),
              AnimatedPositioned(
                duration: _duration,
                curve: _curve,
                left: value ? 16 : 0,
                top: 1,
                width: value ? 34 : 26,
                height: 26,
                child: AnimatedContainer(
                  duration: _duration,
                  curve: _curve,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(.22),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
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
