import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Carrega um SVG local do pacote e mantém a cache de markup em memória.
class SvgAssetIcon extends StatefulWidget {
  const SvgAssetIcon({
    super.key,
    required this.assetPath,
    this.size = 24,
    this.color,
    this.preserveDuotone = false,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String assetPath;
  final double size;
  final Color? color;
  final bool preserveDuotone;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  State<SvgAssetIcon> createState() => _SvgAssetIconState();
}

class _SvgAssetIconState extends State<SvgAssetIcon> {
  static final Map<String, Future<String>> _svgCache = <String, Future<String>>{};
  String? _svgMarkup;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SvgAssetIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      _svgMarkup = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final path = widget.assetPath;
    try {
      final svgFuture = _svgCache.putIfAbsent(path, () => rootBundle.loadString(path));
      final svg = await svgFuture;
      if (!mounted) return;
      setState(() {
        _svgMarkup = svg;
        _failed = false;
      });
    } catch (_) {
      _svgCache.remove(path);
      if (mounted) setState(() => _failed = true);
    }
  }

  Widget _fallback() => SizedBox(width: widget.size, height: widget.size);

  String _duotoneMarkupForTheme(String source, Brightness brightness) {
    if (!widget.preserveDuotone) return source;
    final primary = brightness == Brightness.dark ? '#E8E8EA' : '#62676D';
    return source
        .replaceAll('currentColor', primary)
        .replaceAll('fill="#000"', 'fill="$primary"')
        .replaceAll('fill="#000000"', 'fill="$primary"')
        .replaceAll('fill="#1c1c1e"', 'fill="$primary"')
        .replaceAll('fill="#1C1C1E"', 'fill="$primary"')
        .replaceAll('fill="#1c1c1c"', 'fill="$primary"')
        .replaceAll('fill="#1C1C1C"', 'fill="$primary"')
        .replaceAll("fill='#1c1c1c'", "fill='$primary'")
        .replaceAll("fill='#1C1C1C'", "fill='$primary'")
        .replaceAll("fill='#000'", "fill='$primary'")
        .replaceAll("fill='#000000'", "fill='$primary'");
  }

  @override
  Widget build(BuildContext context) {
    final source = _svgMarkup;
    if (source == null || _failed) return _fallback();
    return SvgPicture.string(
      _duotoneMarkupForTheme(source, Theme.of(context).brightness),
      width: widget.size,
      height: widget.size,
      fit: widget.fit,
      semanticsLabel: widget.semanticLabel,
      colorFilter: widget.color == null
          ? null
          : ColorFilter.mode(widget.color!, BlendMode.srcIn),
      placeholderBuilder: (_) => _fallback(),
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }
}
