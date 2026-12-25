import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models.dart';
import '../theme.dart';

/// Home shortcuts + weather card, matching the approved BrowseIt HTML layout.
///
/// The top strip always exposes five circular icons at once and scrolls
/// horizontally for the remaining shortcuts. The two action capsules and the
/// weather panel share the same responsive bottom row.
class BrowseItSitesWeatherCard extends StatelessWidget {
  const BrowseItSitesWeatherCard({
    super.key,
    required this.featuredSites,
    required this.onOpenSite,
    required this.onOpenAi,
    required this.onOpenMusic,
    required this.onOpenMore,
    required this.onOpenDownloads,
  });

  final List<QuickSite> featuredSites;
  final ValueChanged<QuickSite> onOpenSite;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenMusic;
  final VoidCallback onOpenMore;
  final VoidCallback onOpenDownloads;

  static const List<_SiteShortcutKind> _siteKinds = <_SiteShortcutKind>[
    _SiteShortcutKind.facebook,
    _SiteShortcutKind.x,
    _SiteShortcutKind.vimeo,
    _SiteShortcutKind.google,
    _SiteShortcutKind.wikipedia,
    _SiteShortcutKind.bbc,
    _SiteShortcutKind.browseItAi,
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final cardWidth = math.min(availableWidth, 620.0).toDouble();
        return Center(
          child: SizedBox(
            width: cardWidth,
            child: AspectRatio(
              aspectRatio: 1.64,
              child: LayoutBuilder(
                builder: (context, cardConstraints) => _buildCard(
                  context,
                  cardConstraints,
                  cardWidth,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(
    BuildContext context,
    BoxConstraints constraints,
    double width,
  ) {
    final height = constraints.maxHeight;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final outerRadius = (screenWidth * .086).clamp(36.0, 100.0).toDouble();
    final panelRadius = (screenWidth * .068).clamp(30.0, 84.0).toDouble();
    final padding = width * .036;
    final innerHeight = math.max(0.0, height - padding * 2).toDouble();
    final sectionGap = innerHeight * .07;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = lineColor(context).withOpacity(isDark ? .52 : .75);

    final entries = <_SiteShortcutData>[
      for (var i = 0; i < featuredSites.length && i < _siteKinds.length; i++)
        _SiteShortcutData.site(featuredSites[i], _siteKinds[i]),
      const _SiteShortcutData.local(_SiteShortcutKind.music),
      const _SiteShortcutData.local(_SiteShortcutKind.more),
    ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(outerRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const <Color>[Color(0xFF292C30), Color(0xFF1A1C1F)]
              : const <Color>[Color(0xFFF7F8F9), Color(0xFFECEEF0)],
        ),
        border: Border.all(color: borderColor, width: .8),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? .34 : .13),
            blurRadius: 38,
            offset: const Offset(0, 16),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(isDark ? .18 : .05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(outerRadius),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            children: <Widget>[
              Expanded(
                flex: 42,
                child: _SitesStrip(
                  entries: entries,
                  onOpenSite: onOpenSite,
                  onOpenAi: onOpenAi,
                  onOpenMusic: onOpenMusic,
                  onOpenMore: onOpenMore,
                ),
              ),
              SizedBox(height: sectionGap),
              Expanded(
                flex: 100,
                child: _BottomCardRow(
                  panelRadius: panelRadius,
                  onOpenAi: onOpenAi,
                  onOpenDownloads: onOpenDownloads,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomCardRow extends StatelessWidget {
  const _BottomCardRow({
    required this.panelRadius,
    required this.onOpenAi,
    required this.onOpenDownloads,
  });

  final double panelRadius;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnGap = constraints.maxWidth * .047;
        final stackGap = constraints.maxHeight * .12;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Column(
                children: <Widget>[
                  Expanded(
                    child: _ActionCapsule(
                      label: 'Pesquisar com IA',
                      icon: _ActionIcon.searchAi,
                      onTap: onOpenAi,
                    ),
                  ),
                  SizedBox(height: stackGap),
                  Expanded(
                    child: _ActionCapsule(
                      label: 'Downloads',
                      icon: _ActionIcon.downloads,
                      onTap: onOpenDownloads,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: columnGap),
            Expanded(
              child: _WeatherPanel(radius: panelRadius),
            ),
          ],
        );
      },
    );
  }
}

class _SitesStrip extends StatelessWidget {
  const _SitesStrip({
    required this.entries,
    required this.onOpenSite,
    required this.onOpenAi,
    required this.onOpenMusic,
    required this.onOpenMore,
  });

  final List<_SiteShortcutData> entries;
  final ValueChanged<QuickSite> onOpenSite;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenMusic;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = constraints.maxWidth / 5;
        return ListView.builder(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.zero,
          itemExtent: itemWidth,
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            final VoidCallback onTap;
            switch (entry.kind) {
              case _SiteShortcutKind.browseItAi:
                onTap = onOpenAi;
                break;
              case _SiteShortcutKind.music:
                onTap = onOpenMusic;
                break;
              case _SiteShortcutKind.more:
                onTap = onOpenMore;
                break;
              default:
                final site = entry.site;
                onTap = site == null ? () {} : () => onOpenSite(site);
            }
            return _SiteShortcutButton(
              key: ValueKey<String>('browseit-shortcut-${entry.kind.name}-$index'),
              kind: entry.kind,
              onTap: onTap,
            );
          },
        );
      },
    );
  }
}

class _SiteShortcutButton extends StatefulWidget {
  const _SiteShortcutButton({super.key, required this.kind, required this.onTap});

  final _SiteShortcutKind kind;
  final VoidCallback onTap;

  @override
  State<_SiteShortcutButton> createState() => _SiteShortcutButtonState();
}

class _SiteShortcutButtonState extends State<_SiteShortcutButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconSize = math.min(
          math.min(constraints.maxWidth * .82, 84.0),
          constraints.maxHeight * .96,
        ).toDouble();
        return Center(
          child: Semantics(
            button: true,
            label: _siteLabel(widget.kind),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onTapDown: (_) => _setPressed(true),
              onTapUp: (_) => _setPressed(false),
              onTapCancel: () => _setPressed(false),
              child: SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: Center(
                  child: AnimatedScale(
                    scale: _pressed ? .93 : 1,
                    duration: const Duration(milliseconds: 180),
                    curve: const Cubic(.2, .8, .2, 1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: const Cubic(.2, .8, .2, 1),
                      width: iconSize,
                      height: iconSize,
                      decoration: BoxDecoration(
                        color: _siteBackground(widget.kind),
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: const Color(0xFF223040).withOpacity(_pressed ? .07 : .10),
                            blurRadius: _pressed ? 5 : 12,
                            offset: Offset(0, _pressed ? 2 : 5),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: ClipOval(
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            SizedBox.square(
                              dimension: iconSize,
                              child: Center(child: _siteLogo(widget.kind, iconSize)),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: const Alignment(-.5, -.9),
                                      radius: 1.2,
                                      colors: <Color>[
                                        Colors.white.withOpacity(.16),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _siteLabel(_SiteShortcutKind kind) => switch (kind) {
        _SiteShortcutKind.facebook => 'Facebook',
        _SiteShortcutKind.x => 'X',
        _SiteShortcutKind.vimeo => 'Vimeo',
        _SiteShortcutKind.google => 'Google',
        _SiteShortcutKind.wikipedia => 'Wikipedia',
        _SiteShortcutKind.bbc => 'BBC News',
        _SiteShortcutKind.browseItAi => 'BrowseIt AI',
        _SiteShortcutKind.music => 'Music',
        _SiteShortcutKind.more => 'Mais sites',
      };

  Color _siteBackground(_SiteShortcutKind kind) => switch (kind) {
        _SiteShortcutKind.facebook => const Color(0xFF0866E9),
        _SiteShortcutKind.x => const Color(0xFF050505),
        _SiteShortcutKind.vimeo => const Color(0xFF050505),
        _SiteShortcutKind.google => Colors.white,
        _SiteShortcutKind.wikipedia => Colors.white,
        _SiteShortcutKind.bbc => Colors.white,
        _SiteShortcutKind.browseItAi => Colors.transparent,
        _SiteShortcutKind.music => const Color(0xFFE83D78),
        _SiteShortcutKind.more => const Color(0xFF687B98),
      };

  Widget _siteLogo(_SiteShortcutKind kind, double size) {
    switch (kind) {
      case _SiteShortcutKind.facebook:
        return _svgLogo(_facebookSvg, size);
      case _SiteShortcutKind.x:
        return _svgLogo(_xSvg, size);
      case _SiteShortcutKind.vimeo:
        return _svgLogo(_vimeoSvg, size);
      case _SiteShortcutKind.google:
        return _svgLogo(_googleSvg, size);
      case _SiteShortcutKind.wikipedia:
        return Text(
          'W',
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: size * .72,
            height: 1,
            color: const Color(0xFF252525),
          ),
        );
      case _SiteShortcutKind.bbc:
        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (var i = 0; i < 3; i++)
              Container(
                width: size * .22,
                height: size * .28,
                margin: EdgeInsets.symmetric(horizontal: size * .0234),
                color: const Color(0xFF050505),
              ),
          ],
        );
      case _SiteShortcutKind.browseItAi:
        return _svgLogo(_browseItAiSvg, size);
      case _SiteShortcutKind.music:
        return _svgLogo(_musicSvg, size);
      case _SiteShortcutKind.more:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < 3; i++)
              Container(
                width: size * .1125,
                height: size * .1125,
                margin: EdgeInsets.symmetric(vertical: size * .06075),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              ),
          ],
        );
    }
  }

  Widget _svgLogo(String svg, double size) => SvgPicture.string(
        svg,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
}

class _ActionCapsule extends StatefulWidget {
  const _ActionCapsule({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final _ActionIcon icon;
  final VoidCallback onTap;

  @override
  State<_ActionCapsule> createState() => _ActionCapsuleState();
}

class _ActionCapsuleState extends State<_ActionCapsule> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final iconSize = (screenWidth * .05).clamp(17.0, 23.0).toDouble();
        final labelSize = (screenWidth * .032).clamp(10.0, 14.0).toDouble();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Semantics(
          button: true,
          label: widget.label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onTapDown: (_) => _setPressed(true),
            onTapCancel: () => _setPressed(false),
            onTapUp: (_) => _setPressed(false),
            child: AnimatedScale(
              scale: _pressed ? .975 : 1,
              duration: const Duration(milliseconds: 170),
              curve: const Cubic(.2, .8, .2, 1),
              child: Container(
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const <Color>[Color(0xFF3A4047), Color(0xFF2A2F35)]
                        : const <Color>[Color(0xFFD5DEE7), Color(0xFFC4D0DB)],
                  ),
                  border: Border.all(
                    color: lineColor(context).withOpacity(isDark ? .50 : .70),
                    width: .8,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withOpacity(isDark ? .24 : (_pressed ? .06 : .10)),
                      blurRadius: _pressed ? 8 : 18,
                      offset: Offset(0, _pressed ? 3 : 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9999),
                  child: Stack(
                    children: <Widget>[
                      const Positioned.fill(child: _PanelHighlight()),
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              SizedBox.square(
                                dimension: iconSize,
                                child: _ActionSvgIcon(kind: widget.icon),
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: mainText(context),
                                    fontSize: labelSize,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.2,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActionSvgIcon extends StatelessWidget {
  const _ActionSvgIcon({required this.kind});
  final _ActionIcon kind;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        kind == _ActionIcon.searchAi ? _searchAiSvg : _downloadsSvg,
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
      );
}

class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({required this.radius});
  final double radius;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final screenWidth = MediaQuery.sizeOf(context).width;
        final padding = (screenWidth * .032).clamp(10.0, 18.0).toDouble();
        final titleSize = (screenWidth * .03).clamp(11.0, 15.0).toDouble();
        final captionSize = (screenWidth * .022).clamp(8.0, 10.0).toDouble();
        final symbolSize = (screenWidth * .08).clamp(29.0, 42.0).toDouble();
        final temperatureSize = (screenWidth * .07).clamp(22.0, 36.0).toDouble();
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final primaryText = mainText(context);
        final secondaryText = mutedText(context);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const <Color>[Color(0xFF363C43), Color(0xFF24292F)]
                  : const <Color>[Color(0xFFD5DEE7), Color(0xFFC4D0DB)],
            ),
            border: Border.all(
              color: lineColor(context).withOpacity(isDark ? .48 : .70),
              width: .8,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? .22 : .10),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              children: <Widget>[
                Positioned(
                  right: -width * .24,
                  bottom: -height * .45,
                  width: width * .70,
                  height: width * .70,
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(isDark ? .08 : .28),
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(child: _PanelHighlight()),
                Padding(
                  padding: EdgeInsets.all(padding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Clima',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: primaryText,
                                    fontSize: titleSize,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.25,
                                    height: 1.1,
                                  ),
                                ),
                                SizedBox(height: math.max(2.0, height * .025).toDouble()),
                                Text(
                                  'Previsão do tempo',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: secondaryText,
                                    fontSize: captionSize,
                                    fontWeight: FontWeight.w600,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: math.min(symbolSize, width * .28).toDouble(), height: symbolSize, child: SvgPicture.string(_weatherSvg, fit: BoxFit.contain)),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            '—°',
                            style: TextStyle(
                              color: primaryText,
                              fontSize: temperatureSize,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.3,
                              height: .95,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              'Ver previsão\ncompleta',
                              textAlign: TextAlign.right,
                              maxLines: 2,
                              style: TextStyle(
                                color: secondaryText.withOpacity(.95),
                                fontSize: captionSize,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PanelHighlight extends StatelessWidget {
  const _PanelHighlight();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-.58, -.98),
            radius: 1.38,
            colors: <Color>[
              Colors.white.withOpacity(dark ? .09 : .28),
              Colors.white.withOpacity(dark ? .035 : .10),
              Colors.transparent,
            ],
            stops: const <double>[0, .42, 1],
          ),
        ),
      );
  }
}

enum _ActionIcon { searchAi, downloads }
enum _SiteShortcutKind { facebook, x, vimeo, google, wikipedia, bbc, browseItAi, music, more }

class _SiteShortcutData {
  const _SiteShortcutData.site(this.site, this.kind);
  const _SiteShortcutData.local(this.kind) : site = null;

  final QuickSite? site;
  final _SiteShortcutKind kind;
}

const String _facebookSvg = '''
<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><path fill="#fff" d="M36.8 58V35.1h7.7l1.2-9h-8.9v-5.7c0-2.6.8-4.4 4.5-4.4H46V8c-.8-.1-3.7-.4-7.1-.4-7.1 0-12 4.3-12 12.3v6.2h-8v9h8V58z"/></svg>
''';

const String _xSvg = '''
<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><path fill="#fff" d="M15 14h10.6l10.1 13.5L47.2 14H52L37.8 30.6 53 50H42.4L31.2 35.1 18.4 50h-4.8l14.7-17.2L15 14zm8.2 3.7L44.3 46.4h3.2L26.4 17.7h-3.2z"/></svg>
''';

const String _vimeoSvg = '''
<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><path fill="#19b9e8" d="M51.5 20.2c-.2 5-3.7 11.8-10.4 20.4-6.9 8.9-12.7 13.3-17.4 13.3-2.9 0-5.3-2.7-7.3-8.1l-4-14.8c-1.5-5.4-3.1-8.1-4.8-8.1-.4 0-1.9 1-4.4 3L.6 22c2.8-2.5 5.5-5 8.2-7.5 3.7-3.2 6.4-4.9 8.2-5.1 4.3-.4 7 2.5 8 8.8 1.1 6.8 1.8 11 2.2 12.7 1.2 5.7 2.6 8.6 4.1 8.6 1.2 0 3-1.9 5.4-5.6 2.4-3.7 3.7-6.5 3.9-8.4.3-3.2-.9-4.8-3.7-4.8-1.3 0-2.6.3-4 1 2.7-8.8 7.9-13.1 15.5-12.8 5.7.2 8.4 4 8.1 11.3z" transform="translate(5 3) scale(.88)"/></svg>
''';

const String _googleSvg = '''
<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><path fill="#4285F4" d="M55.2 32.7c0-1.7-.2-3.3-.5-4.8H32v9.1h13c-.6 3-2.3 5.6-4.9 7.3v6h7.9c4.6-4.2 7.2-10.3 7.2-17.6z"/><path fill="#34A853" d="M32 56c6.6 0 12.1-2.2 16.1-5.8l-7.9-6c-2.2 1.5-5 2.4-8.2 2.4-6.3 0-11.7-4.2-13.6-9.9h-8.2v6.2C14.2 50.7 22.5 56 32 56z"/><path fill="#FBBC05" d="M18.4 36.7c-.5-1.5-.8-3.1-.8-4.7s.3-3.2.8-4.7v-6.2h-8.2C8.5 24.4 7.5 28.1 7.5 32s1 7.6 2.7 10.9l8.2-6.2z"/><path fill="#EA4335" d="M32 17.4c3.6 0 6.8 1.2 9.3 3.6l7-7C44.1 10.2 38.6 8 32 8c-9.5 0-17.8 5.3-21.8 13.1l8.2 6.2c1.9-5.7 7.3-9.9 13.6-9.9z"/></svg>
''';

const String _browseItAiSvg = '''
<svg viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M20 9H14.5C9.8 9 6 12.8 6 17.5v29C6 51.2 9.8 55 14.5 55H20" stroke="#2879E8" stroke-width="4" stroke-linecap="round"/><path d="M44 9h5.5c4.7 0 8.5 3.8 8.5 8.5v29c0 4.7-3.8 8.5-8.5 8.5H44" stroke="#2879E8" stroke-width="4" stroke-linecap="round"/><rect x="17" y="15" width="30" height="34" rx="9" fill="#DCEBFF" stroke="#2879E8" stroke-width="2.6"/><path d="M32 9V5" stroke="#2879E8" stroke-width="3" stroke-linecap="round"/><circle cx="32" cy="4" r="2.5" fill="#2879E8"/><circle cx="26" cy="29" r="3" fill="#2879E8"/><circle cx="38" cy="29" r="3" fill="#2879E8"/><path d="M25 38c2 3 4.3 4.5 7 4.5s5-1.5 7-4.5" stroke="#2879E8" stroke-width="2.7" stroke-linecap="round"/></svg>
''';

const String _musicSvg = '''
<svg viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M17 21.5h30a4 4 0 0 1 4 4v18A5.5 5.5 0 0 1 45.5 49h-27a5.5 5.5 0 0 1-5.5-5.5v-18a4 4 0 0 1 4-4z" fill="#fff"/><path d="M21 17h22M24 13.5h16" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".55"/><path d="M35.5 27v12.1a4.2 4.2 0 1 1-3-4V29l10-2.5v9.6a4.2 4.2 0 1 1-3-4v-7.2l-4 1.1z" fill="#E83D78"/></svg>
''';

const String _searchAiSvg = '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="10.4" cy="10.4" r="6.1" stroke="#426B91" stroke-width="2.1"/><path d="m15 15 5.2 5.2" stroke="#426B91" stroke-width="2.3" stroke-linecap="round"/><path d="m10.4 7.5.8 2.1 2.1.8-2.1.8-.8 2.1-.8-2.1-2.1-.8 2.1-.8.8-2.1Z" fill="#426B91"/><path d="m18.4 3.3.55 1.55 1.55.55-1.55.55-.55 1.55-.55-1.55-1.55-.55 1.55-.55.55-1.55Z" fill="#426B91"/></svg>
''';

const String _downloadsSvg = '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M12 3.2v10.2m0 0 4-4m-4 4-4-4" stroke="#426B91" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.2 14.8v4.1c0 1 .8 1.8 1.8 1.8h12c1 0 1.8-.8 1.8-1.8v-4.1" stroke="#426B91" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.2 17.5h7.6" stroke="#426B91" stroke-width="1.8" stroke-linecap="round" opacity=".72"/></svg>
''';

const String _weatherSvg = '''
<svg viewBox="0 0 48 48" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="31.5" cy="15.5" r="8.5" fill="#F5C76B"/><path d="M13.2 35.2h21.1a7.2 7.2 0 0 0 .2-14.4 11.1 11.1 0 0 0-21.1-1.4 8 8 0 0 0-.2 15.8Z" fill="#F8FBFD" stroke="#7895AF" stroke-width="1.8" stroke-linejoin="round"/><path d="M18.5 29.5h12" stroke="#B6C9D8" stroke-width="1.6" stroke-linecap="round"/></svg>
''';
