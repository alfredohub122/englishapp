import 'package:flutter/material.dart';

/// Switch Material 3 nativo com confirmação animada no polegar.
/// Mantém a mesma API para não exigir alterações nos ecrãs que o utilizam.
class M3ExpressiveSwitch extends StatelessWidget {
  const M3ExpressiveSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final activeTrack = isDark
        ? const Color(0xFFF2F2F7)
        : const Color(0xFF1C1C1E);
    final activeThumb = isDark
        ? const Color(0xFF1C1C1E)
        : Colors.white;
    final activeCheck = isDark
        ? Colors.white
        : const Color(0xFF1C1C1E);

    final inactiveTrack = isDark
        ? const Color(0xFF444448)
        : const Color(0xFFE5E5EA);
    final inactiveThumb = isDark
        ? const Color(0xFFBDBDC3)
        : const Color(0xFFFAFAFC);
    final inactiveOutline = isDark
        ? const Color(0xFF77777D)
        : const Color(0xFFBFC0C6);

    final switchTheme = Theme.of(context).copyWith(
      useMaterial3: true,
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return isDark
                ? const Color(0xFF77777D)
                : const Color(0xFFD1D1D6);
          }
          return states.contains(WidgetState.selected)
              ? activeThumb
              : inactiveThumb;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return isDark
                ? const Color(0xFF303034)
                : const Color(0xFFEDEDF0);
          }
          return states.contains(WidgetState.selected)
              ? activeTrack
              : inactiveTrack;
        }),
        trackOutlineColor:
            WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected) ||
              states.contains(WidgetState.disabled)) {
            return Colors.transparent;
          }
          return inactiveOutline;
        }),
        trackOutlineWidth:
            WidgetStateProperty.resolveWith<double?>((states) {
          return states.contains(WidgetState.selected) ? 0 : 1;
        }),
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          final overlay = isDark ? Colors.white : Colors.black;
          if (states.contains(WidgetState.pressed)) {
            return overlay.withValues(alpha: .10);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return overlay.withValues(alpha: .06);
          }
          return Colors.transparent;
        }),
        // O Switch M3 anima o thumb e o ícone em conjunto ao alternar o valor.
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>((states) {
          if (!states.contains(WidgetState.selected)) return null;
          return Icon(
            Icons.check_rounded,
            size: 15,
            color: activeCheck,
          );
        }),
      ),
    );

    return Theme(
      data: switchTheme,
      child: SizedBox(
        width: 48,
        height: 32,
        child: Center(
          child: Transform.scale(
            scale: .88,
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
  }
}
