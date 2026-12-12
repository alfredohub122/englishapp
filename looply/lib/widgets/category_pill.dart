import 'package:flutter/material.dart';

import '../theme.dart';

/// Chip horizontal usado nas categorias do feed e da biblioteca de sites.
class BrowseItCategoryPill extends StatelessWidget {
  const BrowseItCategoryPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 210),
          curve: Curves.easeInOutCubic,
          height: compact ? 32 : 38,
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 15),
          decoration: BoxDecoration(
            color: selected ? pillColor(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          alignment: Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              color: mainText(context).withOpacity(selected ? 1 : .82),
              fontSize: compact ? 12.5 : 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }
}
