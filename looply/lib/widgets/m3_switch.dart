import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'app_svg_icon.dart';

/// Switch compacto do BrowseIt; não herda o aspeto do Switch Material.
class M3ExpressiveSwitch extends StatelessWidget {
  const M3ExpressiveSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = accentColor(context);
    final inactive = lineColor(context).withOpacity(.75);
    return Semantics(
      toggled: value,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOutCubic,
          width: 48, height: 29, padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? active : inactive,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: value ? active : mutedText(context).withOpacity(.25), width: .8),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 190),
            curve: Curves.easeOutBack,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 190),
              width: 21, height: 21,
              decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF111315) : Colors.white, shape: BoxShape.circle),
              child: value ? Center(child: AppSvgIcon('check', size: 13, color: active)) : null,
            ),
          ),
        ),
      ),
    );
  }
}
