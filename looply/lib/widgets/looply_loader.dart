import 'package:flutter/material.dart';

/// Indicador circular indeterminado do Material 3, com extremidades arredondadas.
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
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: strokeWidth,
        strokeCap: StrokeCap.round,
        color: color ?? Theme.of(context).colorScheme.primary,
        semanticsLabel: 'A carregar',
      ),
    );
  }
}
