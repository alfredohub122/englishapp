import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_icon.dart';

/// Loads a brand SVG from a separately maintained folder. Missing vendor
/// artwork falls back to a local BrowseIt SVG instead of breaking the page.
class BrandSvgIcon extends StatelessWidget {
  const BrandSvgIcon({
    super.key,
    required this.folder,
    required this.name,
    this.size = 24,
    this.fallback = 'extensions',
  });

  final String folder;
  final String name;
  final double size;
  final String fallback;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        'assets/icons/svg/brands/${folder == 'search-engines' ? 'search_engines' : folder == 'ai-models' ? 'ai_models' : folder}/$name.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => SizedBox(width: size, height: size),
        errorBuilder: (_, __, ___) => AppSvgIcon(fallback, size: size),
      );
}
