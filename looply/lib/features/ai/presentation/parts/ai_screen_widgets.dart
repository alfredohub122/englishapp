part of '../ai_screen.dart';

class _AiOverlayWavePainter extends CustomPainter {
  const _AiOverlayWavePainter({required this.crest, required this.opacity, required this.drift});

  final bool crest;
  final double opacity;
  final double drift;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0) return;
    final rect = Offset.zero & size;
    final oval = Rect.fromLTWH(
      size.width * (crest ? .02 : .04),
      size.height * (crest ? .23 : .16),
      size.width * (crest ? .96 : .92),
      size.height * 1.18,
    ).shift(Offset((drift - .5) * size.width * (crest ? .028 : .018), 0));
    final colors = crest
        ? <Color>[
            const Color(0x4D202329),
            const Color(0x2620242A),
            const Color(0x16101418),
            Colors.transparent,
          ]
        : <Color>[
            const Color(0x70202024),
            const Color(0x52202024),
            const Color(0x2812161B),
            Colors.transparent,
          ];
    final stops = crest ? const <double>[0, .38, .66, 1] : const <double>[0, .34, .63, 1];
    canvas.saveLayer(rect, Paint());
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, .72),
        radius: crest ? 1.05 : .98,
        colors: colors.map((color) => color.withOpacity(color.opacity * opacity)).toList(growable: false),
        stops: stops,
      ).createShader(oval);
    canvas.drawOval(oval, glow);
    final mask = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: <Color>[Colors.black, Colors.black, Color(0xCC000000), Color(0x47000000), Colors.transparent],
        stops: <double>[0, .43, .65, .82, 1],
      ).createShader(rect)
      ..blendMode = BlendMode.dstIn;
    canvas.drawRect(rect, mask);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AiOverlayWavePainter oldDelegate) =>
      oldDelegate.crest != crest || oldDelegate.opacity != opacity || oldDelegate.drift != drift;
}

class _AiInlineSourceCard extends StatelessWidget {
  const _AiInlineSourceCard({required this.source});
  final Map<String, dynamic> source;

