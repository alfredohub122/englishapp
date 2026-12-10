import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'material_symbols.dart';

class LooplyPopupAction<T> {
  const LooplyPopupAction({required this.value, required this.label, required this.icon});
  final T value;
  final String label;
  final IconData icon;
}

/// Menu contextual convertido exclusivamente em Paper Sheet.
class LooplyPopupMenuButton<T> extends StatelessWidget {
  const LooplyPopupMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
    this.tooltip = 'Mais opções',
    this.icon = AppIcons.dotsThreeVertical,
    this.iconColor,
    this.menuWidth = 252,
  });

  final List<LooplyPopupAction<T>> actions;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final IconData icon;
  final Color? iconColor;
  final double menuWidth;

  Future<void> _openSheet(BuildContext context) async {
    if (actions.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.38),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 230),
      ),
      builder: (sheetContext) => Material(
        color: popupSurfaceColor(sheetContext),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lineColor(sheetContext).withOpacity(.65), width: .8),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: mutedText(sheetContext).withOpacity(.45),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 11),
                for (final action in actions)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: AppMaterialIcon(action.icon, size: 21, color: mutedText(sheetContext)),
                    title: Text(
                      action.label,
                      style: TextStyle(color: mainText(sheetContext), fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onSelected(action.value);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: IconButton(
          onPressed: () => _openSheet(context),
          visualDensity: VisualDensity.compact,
          tooltip: tooltip,
          icon: AppMaterialIcon(icon, size: 23, color: iconColor ?? mainText(context)),
        ),
      );
}
