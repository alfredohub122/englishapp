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


/// Tabs de categoria sem pills: indicador inferior deslizante com a animação
/// padrão do TabBar do Flutter.
class BrowseItUnderlineTabs extends StatefulWidget {
  const BrowseItUnderlineTabs({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.height = 46,
    this.labelPadding = const EdgeInsets.symmetric(horizontal: 13),
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;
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
        tabs: [for (final category in widget.categories) Tab(text: category)],
      ),
    );
  }
}
