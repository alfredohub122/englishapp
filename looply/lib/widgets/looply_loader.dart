import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Continuous gradient ring loader used by AI, downloads and background work.
class BrowseItLoader extends StatefulWidget {
  const BrowseItLoader({super.key, this.size = 28, this.strokeWidth = 2.6});

  final double size;
  final double strokeWidth;

  @override
  State<BrowseItLoader> createState() => _BrowseItLoaderState();
}

class _BrowseItLoaderState extends State<BrowseItLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation;

  @override
  void initState() {
    super.initState();
    _rotation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..repeat();
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _rotation,
        builder: (context, _) => Transform.rotate(
          angle: _rotation.value * 6.283185307179586,
          child: ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => SweepGradient(
              startAngle: 0,
              endAngle: 6.283185307179586,
              colors: <Color>[
                accentColor(context).withOpacity(.05),
                accentColor(context).withOpacity(.45),
                accentColor(context),
                Color.lerp(accentColor(context), Colors.white, .58)!,
              ],
              stops: const <double>[0, .42, .76, 1],
            ).createShader(bounds),
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: CircularProgressIndicator(
                strokeWidth: widget.strokeWidth,
                strokeCap: StrokeCap.round,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                backgroundColor: Colors.transparent,
              ),
            ),
          ),
        ),
      );
}
