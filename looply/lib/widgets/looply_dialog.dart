import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../localization.dart';
import 'material_symbols.dart';

class LooplyDialogAction<T> {
  const LooplyDialogAction({required this.label, required this.value, this.isPrimary = false, this.isDestructive = false});
  final String label;
  final T value;
  final bool isPrimary;
  final bool isDestructive;
}

/// Apresenta confirmações como paper sheets inferiores do BrowseIt.
Future<T?> showLooplyDialog<T>({
  required BuildContext context,
  required String title,
  required Widget content,
  required List<LooplyDialogAction<T>> actions,
  IconData? icon,
  bool barrierDismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: true,
    isDismissible: barrierDismissible,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(.40),
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 330),
      reverseDuration: Duration(milliseconds: 240),
    ),
    builder: (sheetContext) {
      final surface = popupSurfaceColor(sheetContext);
      final media = MediaQuery.of(sheetContext);
      final availableHeight = (media.size.height - media.viewInsets.bottom - 24)
          .clamp(220.0, media.size.height * .86)
          .toDouble();
      return LooplyModalSystemBar(
        navigationBarColor: surface,
        child: Material(
          color: surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: lineColor(sheetContext).withOpacity(.65), width: .8),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + media.viewInsets.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: availableHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: mutedText(sheetContext).withOpacity(.45),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (icon != null) ...[
                          AppMaterialIcon(icon, color: mainText(sheetContext), size: 23),
                          const SizedBox(width: 11),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: mainText(sheetContext),
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(color: mutedText(sheetContext), fontSize: 14, height: 1.5),
                          child: content,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final action in actions)
                          _DialogActionButton<T>(
                            action: action,
                            onPressed: () => Navigator.of(sheetContext).pop(action.value),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DialogActionButton<T> extends StatelessWidget {
  const _DialogActionButton({required this.action, required this.onPressed});
  final LooplyDialogAction<T> action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22));
    if (action.isPrimary) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: shape,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(action.label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
      );
    }

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: action.isDestructive ? scheme.error : scheme.primary,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: shape,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(action.label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
    );
  }
}

/// Composer fiel ao HTML fornecido: input multiline, limite de 140 px,
/// botões circulares e botão enviar que muda de estado quando há texto.
class LooplyPromptComposer extends StatefulWidget {
  const LooplyPromptComposer({super.key, this.hintText = 'Pergunte, busque ou crie qualquer coisa', this.onSend});
  final String hintText;
  final ValueChanged<String>? onSend;

  @override
  State<LooplyPromptComposer> createState() => _LooplyPromptComposerState();
}

class _LooplyPromptComposerState extends State<LooplyPromptComposer> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _send() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    widget.onSend?.call(value);
    _controller.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 480),
      decoration: BoxDecoration(
        color: panelColor(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: lineColor(context), width: 1.5),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 26, maxHeight: 140),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            minLines: 1,
            maxLines: 5,
            textInputAction: TextInputAction.newline,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _send(),
            style: TextStyle(color: mainText(context), fontSize: 16, height: 1.4),
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: TextStyle(color: muted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          const SizedBox(width: 28, height: 28, child: AppMaterialIcon(AppIcons.plus, size: 22)),
          const SizedBox(width: 14),
          const SizedBox(width: 28, height: 28, child: AppMaterialIcon(AppIcons.slidersHorizontal, size: 20)),
          const Spacer(),
          Material(
            color: _controller.text.trim().isNotEmpty ? accentColor(context) : pillColor(context),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _send,
              child: SizedBox(
                width: 32,
                height: 32,
                child: AppMaterialIcon(AppIcons.arrowUp, size: 19,
                    color: _controller.text.trim().isNotEmpty ? Colors.white : muted),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}



/// Superfície única para sheets do BrowseIt: fundo, contorno e raio iguais
/// aos usados no modal de Todos os sites.
class BrowseItModalSurface extends StatelessWidget {
  const BrowseItModalSurface({
    super.key,
    required this.child,
    this.safeArea = true,
    this.backgroundColor,
  });

  final Widget child;
  final bool safeArea;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final content = safeArea ? SafeArea(top: false, child: child) : child;
    final surface = backgroundColor ?? popupSurfaceColor(context);
    return LooplyModalSystemBar(
      navigationBarColor: surface,
      child: Material(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lineColor(context).withOpacity(.65), width: .8),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

/// Sheet compacto com a mesma pega e superfície dos modais principais.
class BrowseItModalSheet extends StatelessWidget {
  const BrowseItModalSheet({
    super.key,
    required this.child,
    this.showHandle = true,
    this.backgroundColor,
  });

  final Widget child;
  final bool showHandle;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return BrowseItModalSurface(
      backgroundColor: backgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showHandle) ...[
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: mutedText(context).withOpacity(.45),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    );
  }
}

/// Surface comum das folhas inferiores, alinhada ao fundo e com contorno discreto.
class LooplyFloatingModalFrame extends StatelessWidget {
  const LooplyFloatingModalFrame({super.key, required this.child, this.margin = EdgeInsets.zero});
  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: lineColor(context).withOpacity(.65), width: .8),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(30)), child: child),
        ),
      );
}

/// Keeps Android system-bar icon contrast aligned with Looply's active theme
/// while a modal surface is displayed.
class LooplyModalSystemBar extends StatefulWidget {
  const LooplyModalSystemBar({super.key, required this.child, this.navigationBarColor});

  final Widget child;
  final Color? navigationBarColor;

  @override
  State<LooplyModalSystemBar> createState() => _LooplyModalSystemBarState();
}

class _LooplyModalSystemBarState extends State<LooplyModalSystemBar> {
  late SystemUiOverlayStyle _systemBarStyle;

  SystemUiOverlayStyle _styleFor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: widget.navigationBarColor ?? popupSurfaceColor(context),
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: widget.navigationBarColor ?? popupSurfaceColor(context),
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );
  }

  void _applySystemBarStyle() {
    final nextStyle = _styleFor(context);
    _systemBarStyle = nextStyle;
    // The modal's painted surface can stop above Android's navigation inset.
    // Apply the same color to the actual window as well as the Flutter region.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _systemBarStyle == nextStyle) {
        SystemChrome.setSystemUIOverlayStyle(nextStyle);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _systemBarStyle = SystemUiOverlayStyle.dark;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applySystemBarStyle();
  }

  @override
  void didUpdateWidget(covariant LooplyModalSystemBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationBarColor != widget.navigationBarColor || oldWidget.child != widget.child) {
      _applySystemBarStyle();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _systemBarStyle,
      child: widget.child,
    );
  }
}
