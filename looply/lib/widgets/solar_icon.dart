import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Iconify Solar renderer with a disk cache. It falls back to the bundled
/// BrowseIt artwork whenever the device is offline or an icon is unavailable.
class SolarIcon extends StatefulWidget {
  const SolarIcon({
    super.key,
    required this.name,
    required this.fallbackAsset,
    this.size = 24,
    this.color,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final String name;
  final String fallbackAsset;
  final double size;
  final Color? color;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  State<SolarIcon> createState() => _SolarIconState();
}

class _SolarIconState extends State<SolarIcon> {
  static final Map<String, Future<File?>> _requests = <String, Future<File?>>{};
  File? _file;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SolarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) {
      _file = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final pending = _requests.putIfAbsent(widget.name, () => _resolve(widget.name));
      final file = await pending;
      if (file == null) _requests.remove(widget.name);
      if (!mounted) return;
      setState(() {
        _file = file;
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

  Widget _fallback() => SvgPicture.asset(
        'assets/icons/svg/app/${widget.fallbackAsset}.svg',
        width: widget.size,
        height: widget.size,
        fit: widget.fit,
        semanticsLabel: widget.semanticLabel,
        colorFilter: widget.color == null ? null : ColorFilter.mode(widget.color!, BlendMode.srcIn),
        placeholderBuilder: (_) => SizedBox(width: widget.size, height: widget.size),
        errorBuilder: (_, __, ___) => Icon(Icons.circle_outlined, size: widget.size, color: widget.color),
      );

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null || _failed) return _fallback();
    return SvgPicture.file(
      file,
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
