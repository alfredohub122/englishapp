import 'dart:io';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../core/theme/app_theme.dart';
import 'app_icon.dart';

/// Loads network and app-owned images without rejecting valid small thumbnails.
/// The decoded dimensions are used to preserve each image's real aspect ratio.
class QualityNetworkImage extends StatefulWidget {
  const QualityNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.minWidth = 1,
    this.minHeight = 1,
    this.fallback,
    this.width,
    this.height,
    this.preserveOriginalAspectRatio = false,
    this.onError,
  });

  final String url;
  final BoxFit fit;
  final int minWidth;
  final int minHeight;
  final Widget? fallback;
  final double? width;
  final double? height;
  final bool preserveOriginalAspectRatio;
  final VoidCallback? onError;

  @override
  State<QualityNetworkImage> createState() => _QualityNetworkImageState();
}

class _QualityNetworkImageState extends State<QualityNetworkImage> {
  ImageProvider? _provider;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _resolved = false;
  bool _isLargeEnough = false;
  int _imageWidth = 16;
  int _imageHeight = 9;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant QualityNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.minWidth != widget.minWidth ||
        oldWidget.minHeight != widget.minHeight) {
      _resolveImage();
    }
  }

  ImageProvider? _imageProviderFor(String source) {
    final value = source.trim();
    if (value.isEmpty) return null;
    final normalized = value.startsWith('//') ? 'https:$value' : value;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      final file = File.fromUri(uri);
      return file.existsSync() ? FileImage(file) : null;
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return CachedNetworkImageProvider(
        uri.toString(),
        maxWidth: 1600,
        maxHeight: 1600,
        headers: const <String, String>{
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Accept': 'image/webp,image/avif,image/png,image/jpeg,image/*;q=0.8,*/*;q=0.5',
        },
      );
    }
    // Local paths created by the image picker are accepted as well.
    if (uri.scheme.isEmpty) {
      final file = File(value);
      return file.existsSync() ? FileImage(file) : null;
    }
    return null;
  }

  void _resolveImage() {
    _removeListener();
    _resolved = false;
    _isLargeEnough = false;
    _provider = _imageProviderFor(widget.url);
    if (_provider == null) {
      _resolved = true;
      return;
    }

    final stream = _provider!.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        final width = info.image.width;
        final height = info.image.height;
        final valid = width >= widget.minWidth && height >= widget.minHeight;
        info.dispose();
        if (!mounted) return;
        if (synchronousCall) {
          _resolved = true;
          _isLargeEnough = valid;
          _imageWidth = width;
          _imageHeight = height;
          _removeListener();
        } else {
          setState(() {
            _resolved = true;
            _isLargeEnough = valid;
            _imageWidth = width;
            _imageHeight = height;
          });
          _removeListener();
        }
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!mounted) return;
        setState(() {
          _resolved = true;
          _isLargeEnough = false;
        });
        widget.onError?.call();
        _removeListener();
      },
    );

    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _removeListener() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_resolved || !_isLargeEnough || _provider == null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: widget.fallback ?? _defaultFallback(context),
      );
    }

    final image = Image(
      image: _provider!,
      width: widget.width ?? double.infinity,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => widget.fallback ?? _defaultFallback(context),
    );

    if (widget.height != null) return image;
    return AspectRatio(
      aspectRatio: widget.preserveOriginalAspectRatio
          ? (_imageWidth / _imageHeight).toDouble()
          : (_imageWidth / _imageHeight).clamp(.35, 3.0).toDouble(),
      child: image,
    );
  }

  Widget _defaultFallback(BuildContext context) {
    return ColoredBox(
      color: settingsCardColor(context),
      child: Center(
        child: AppSvgIcon('article', color: mutedText(context), size: 28),
      ),
    );
  }
}
