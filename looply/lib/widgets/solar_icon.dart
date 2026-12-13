import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders only SVG resources packaged with BrowseIt. Interface icons do not
/// make network requests and remain available offline.
class SolarIcon extends StatefulWidget {
  const SolarIcon({
    super.key,
    required this.name,
    required this.fallbackAsset,
    this.size = 24,
    this.color,
    this.preserveDuotone = false,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String name;
  final String fallbackAsset;
  final double size;
  final Color? color;
  final bool preserveDuotone;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  State<SolarIcon> createState() => _SolarIconState();
}

class _SolarIconState extends State<SolarIcon> {
  static final Map<String, Future<String>> _svgCache = <String, Future<String>>{};

  String? _svgMarkup;
  bool _failed = false;

  static String _forceLightStroke(String source) => source
      .replaceAll(RegExp(r"stroke-width\s*=\s*'[^']+'", caseSensitive: false), 'stroke-width="1.25"')
      .replaceAll(RegExp(r'stroke-width\s*=\s*"[^"]+"', caseSensitive: false), 'stroke-width="1.25"')
      .replaceAll(RegExp(r'stroke-width\s*:\s*[\d.]+', caseSensitive: false), 'stroke-width:1.25');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SolarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) {
      _svgMarkup = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final safeName = widget.name.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
    final assetPath = 'assets/icons/svg/solar/$safeName.svg';
    try {
      final svgFuture = _svgCache.putIfAbsent(
        assetPath,
        () => rootBundle.loadString(assetPath).then(_forceLightStroke),
      );
      final svg = await svgFuture;
      if (!mounted) return;
      setState(() {
        _svgMarkup = svg;
        _failed = false;
      });
    } catch (_) {
      _svgCache.remove(assetPath);
      if (mounted) setState(() => _failed = true);
    }
  }

  Widget _fallback() => SizedBox(width: widget.size, height: widget.size);

  String _duotoneMarkupForTheme(String source, Brightness brightness) {
    if (!widget.preserveDuotone) return source;
    // Duotone fills remain visible in both themes. In light mode use a soft
    // graphite instead of pure black; in dark mode use a warm light grey.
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
      colorFilter: widget.color == null ? null : ColorFilter.mode(widget.color!, BlendMode.srcIn),
      placeholderBuilder: (_) => _fallback(),
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }
}
