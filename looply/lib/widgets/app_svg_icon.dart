import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Ícone vetorial exclusivo do BrowseIt. Mantém o desenho SVG e a variação
/// de opacidade usada pelos ícones duotone, sem depender de fontes de ícones.
class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String name;
  final double size;
  final Color? color;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final asset = 'assets/icons/svg/app/$name.svg';
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      fit: fit,
      semanticsLabel: semanticLabel,
      colorFilter: color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
      placeholderBuilder: (_) => SizedBox(width: size, height: size),
    );
  }
}
