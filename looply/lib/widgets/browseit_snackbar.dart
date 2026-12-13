import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

OverlayEntry? _activeEntry;
Timer? _dismissTimer;

/// Exibe avisos globais no topo, em superfície translúcida e arredondada.
/// Mantém a duração e a ação da SnackBar original para os chamadores atuais.
void showBrowseItSnackbar(BuildContext context, SnackBar snackBar) {
  _showBrowseItToast(
    context,
    content: snackBar.content,
    action: snackBar.action,
    duration: snackBar.duration,
  );
}

/// Lightweight variant for callers that also import UI packages which expose
/// a different SnackBar class. It avoids cross-package SnackBar type clashes.
void showBrowseItToast(
  BuildContext context,
  Widget content, {
  Duration duration = const Duration(seconds: 4),
}) {
  _showBrowseItToast(context, content: content, action: null, duration: duration);
}

void _showBrowseItToast(
  BuildContext context, {
  required Widget content,
  required SnackBarAction? action,
  required Duration duration,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _dismissTimer?.cancel();
  final previous = _activeEntry;
  if (previous != null && previous.mounted) {
    previous.remove();
    previous.dispose();
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (overlayContext) {
    final dark = Theme.of(overlayContext).brightness == Brightness.dark;
    final background = dark
        ? (isPureBlackTheme(overlayContext)
            ? const Color(0xE9232425)
            : const Color(0xE8323335))
        : const Color(0xEAF1F3F5);
    final foreground = mainText(overlayContext);
    return Positioned(
      top: 0,
      left: 12,
      right: 12,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 9),
          child: _BrowseItToast(
            background: background,
            foreground: foreground,
            content: content,
            action: action,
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
  });
  _activeEntry = entry;
  overlay.insert(entry);
  _dismissTimer = Timer(duration, () {
    if (_activeEntry == entry && entry.mounted) {
      entry.remove();
      entry.dispose();
      _activeEntry = null;
    }
  });
}

class _BrowseItToast extends StatefulWidget {
  const _BrowseItToast({
    required this.background,
    required this.foreground,
    required this.content,
    required this.action,
    required this.onDismiss,
  });

  final Color background;
  final Color foreground;
  final Widget content;
  final SnackBarAction? action;
  final VoidCallback onDismiss;

  @override
  State<_BrowseItToast> createState() => _BrowseItToastState();
}

class _BrowseItToastState extends State<_BrowseItToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, -.35), end: Offset.zero)
            .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48, maxWidth: 620),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: widget.background,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: widget.foreground.withOpacity(.10)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(.16), blurRadius: 20, offset: const Offset(0, 6)),
                ],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: widget.foreground, fontSize: 13.5, fontWeight: FontWeight.w500, height: 1.3),
                    child: widget.content,
                  ),
                ),
                if (widget.action != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      widget.action!.onPressed();
                      widget.onDismiss();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: widget.action!.textColor ?? widget.foreground,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(widget.action!.label),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
