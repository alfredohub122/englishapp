import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_svg_icon.dart';
import 'material_symbols.dart';

class LooplyPopupAction<T> {
  const LooplyPopupAction({
    required this.value,
    required this.label,
    this.icon,
    this.svgIcon,
  });

  final T value;
  final String label;
  final IconData? icon;
  final String? svgIcon;
}

/// Menu contextual flutuante, ancorado ao botão e animado como o popup HTML.
class LooplyPopupMenuButton<T> extends StatefulWidget {
  const LooplyPopupMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
    this.tooltip = 'Mais opções',
    this.icon,
    this.iconColor,
    this.svgIcon = 'more-vertical',
    this.menuWidth = 180,
    this.buttonChild,
  });

  final List<LooplyPopupAction<T>> actions;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final IconData? icon;
  final Color? iconColor;
  final String svgIcon;
  final double menuWidth;
  final Widget? buttonChild;

  @override
  State<LooplyPopupMenuButton<T>> createState() =>
      _LooplyPopupMenuButtonState<T>();
}

class _LooplyPopupMenuButtonState<T> extends State<LooplyPopupMenuButton<T>> {
  OverlayEntry? _entry;

  void _togglePopup() {
    if (_entry != null) {
      _removePopup();
      return;
    }
    if (widget.actions.isEmpty) return;

    final overlay = Overlay.of(context, rootOverlay: true);
    final buttonBox = context.findRenderObject() as RenderBox?;
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (buttonBox == null || overlayBox == null || !buttonBox.attached) return;

    final topLeft = buttonBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final anchor = topLeft & buttonBox.size;
    _entry = OverlayEntry(
      builder: (overlayContext) => _LooplyPopupOverlay<T>(
        anchor: anchor,
        width: widget.menuWidth,
        actions: widget.actions,
        onSelected: widget.onSelected,
        onDismissed: _removePopup,
      ),
    );
    overlay.insert(_entry!);
  }

  void _removePopup() {
    final entry = _entry;
    _entry = null;
    entry?.remove();
    entry?.dispose();
  }

  @override
  void dispose() {
    _removePopup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: widget.buttonChild != null
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePopup,
              child: widget.buttonChild,
            )
          : IconButton(
              onPressed: _togglePopup,
              tooltip: widget.tooltip,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: widget.iconColor ?? mainText(context),
                highlightColor: pillColor(context).withOpacity(.75),
                hoverColor: pillColor(context),
                padding: const EdgeInsets.all(6),
                shape: const CircleBorder(),
              ),
              icon: AppSvgIcon(widget.svgIcon, size: 24, color: widget.iconColor ?? mainText(context)),
            ),
    );
  }
}

class _LooplyPopupOverlay<T> extends StatefulWidget {
  const _LooplyPopupOverlay({
    required this.anchor,
    required this.width,
    required this.actions,
    required this.onSelected,
    required this.onDismissed,
  });

  final Rect anchor;
  final double width;
  final List<LooplyPopupAction<T>> actions;
  final ValueChanged<T> onSelected;
  final VoidCallback onDismissed;

  @override
  State<_LooplyPopupOverlay<T>> createState() => _LooplyPopupOverlayState<T>();
}

