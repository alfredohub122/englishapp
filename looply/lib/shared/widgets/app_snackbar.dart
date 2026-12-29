import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

OverlayEntry? _activeEntry;

/// Snackbar global do BrowseIt, alinhado ao fundo e com superfície sólida.
/// Mantém a API usada pelas telas existentes, incluindo a ação opcional.
void showBrowseItSnackbar(BuildContext context, SnackBar snackBar) {
  _showBrowseItToast(
    context,
    content: snackBar.content,
    action: snackBar.action,
    duration: snackBar.duration == const Duration(seconds: 4)
        ? const Duration(seconds: 3)
        : snackBar.duration,
  );
}

/// Variante leve para os locais que não precisam de uma SnackBar do Material.
void showBrowseItToast(
  BuildContext context,
  Widget content, {
  Duration duration = const Duration(seconds: 3),
}) {
  _showBrowseItToast(
    context,
    content: content,
    action: null,
    duration: duration,
  );
}

void _showBrowseItToast(
  BuildContext context, {
  required Widget content,
  required SnackBarAction? action,
  required Duration duration,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  final previous = _activeEntry;
  if (previous != null && previous.mounted) {
    previous.remove();
    previous.dispose();
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) {
      final dark = Theme.of(overlayContext).brightness == Brightness.dark;
      final background = dark
          ? (isPureBlackTheme(overlayContext)
              ? const Color(0xFF202020)
              : const Color(0xFF2C2C2E))
          : Colors.white;
      final foreground = mainText(overlayContext);
      final border = lineColor(overlayContext).withOpacity(dark ? .8 : .95);
      final media = MediaQuery.of(overlayContext);
      final bottom = math.max(40.0, media.viewPadding.bottom + 24) +
          media.viewInsets.bottom;

      return Positioned(
        left: 12,
        right: 12,
        bottom: bottom,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: _BrowseItToast(
              background: background,
              foreground: foreground,
              border: border,
              content: content,
              action: action,
              duration: duration,
              onDismiss: () {
                if (_activeEntry == entry) {
                  _activeEntry = null;
                  if (entry.mounted) {
                    entry.remove();
                    entry.dispose();
                  }
                }
              },
            ),
          ),
        ),
      );
    },
  );

  _activeEntry = entry;
  overlay.insert(entry);
}

class _BrowseItToast extends StatefulWidget {
  const _BrowseItToast({
    required this.background,
    required this.foreground,
    required this.border,
    required this.content,
    required this.action,
    required this.duration,
    required this.onDismiss,
  });

  final Color background;
  final Color foreground;
  final Color border;
  final Widget content;
  final SnackBarAction? action;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_BrowseItToast> createState() => _BrowseItToastState();
}

class _BrowseItToastState extends State<_BrowseItToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, .28),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  ));
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    if (widget.duration > Duration.zero) {
      _timer = Timer(widget.duration, _dismiss);
    }
  }

  Future<void> _dismiss() async {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    try {
      await _controller.reverse();
    } finally {
      if (mounted) widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 620),
          child: Material(
            color: widget.background,
            elevation: 8,
            shadowColor: Colors.black.withOpacity(.22),
            borderRadius: BorderRadius.circular(6),
            clipBehavior: Clip.antiAlias,
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                border: Border.all(color: widget.border, width: .8),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: widget.foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                      ),
                      child: widget.content,
                    ),
                  ),
                  if (widget.action != null) ...[
                    const SizedBox(width: 16),
                    TextButton(
                      onPressed: () {
                        widget.action!.onPressed();
                        unawaited(_dismiss());
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: widget.foreground,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(
                        widget.action!.label.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .25,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
