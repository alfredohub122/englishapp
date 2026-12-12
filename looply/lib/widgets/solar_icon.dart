import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Renders build-time bundled Solar SVGs first, then uses the disk cache and
/// Iconify API as a fallback for icons added after the last APK build.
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
  static final Map<String, Future<File?>> _requests = <String, Future<File?>>{};
  String? _svgMarkup;
  bool _failed = false;

  static String _forceLightStroke(String source) => source
      .replaceAll(
        RegExp(r"stroke-width\s*=\s*'[^']+'", caseSensitive: false),
        'stroke-width="1.25"',
      )
      .replaceAll(
        RegExp(r'stroke-width\s*=\s*"[^"]+"', caseSensitive: false),
        'stroke-width="1.25"',
      )
      .replaceAll(
        RegExp(r'stroke-width\s*:\s*[\d.]+', caseSensitive: false),
        'stroke-width:1.25',
      );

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
    final assetPath = 'assets/icons/solar/$safeName.svg';

    // Prefer the SVG bundled by GitHub Actions. This keeps the primary icon
    // set available immediately and fully offline after installation.
    try {
      final svg = await rootBundle.loadString(assetPath);
      if (!mounted) return;
      setState(() {
        _svgMarkup = _forceLightStroke(svg);
        _failed = false;
      });
      return;
    } catch (_) {
      // Development builds may not have run the icon download step yet.
    }

    try {
      final pending = _requests.putIfAbsent(widget.name, () => _resolve(widget.name));
      final file = await pending;
      if (file == null) _requests.remove(widget.name);
      final svg = file == null ? null : _forceLightStroke(await file.readAsString());
      if (!mounted) return;
      setState(() {
        _svgMarkup = svg;
        _failed = file == null;
      });
    } catch (_) {
      _requests.remove(widget.name);
      if (mounted) setState(() => _failed = true);
    }
  }

  static Future<File?> _resolve(String name) async {
    final root = await getApplicationSupportDirectory();
    final folder = Directory('${root.path}${Platform.pathSeparator}solar-icons');
    if (!await folder.exists()) await folder.create(recursive: true);
    final safeName = name.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
    final file = File('${folder.path}${Platform.pathSeparator}$safeName.svg');
    if (await file.exists() && await file.length() > 50) return file;

    final uri = Uri.https('api.iconify.design', '/solar/$safeName.svg');
    final response = await http.get(uri, headers: const {'Accept': 'image/svg+xml'}).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200 || !response.body.trimLeft().startsWith('<svg')) return null;
    await file.writeAsString(response.body, flush: true);
    return file;
  }

  Widget _fallback() => SizedBox(width: widget.size, height: widget.size);

  String _duotoneMarkupForTheme(String source, Brightness brightness) {
    if (!widget.preserveDuotone || brightness != Brightness.dark) return source;
    // Keep the Solar secondary fill/opacities, but lift the primary fill so
    // duotone icons remain legible on the dark profile surface.
    return source
        .replaceAll('currentColor', '#E8E8EA')
        .replaceAll(RegExp(r'''fill\s*=\s*["']#(?:000|000000|1c1c1e|1C1C1E)["']'''), 'fill="#E8E8EA"');
  }

  @override
  Widget build(BuildContext context) {
    final source = _svgMarkup;
    if (source == null || _failed) return _fallback();
    final svg = _duotoneMarkupForTheme(source, Theme.of(context).brightness);
    return SvgPicture.string(
      svg,
      width: widget.size,
      height: widget.size,
      fit: widget.fit,
      semanticsLabel: widget.semanticLabel,
      colorFilter: widget.color == null ? null : ColorFilter.mode(widget.color!, BlendMode.srcIn),
      placeholderBuilder: (_) => SizedBox(width: widget.size, height: widget.size),
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }
}