class _LooplyPopupOverlayState<T> extends State<_LooplyPopupOverlay<T>>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _itemsController;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 150),
    );
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _scale = Tween<double>(begin: .90, end: 1).animate(curve);

    // Every option has its own staggered time window. This makes the menu
    // reveal its rows in a clear top-to-bottom cascade instead of fading all
    // labels at once when the surface appears.
    const itemDurationMs = 138;
    const itemStaggerMs = 19;
    final itemCount = widget.actions.length;
    final cascadeDurationMs = (itemDurationMs +
        math.max(0, itemCount - 1) * itemStaggerMs).toInt();
    _itemsController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: cascadeDurationMs),
    );

    _controller.forward();
    _itemsController.forward();
  }

  Future<void> _dismiss({T? selected, bool hasSelection = false}) async {
    if (_closing) return;
    _closing = true;
    await _controller.reverse();
    if (!mounted) return;
    widget.onDismissed();
    if (hasSelection) widget.onSelected(selected as T);
  }

  @override
  void dispose() {
    _controller.dispose();
    _itemsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final screenHeight = media.size.height;
    final width = math.min(widget.width, screenWidth - 32).toDouble();
    // O PopupWindow do Browser Kotlin alinha a margem superior do menu com
    // o topo do botão e mantém a margem direita coincidente com a âncora.
    // A transformação cresce a partir desse canto superior direito.
    final top = math.max(media.padding.top + 8, widget.anchor.top).toDouble();
    final right = (screenWidth - widget.anchor.right)
        .clamp(16.0, screenWidth - width - 16)
        .toDouble();
    final naturalHeight = widget.actions.length * 44.0 +
        math.max(0, widget.actions.length - 1).toDouble();
    final availableHeight = math.max(
      120.0,
      screenHeight - top - media.padding.bottom - 8,
    ).toDouble();
    final menuHeight = math.min(naturalHeight, availableHeight).toDouble();
    const origin = Alignment.topRight;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _dismiss(),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            top: top,
            right: right,
            width: width,
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                alignment: origin,
                scale: _scale,
                child: Material(
                  color: popupSurfaceColor(context),
                  surfaceTintColor: Colors.transparent,
                  elevation: 16,
                  shadowColor: Colors.black.withOpacity(.24),
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: Container(
                    decoration: BoxDecoration(
                      color: popupSurfaceColor(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: lineColor(context), width: .6),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withOpacity(.22),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: menuHeight),
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var index = 0; index < widget.actions.length; index++) ...[
                              Builder(builder: (itemContext) {
                                const itemDurationMs = 138.0;
                                const itemStaggerMs = 19.0;
                                final totalDurationMs =
                                    itemDurationMs +
                                    math.max(0, widget.actions.length - 1) * itemStaggerMs;
                                final begin = (index * itemStaggerMs) / totalDurationMs;
                                final end = ((index * itemStaggerMs) + itemDurationMs) /
                                    totalDurationMs;
                                final itemAnimation = CurvedAnimation(
                                  parent: _itemsController,
                                  curve: Interval(
                                    begin.clamp(0.0, 1.0).toDouble(),
                                    end.clamp(0.0, 1.0).toDouble(),
                                    curve: Curves.easeOutCubic,
                                  ),
                                );
                                return FadeTransition(
                                  opacity: itemAnimation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, -.12),
                                      end: Offset.zero,
                                    ).animate(itemAnimation),
                                    child: SizedBox(
                                      height: 44,
                                      width: double.infinity,
                                      child: InkWell(
                                        onTap: () => _dismiss(
                                          selected: widget.actions[index].value,
                                          hasSelection: true,
                                        ),
                                        hoverColor: pillColor(itemContext),
                                        splashColor: pillColor(itemContext).withOpacity(.55),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 16),
                                          child: Row(
                                            children: [
                                              if (widget.actions[index].svgIcon != null || widget.actions[index].icon != null) ...[
                                                SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child: widget.actions[index].svgIcon != null
                                                      ? AppSvgIcon(widget.actions[index].svgIcon!, size: 19, color: mutedText(itemContext))
                                                      : AppMaterialIcon(widget.actions[index].icon!, size: 19, color: mutedText(itemContext)),
                                                ),
                                                const SizedBox(width: 12),
                                              ],
                                              Expanded(
                                                child: Text(
                                                  widget.actions[index].label,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: mainText(itemContext),
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w500,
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
                              }),
                              if (index != widget.actions.length - 1)
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  child: Divider(
                                    height: 1,
                                    thickness: .7,
                                    color: lineColor(context),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