  @override
  Widget build(BuildContext context) {
    final rawUrl = (source['link'] ?? source['url'] ?? '').toString().trim();
    final parsedUri = Uri.tryParse(rawUrl);
    final Uri? uri = parsedUri != null &&
            (parsedUri.scheme == 'https' || parsedUri.scheme == 'http') &&
            parsedUri.host.isNotEmpty
        ? parsedUri
        : null;
    final title = (source['title'] ?? (uri?.host ?? appText('ai_tab_sources', context))).toString().trim();
    final snippet = (source['snippet'] ?? source['description'] ?? '').toString().trim();
    final host = (uri?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: uri == null ? null : () => openOrbitTab(context, uri!.toString(), title: title),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: settingsCardColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: lineColor(context).withOpacity(.55), width: .7),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(.055), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: SizedBox(width: 28, height: 28, child: _AiSourceFavicon(url: uri?.toString() ?? '')),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title.isEmpty ? host : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: mainText(context), fontSize: 12.2, fontWeight: FontWeight.w600, height: 1.2)),
                      if (snippet.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(snippet, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: mutedText(context), fontSize: 11, height: 1.25)),
                      ],
                      if (host.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(host, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: mutedText(context).withOpacity(.82), fontSize: 10.5)),
                      ],
                    ],
                  ),
                ),
                if (uri != null) ...[
                  const SizedBox(width: 7),
                  Icon(Icons.open_in_new_rounded, size: 16, color: mutedText(context)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AiSourceFavicon extends StatelessWidget {
  const _AiSourceFavicon({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return Container(width: 25, height: 25, color: settingsCardColor(context), child: const Icon(Icons.public, size: 15));
    return Image.network(
      'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=64',
      width: 25,
      height: 25,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Container(width: 25, height: 25, color: settingsCardColor(context), alignment: Alignment.center, child: Icon(Icons.public, size: 15, color: mutedText(context))),
    );
  }
}

class _BrowseItVoiceCaptureDialog extends StatefulWidget {
  const _BrowseItVoiceCaptureDialog({
    required this.amplitude,
    required this.onPause,
    required this.onResume,
  });

  final ValueListenable<double> amplitude;
  final Future<void> Function() onPause;
  final Future<void> Function() onResume;

  @override
  State<_BrowseItVoiceCaptureDialog> createState() => _BrowseItVoiceCaptureDialogState();
}

class _BrowseItVoiceCaptureDialogState extends State<_BrowseItVoiceCaptureDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;
  final Stopwatch _stopwatch = Stopwatch()..start();
  Timer? _clock;
  bool _paused = false;
  bool _changingPause = false;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds = _stopwatch.elapsed.inSeconds);
      if (_seconds >= 55) Navigator.of(context).pop(true);
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _waveController.dispose();
    super.dispose();
  }

  String get _timeLabel {
    final minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _togglePause() async {
    if (_changingPause) return;
    setState(() => _changingPause = true);
    try {
      if (_paused) {
        await widget.onResume();
        _stopwatch.start();
        _waveController.repeat();
      } else {
        await widget.onPause();
        _stopwatch.stop();
        _waveController.stop();
      }
      if (mounted) setState(() => _paused = !_paused);
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(context, SnackBar(content: Text('${appText('recording_action_failed', context).replaceAll('{action}', appText(_paused ? 'resume_recording' : 'pause_recording', context)).replaceAll('{error}', error.toString())}')));
      }
    } finally {
      if (mounted) setState(() => _changingPause = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Dialog(
      backgroundColor: pageBg(context),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 21, 20, 17),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: accentColor(context).withOpacity(.13), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(Icons.mic_rounded, color: accentColor(context), size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_paused ? appText('recording_paused', context) : appText('listening', context), style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(_timeLabel, style: TextStyle(color: muted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()])),
              ])),
              if (!_paused) Container(width: 7, height: 7, decoration: BoxDecoration(color: accentColor(context), shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 22),
            SizedBox(
              height: 76,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, _) => ValueListenableBuilder<double>(
                  valueListenable: widget.amplitude,
                  builder: (context, level, _) => CustomPaint(
                    painter: _BrowseItVoiceWavePainter(
                      level: _paused ? 0 : level,
                      phase: _waveController.value * math.pi * 2,
                      color: accentColor(context),
                      paused: _paused,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(_paused ? appText('voice_recording_tip_paused', context) : appText('voice_recording_tip', context), textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: text,
                    side: BorderSide(color: lineColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text(appText('cancel', context)),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _changingPause ? null : _togglePause,
                  icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                  label: Text(_paused ? appText('resume', context) : appText('pause', context)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: text,
                    side: BorderSide(color: lineColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor(context),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: Text(appText('confirm_ok', context)),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _BrowseItVoiceWavePainter extends CustomPainter {
  const _BrowseItVoiceWavePainter({required this.level, required this.phase, required this.color, required this.paused});

  final double level;
  final double phase;
  final Color color;
  final bool paused;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeCap = StrokeCap.round..strokeWidth = 3.1;
    const count = 35;
    const gap = 5.2;
    final totalWidth = (count - 1) * gap;
    final startX = (size.width - totalWidth) / 2;
    final centerY = size.height / 2;
    for (var i = 0; i < count; i++) {
      final waveA = math.sin(i * .58 + phase * 1.3).abs();
      final waveB = math.cos(i * .21 - phase * .85).abs();
      final envelope = (.22 + waveA * .48 + waveB * .30) * level;
      final height = paused ? 5.0 : (5.0 + envelope * (size.height * .72));
      final x = startX + i * gap;
      canvas.drawLine(Offset(x, centerY - height / 2), Offset(x, centerY + height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BrowseItVoiceWavePainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.phase != phase || oldDelegate.color != color || oldDelegate.paused != paused;
}

class _BrowseItAiImageViewer extends StatelessWidget {
  const _BrowseItAiImageViewer({required this.url, required this.heroTag});
  final String url;
  final String heroTag;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(children: [
      Positioned.fill(
        child: Center(
          child: Hero(
            tag: heroTag,
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)),
            ),
          ),
        ),
      ),
      Positioned(
        top: MediaQuery.paddingOf(context).top + 8,
        right: 12,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: const Padding(padding: EdgeInsets.all(10), child: AppSvgIcon('close', color: Colors.white, size: 24)),
        ),
      ),
    ]),
  );
}

class _BrowseItDrawerQuickAction extends StatefulWidget {
  const _BrowseItDrawerQuickAction({
    required this.label,
    required this.onTap,
    required this.icon,
  });

  final String label;
  final FutureOr<void> Function() onTap;
  final Widget icon;

  @override
  State<_BrowseItDrawerQuickAction> createState() =>
      _BrowseItDrawerQuickActionState();
}

class _BrowseItDrawerQuickActionState extends State<_BrowseItDrawerQuickAction> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invokeTap() async {
    if (!mounted) return;
    try {
      HapticFeedback.lightImpact();
      await widget.onTap();
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_drawer_action_title', context),
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'drawer_quick_action', 'label': widget.label},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () => unawaited(_invokeTap()),
      child: AnimatedScale(
        scale: _pressed ? .95 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AspectRatio(
          aspectRatio: 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _pressed ? pillColor(context) : settingsCardColor(context),
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                widget.icon,
                const SizedBox(height: 8),
                Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: mainText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InsetAccentGlowPainter extends CustomPainter {
  const _InsetAccentGlowPainter(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final outerRadius = math.min(radius, size.shortestSide / 2).toDouble();
    final clip = RRect.fromRectAndRadius(bounds, Radius.circular(outerRadius));
    final inset = math.min(13.0, size.shortestSide * .23).toDouble();
    final innerRect = bounds.deflate(inset);
    if (innerRect.width <= 0 || innerRect.height <= 0) return;
    final innerRadius = math.max(0.0, outerRadius - inset).toDouble();
    final glowPath = RRect.fromRectAndRadius(innerRect, Radius.circular(innerRadius));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = inset * 2 + 5;
    canvas.save();
    canvas.clipRRect(clip);
    canvas.drawRRect(glowPath, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InsetAccentGlowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _BrowseItMessageAction extends StatefulWidget {
  const _BrowseItMessageAction({
    required this.asset,
    required this.onTap,
    this.selected = false,
  });

  final String asset;
  final VoidCallback onTap;
  final bool selected;

  @override
  State<_BrowseItMessageAction> createState() => _BrowseItMessageActionState();
}

class _BrowseItMessageActionState extends State<_BrowseItMessageAction> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invokeTap() async {
    if (!mounted) return;
    try {
      await Future<void>.sync(widget.onTap);
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_message_action_title', context),
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'assistant_message_action', 'asset': widget.asset},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = mutedText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () => unawaited(_invokeTap()),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _pressed || widget.selected ? accentColor(context).withOpacity(.13) : pillColor(context).withOpacity(.72),
          shape: BoxShape.circle,
          border: Border.all(color: lineColor(context).withOpacity(.68), width: .7),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.09), blurRadius: 7, offset: const Offset(0, 2))],
        ),
        child: _iconForAction(widget.asset, widget.selected ? accentColor(context) : color),
      ),
    );
  }

  Widget _iconForAction(String name, Color color) {
    final iconName = switch (name) {
      'thumbs_up' => 'heart',
      'thumbs_down' => 'heart-filled',
      _ => name,
    };
    return AppSvgIcon(iconName, size: 16, color: color);
  }

}

class _BrowseItConversationTile extends StatefulWidget {
  const _BrowseItConversationTile({
    required this.title,
    required this.timeLabel,
    required this.active,
    required this.onTap,
    required this.onLongPress,
  });

  final String title;
  final String timeLabel;
  final bool active;
  final Future<void> Function() onTap;
  final Future<void> Function() onLongPress;

  @override
  State<_BrowseItConversationTile> createState() =>
      _BrowseItConversationTileState();
}

class _BrowseItConversationTileState extends State<_BrowseItConversationTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invoke(Future<void> Function() action, String gesture) async {
    if (!mounted) return;
    try {
      await action();
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_saved_conversation_title', context),
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': gesture},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeBackground = Theme.of(context).brightness == Brightness.dark
        ? pillColor(context)
        : settingsCardColor(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () {
        HapticFeedback.lightImpact();
        unawaited(_invoke(widget.onTap, 'tap'));
      },
      onLongPress: () {
        HapticFeedback.lightImpact();
        unawaited(_invoke(widget.onLongPress, 'long_press'));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: widget.active
              ? activeBackground
              : (_pressed ? pillColor(context).withOpacity(.55) : Colors.transparent),
          borderRadius: BorderRadius.circular(widget.active ? 13 : 8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectionContainer.disabled(
              child: Text(
                widget.title,
                textAlign: TextAlign.left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mainText(context),
                  fontSize: 14.5,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (widget.timeLabel.isNotEmpty) ...[
              const SizedBox(height: 3),
              SelectionContainer.disabled(
                child: Text(
                  widget.timeLabel,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: mutedText(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrowseItDrawerSkeleton extends StatelessWidget {
  const _BrowseItDrawerSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              const Expanded(child: _BrowseItShimmerBox(height: 112, radius: 18, delayMs: 0)),
            ],
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: _BrowseItShimmerBox(width: 110, height: 12, radius: 6, delayMs: 160),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: SizedBox(
            height: 40,
            child: Row(children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                const _BrowseItShimmerBox(width: 39.2, height: 39.2, radius: 20, delayMs: 180),
              ],
            ]),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: _BrowseItShimmerBox(width: 140, height: 12, radius: 6, delayMs: 360),
        ),
        for (var i = 0; i < 3; i++)
          _BrowseItSkeletonConversation(delayMs: 400 + i * 70),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: _BrowseItShimmerBox(width: 160, height: 12, radius: 6, delayMs: 640),
        ),
        for (var i = 0; i < 4; i++)
          _BrowseItSkeletonConversation(delayMs: 680 + i * 70),
      ],
    );
  }
}

class _BrowseItSkeletonConversation extends StatelessWidget {
  const _BrowseItSkeletonConversation({required this.delayMs});
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _BrowseItShimmerBox(width: double.infinity, height: 15, radius: 7, delayMs: delayMs),
        const SizedBox(height: 6),
        _BrowseItShimmerBox(width: 60, height: 11, radius: 6, delayMs: delayMs + 40),
      ]),
    );
  }
}

class _BrowseItShimmerBox extends StatefulWidget {
  const _BrowseItShimmerBox({
    this.width,
    required this.height,
    required this.radius,
    required this.delayMs,
  });

  final double? width;
  final double height;
  final double radius;
  final int delayMs;

  @override
  State<_BrowseItShimmerBox> createState() => _BrowseItShimmerBoxState();
}

class _BrowseItShimmerBoxState extends State<_BrowseItShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _controller.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.white.withOpacity(.06) : Colors.black.withOpacity(.05);
    final highlight = dark ? Colors.white.withOpacity(.11) : Colors.black.withOpacity(.09);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, highlight, Curves.easeInOut.transform(_controller.value)),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class _DrawerStaggeredItem extends StatefulWidget {
  const _DrawerStaggeredItem({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_DrawerStaggeredItem> createState() => _DrawerStaggeredItemState();
}

class _DrawerStaggeredItemState extends State<_DrawerStaggeredItem> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, .08), end: Offset.zero).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    final delay = Duration(milliseconds: (widget.index * 28).clamp(0, 260));
    Future.delayed(delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _fade, child: SlideTransition(position: _slide, child: widget.child));
}

class _AiPressable extends StatefulWidget {
  const _AiPressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .92});
  final Widget child;
  final FutureOr<void> Function()? onTap;
  final FutureOr<void> Function()? onLongPress;
  final double scale;

  @override
  State<_AiPressable> createState() => _AiPressableState();
}

class _AiPressableState extends State<_AiPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invoke(FutureOr<void> Function()? action, String gesture) async {
    if (action == null || !mounted) return;
    try {
      await action();
    } catch (error, stackTrace) {
      // Gesture callbacks are isolated so a failed navigation or async action
      // is recorded with a useful control label instead of becoming an
      // unhandled exception inside GestureBinding.
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_chat_action_title', context),
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': gesture},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: widget.onTap == null ? null : () => unawaited(_invoke(widget.onTap, 'tap')),
      onLongPress: widget.onLongPress == null ? null : () => unawaited(_invoke(widget.onLongPress, 'long_press')),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _AiTextAction extends StatelessWidget {
  const _AiTextAction({required this.label, required this.onTap, this.primary = false, this.danger = false});
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = danger ? Theme.of(context).colorScheme.error : (primary ? (isDark ? Colors.black : Colors.white) : mainText(context));
    final background = primary ? (isDark ? Colors.white : accentColor(context)) : (danger ? Theme.of(context).colorScheme.error.withOpacity(.10) : pillColor(context));
    return _AiPressable(
      onTap: onTap,
      scale: .97,
      child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)), child: Text(label, style: TextStyle(color: foreground, fontSize: 14, fontWeight: FontWeight.w700))),
    );
  }
}

