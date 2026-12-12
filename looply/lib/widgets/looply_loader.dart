import 'package:flutter/material.dart';

/// Indicador circular indeterminado no estilo Material 3, com terminais
/// arredondados e sem a animação de varrimento tipo "minhoca".
class BrowseItLoader extends StatelessWidget {
  const BrowseItLoader({
    super.key,
    this.size = 48,
    this.strokeWidth = 4,
    this.color,
  });

  final double size;
  final double strokeWidth;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        strokeCap: StrokeCap.round,
        color: effectiveColor,
        trackColor: effectiveColor.withOpacity(.12),
      ),
    );
  }
}
