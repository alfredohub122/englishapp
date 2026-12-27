import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'app_icon.dart';

/// Chip horizontal usado nas categorias do feed e da biblioteca de sites.
class BrowseItCategoryPill extends StatelessWidget {
  const BrowseItCategoryPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
    this.icon,
    this.iconColor,
    this.outlined = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;
  final String? icon;
  final Color? iconColor;
  final bool outlined;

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
            border: outlined
                ? Border.all(
                    color: lineColor(context).withOpacity(selected ? .9 : .72),
                    width: selected ? 1.1 : .9,
                  )
                : null,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AppSvgIcon(
                  icon!,
                  size: compact ? 16 : 19,
                  color: iconColor ?? mainText(context).withOpacity(selected ? 1 : .82),
                ),
                SizedBox(width: compact ? 6 : 8),
              ],
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: TextStyle(
                  color: mainText(context).withOpacity(selected ? 1 : .82),
                  fontSize: compact ? 12.5 : 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Tabs de categoria sem pills: indicador inferior deslizante com a animação
/// padrão do TabBar do Flutter.
class BrowseItUnderlineTabs extends StatefulWidget {
  const BrowseItUnderlineTabs({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.displayLabels,
    this.height = 46,
    this.labelPadding = const EdgeInsets.symmetric(horizontal: 13),
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;
  final List<String>? displayLabels;
  final double height;
  final EdgeInsetsGeometry labelPadding;

  @override
  State<BrowseItUnderlineTabs> createState() => _BrowseItUnderlineTabsState();
}

class _BrowseItUnderlineTabsState extends State<BrowseItUnderlineTabs>
    with SingleTickerProviderStateMixin {
  late TabController _controller;

  int _indexFor(String value) {
    final index = widget.categories.indexOf(value);
    return index < 0 ? 0 : index;
  }

  @override
  void initState() {
    super.initState();
    _controller = TabController(
      length: widget.categories.length,
      initialIndex: _indexFor(widget.selected),
      vsync: this,
      animationDuration: const Duration(milliseconds: 280),
    );
    _controller.addListener(_handleIndexChanged);
  }

  @override
  void didUpdateWidget(covariant BrowseItUnderlineTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categories.length != widget.categories.length ||
        oldWidget.categories.join('\u0000') != widget.categories.join('\u0000')) {
      _controller.removeListener(_handleIndexChanged);
      _controller.dispose();
      _controller = TabController(
        length: widget.categories.length,
        initialIndex: _indexFor(widget.selected),
        vsync: this,
        animationDuration: const Duration(milliseconds: 280),
      );
      _controller.addListener(_handleIndexChanged);
    } else if (oldWidget.selected != widget.selected) {
      final target = _indexFor(widget.selected);
      if (_controller.index != target) _controller.animateTo(target);
    }
  }

  void _handleIndexChanged() {
    if (_controller.indexIsChanging) return;
    final index = _controller.index;
    if (index >= 0 && index < widget.categories.length &&
        widget.categories[index] != widget.selected) {
      widget.onSelected(widget.categories[index]);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleIndexChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: TabBar(
        controller: _controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        dividerColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        labelPadding: widget.labelPadding,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: accentColor(context), width: 2.6),
          insets: const EdgeInsets.symmetric(horizontal: 1),
        ),
        labelColor: mainText(context),
        unselectedLabelColor: mutedText(context),
        labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
        tabs: [for (var i = 0; i < widget.categories.length; i++) Tab(text: (widget.displayLabels != null && i < widget.displayLabels!.length) ? widget.displayLabels![i] : widget.categories[i])],
      ),
    );
  }
}


/// Seletor segmentado compacto com um único indicador deslizante contínuo.
/// A cápsula mantém a altura de 44 px e move o indicador em 280 ms, sem
/// usar fade para trocar a superfície selecionada.
class BrowseItSlidingTabs extends StatelessWidget {
  const BrowseItSlidingTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    this.height = 44,
    this.fontSize = 12.5,
    this.borderRadius = 14,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final double height;
  final double fontSize;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();

    final index = selectedIndex.clamp(0, labels.length - 1).toInt();
    final text = mainText(context);
    final muted = mutedText(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final track = isDark ? pillColor(context) : const Color(0xFFF0F1F3);
    final activeSurface = panelColor(context);
    final trackBorder = lineColor(context).withOpacity(isDark ? .28 : .95);
    final activeBorder = lineColor(context).withOpacity(isDark ? .34 : .9);

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: trackBorder, width: .8),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: const Cubic(0.22, 0.8, 0.25, 1),
                left: segmentWidth * index,
                top: 0,
                bottom: 0,
                width: segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: activeSurface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: activeBorder, width: .75),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (i != index) onSelected(i);
                        },
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            style: TextStyle(
                              color: i == index ? text : muted,
                              fontSize: fontSize,
                              fontWeight: i == index
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