class _BrowseItShimmerLogo extends StatefulWidget {
  const _BrowseItShimmerLogo({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  State<_BrowseItShimmerLogo> createState() => _BrowseItShimmerLogoState();
}

class _BrowseItShimmerLogoState extends State<_BrowseItShimmerLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final logo = SvgPicture.asset('assets/branding/browseit_logo.svg', width: widget.size, height: widget.size, colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn));
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) {
          final shift = (_controller.value * 2 - 1) * bounds.width * 1.5;
          return LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [widget.color.withOpacity(0), widget.color.withOpacity(0), widget.color.withOpacity(.55), widget.color.withOpacity(0), widget.color.withOpacity(0)], stops: const [0, .35, .5, .65, 1]).createShader(bounds.shift(Offset(shift, 0)));
        },
        child: logo,
      ),
    );
  }
}


String _browseItGreetingForNow(BuildContext context) {
  final now = DateTime.now();
  final hour = now.hour;
  final weekday = now.weekday;
  final key = hour < 5
      ? 'ai_greeting_early'
      : hour < 12
          ? 'ai_greeting_morning'
          : hour < 14
              ? 'ai_greeting_noon'
              : hour < 19
                  ? 'ai_greeting_afternoon'
                  : hour < 23
                      ? 'ai_greeting_evening'
                      : 'ai_greeting_late';
  var greeting = appText(key, context);
  if (weekday == DateTime.friday && hour >= 16) {
    greeting = appText('friday_greeting', context);
  } else if (weekday == DateTime.saturday || weekday == DateTime.sunday) {
    greeting = appText('weekend_greeting', context);
  }
  return greeting;
}
