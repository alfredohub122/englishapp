import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_svg_icon.dart';

/// Displays publisher artwork only when the decoded source is large enough
/// for a clean editorial image. Small thumbnails are replaced by a neutral
/// placeholder instead of being enlarged and blurred.
class QualityNetworkImage extends StatefulWidget {
  const QualityNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.minWidth = 720,
    this.minHeight = 405,
    this.fallback,
  });

  final String url;
  final BoxFit fit;
  final int minWidth;
  final int minHeight;
  final Widget? fallback;

  @override
  State<QualityNetworkImage> createState() => _QualityNetworkImageState();
}

class _QualityNetworkImageState extends State<QualityNetworkImage> {
  ImageProvider? _provider;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _resolved = false;
  bool _isLargeEnough = false;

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

  void _resolveImage() {
    _removeListener();
    _resolved = false;
    _isLargeEnough = false;
    _provider = NetworkImage(widget.url);

    final stream = _provider!.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        final valid = info.image.width >= widget.minWidth &&
            info.image.height >= widget.minHeight;
        info.dispose();
        if (!mounted) return;
        if (synchronousCall) {
          // A cached image may resolve while didChangeDependencies is still
          // running; update fields directly because the widget is about to build.
          _resolved = true;
          _isLargeEnough = valid;
        } else if (!_resolved || _isLargeEnough != valid) {
          setState(() {
            _resolved = true;
            _isLargeEnough = valid;
          });
        }
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!mounted) return;
        setState(() {
          _resolved = true;
          _isLargeEnough = false;
        });
      },
    );

    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _removeListener() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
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
      return widget.fallback ?? _defaultFallback(context);
    }

    return Image(
      image: _provider!,
      fit: widget.fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => widget.fallback ?? _defaultFallback(context),
    );
  }

  Widget _defaultFallback(BuildContext context) {
    return ColoredBox(
      color: settingsCardColor(context),
      child: Center(
        child: AppSvgIcon(
          'article',
          color: mutedText(context),
          size: 28,
        ),
      ),
    );
  }
}
