import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../services/catalog_api.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

const MethodChannel _nativeGameChannel = MethodChannel('looply/native_ui');

class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  CatalogSnapshot? _catalog;
  String? _error;
  String _selectedCategory = 'all';
  bool _loading = true;
  final Set<String> _openingGames = <String>{};
  final ScrollController _featuredController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _featuredController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog({bool force = false}) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final snapshot =
          await BrowseItCatalogApi.instance.fetchCatalog(forceRefresh: force);

      if (!mounted) return;

      setState(() {
        _catalog = snapshot;
        _loading = false;

        if (_selectedCategory != 'all' &&
            !snapshot.categories.any(
              (category) => category.id == _selectedCategory,
            )) {
          _selectedCategory = 'all';
        }
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  List<CatalogGame> get _visibleGames {
    final games = _catalog?.games ?? const <CatalogGame>[];

    if (_selectedCategory == 'all') return games;

    return games
        .where((game) => game.category == _selectedCategory)
        .toList(growable: false);
  }

  List<CatalogGame> get _featuredGames {
    final featured = _visibleGames.where((game) => game.featured).toList();

    if (featured.isNotEmpty) return featured;

    return _visibleGames.take(6).toList(growable: false);
  }

  Future<void> _playGame(CatalogGame game) async {
    if (_openingGames.contains(game.id)) return;

    final url = game.onlineUrl.trim();

    if (url.isEmpty) {
      _showMessage('Este jogo ainda não tem um endereço de lançamento.');
      return;
    }

    setState(() => _openingGames.add(game.id));

    HapticFeedback.selectionClick();

    try {
      await _nativeGameChannel.invokeMethod<bool>(
        'openGame',
        <String, Object?>{
          'launchType': game.launchType,
          'url': url,
          'title': game.name,
          'orientation': game.orientation,
          'offline': false,
        },
      );

      activityController.log(ActivityKind.game, game.name, url);
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Não foi possível abrir este jogo.');
    } on MissingPluginException {
      _showMessage('O motor de jogos nativo não está disponível nesta versão.');
    } catch (error) {
      _showMessage('Falha ao iniciar o jogo: $error');
    } finally {
      if (mounted) {
        setState(() => _openingGames.remove(game.id));
      }
    }
  }

  // CORRIGIDO: TextStyle agora pertence ao Text, não ao SnackBar.
  void _showMessage(String message) {
    if (!mounted) return;

    final dark = Theme.of(context).brightness == Brightness.dark;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(
              color: dark ? Colors.white : const Color(0xFF202124),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: dark
              ? const Color(0xFF303236)
              : const Color(0xFFF1F3F4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  void _scrollFeatured(double direction) {
    if (!_featuredController.hasClients) return;

    final position = _featuredController.position;

    final target = (position.pixels +
            position.viewportDimension * .72 * direction)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();

    _featuredController.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = pageBg(context);

    final overlay =
        (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
      statusBarColor: bg,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: bg,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final compact = width <= 390;
              final tablet = width >= 600;

              final horizontal =
                  compact ? 13.0 : (tablet ? 26.0 : 18.0);

              final imageSize =
                  compact ? 64.0 : (tablet ? 84.0 : 74.0);

              final playWidth =
                  compact ? 72.0 : (tablet ? 98.0 : 86.0);

              final featuredWidth =
                  compact ? 116.0 : (tablet ? 158.0 : 136.0);

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: _loading && _catalog == null
                      ? const _LoadingState()
                      : _error != null && _catalog == null
                          ? _ErrorState(
                              message: _error!,
                              onRetry: () => _loadCatalog(force: true),
                            )
                          : RefreshIndicator(
                              color: accentColor(context),
                              backgroundColor: panelColor(context),
                              onRefresh: () => _loadCatalog(force: true),
                              child: CustomScrollView(
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics(),
                                ),
                                slivers: <Widget>[
                                  SliverPadding(
                                    padding: EdgeInsets.fromLTRB(
                                      horizontal,
                                      tablet ? 26 : 17,
                                      horizontal,
                                      0,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: _ScreenHeading(
                                        total: _catalog?.games.length ?? 0,
                                        onRefresh: () =>
                                            _loadCatalog(force: true),
                                      ),
                                    ),
                                  ),
                                  if ((_catalog?.categories.isNotEmpty ??
                                      false))
                                    SliverToBoxAdapter(
                                      child: _CategoryRail(
                                        categories: _catalog!.categories,
                                        selected: _selectedCategory,
                                        onSelected: (value) => setState(
                                          () => _selectedCategory = value,
                                        ),
                                        horizontalPadding: horizontal,
                                      ),
                                    ),
                                  SliverPadding(
                                    padding: EdgeInsets.fromLTRB(
                                      horizontal,
                                      23,
                                      horizontal,
                                      0,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: _SectionHeading(
                                        title: 'Available Matches',
                                        count: _visibleGames.length,
                                      ),
                                    ),
                                  ),
                                  SliverPadding(
                                    padding: EdgeInsets.fromLTRB(
                                      horizontal,
                                      12,
                                      horizontal,
                                      0,
                                    ),
                                    sliver: SliverToBoxAdapter(
                                      child: _MatchesPanel(
                                        games: _visibleGames,
                                        imageSize: imageSize,
                                        playWidth: playWidth,
                                        openingGames: _openingGames,
                                        onPlay: _playGame,
                                      ),
                                    ),
                                  ),
                                  if (_featuredGames.isNotEmpty) ...<Widget>[
                                    SliverPadding(
                                      padding: EdgeInsets.fromLTRB(
                                        horizontal,
                                        31,
                                        horizontal,
                                        11,
                                      ),
                                      sliver: SliverToBoxAdapter(
                                        child: _FeaturedHeading(
                                          onPrevious: () =>
                                              _scrollFeatured(-1),
                                          onNext: () => _scrollFeatured(1),
                                        ),
                                      ),
                                    ),
                                    SliverToBoxAdapter(
                                      child: SizedBox(
                                        height: featuredWidth * 4 / 3,
                                        child: ListView.separated(
                                          controller: _featuredController,
                                          scrollDirection: Axis.horizontal,
                                          physics:
                                              const BouncingScrollPhysics(),
                                          padding: EdgeInsets.symmetric(
                                            horizontal: horizontal,
                                            vertical: 1,
                                          ),
                                          itemCount: _featuredGames.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(width: 10),
                                          itemBuilder: (context, index) {
                                            final game =
                                                _featuredGames[index];

                                            return _FeaturedGameCard(
                                              game: game,
                                              width: featuredWidth,
                                              opening: _openingGames
                                                  .contains(game.id),
                                              onTap: () => _playGame(game),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SliverToBoxAdapter(
                                    child: SizedBox(height: 35),
                                  ),
                                ],
                              ),
                            ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ScreenHeading extends StatelessWidget {
  const _ScreenHeading({
    required this.total,
    required this.onRefresh,
  });

  final int total;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);

    return Row(
      children: <Widget>[
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: accent.withOpacity(.12),
            borderRadius: BorderRadius.circular(13),
          ),
          alignment: Alignment.center,
          child: AppSvgIcon('games', size: 24, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Games',
                style: TextStyle(
                  color: text,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.7,
                  height: 1.08,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Choose a game and start playing',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        _RoundAction(
          tooltip: 'Refresh games',
          onTap: onRefresh,
          child: AppSvgIcon('refresh', size: 19, color: muted),
        ),
      ],
    );
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.horizontalPadding,
  });

  final List<CatalogCategory> categories;
  final String selected;
  final ValueChanged<String> onSelected;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final options = <CatalogCategory>[
      const CatalogCategory(id: 'all', name: 'All'),
      ...categories,
    ];

    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding:
            EdgeInsets.fromLTRB(horizontalPadding, 14, horizontalPadding, 1),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final category = options[index];
          final active = category.id == selected;
          final accent = accentColor(context);
          final muted = mutedText(context);

          return InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => onSelected(category.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? accent.withOpacity(.13)
                    : pillColor(context),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: active
                      ? accent.withOpacity(.35)
                      : lineColor(context),
                ),
              ),
              child: Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? accent : muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.count,
  });

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 34,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: text,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
              ),
            ),
          ),
          Container(
            constraints: const BoxConstraints(minHeight: 25),
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark
                  ? Colors.white.withOpacity(.055)
                  : const Color(0xFFF0F1F3),
              border: Border.all(color: lineColor(context)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count available',
              style: TextStyle(
                color: muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchesPanel extends StatelessWidget {
  const _MatchesPanel({
    required this.games,
    required this.imageSize,
    required this.playWidth,
    required this.openingGames,
    required this.onPlay,
  });

  final List<CatalogGame> games;
  final double imageSize;
  final double playWidth;
  final Set<String> openingGames;
  final ValueChanged<CatalogGame> onPlay;

  @override
  Widget build(BuildContext context) {
    if (games.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        decoration: BoxDecoration(
          color: panelColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: lineColor(context)),
        ),
        child: Center(
          child: Text(
            'No games are available in this category.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: mutedText(context),
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    final compact = MediaQuery.sizeOf(context).width <= 390;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 7 : 10,
      ),
      decoration: BoxDecoration(
        color: panelColor(context),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: lineColor(context)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(
              Theme.of(context).brightness == Brightness.dark ? .14 : .045,
            ),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          for (var index = 0; index < games.length; index++) ...<Widget>[
            if (index > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: lineColor(context).withOpacity(.72),
              ),
            _MatchRow(
              game: games[index],
              imageSize: imageSize,
              playWidth: playWidth,
              opening: openingGames.contains(games[index].id),
              onTap: () => onPlay(games[index]),
            ),
          ],
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.game,
    required this.imageSize,
    required this.playWidth,
    required this.opening,
    required this.onTap,
  });

  final CatalogGame game;
  final double imageSize;
  final double playWidth;
  final bool opening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 390;
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);

    return InkWell(
      onTap: opening ? null : onTap,
      borderRadius: BorderRadius.circular(13),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 1,
          vertical: compact ? 8 : 10,
        ),
        child: Row(
          children: <Widget>[
            _GameImage(
              game: game,
              width: imageSize,
              height: imageSize,
              radius: compact ? 11 : 13,
            ),
            SizedBox(width: compact ? 9 : 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: <Widget>[
                      _MetaChip(
                        label: _prettyCategory(game.category),
                        icon: 'games',
                      ),
                      if (game.rating > 0)
                        _MetaChip(
                          label: game.rating.toStringAsFixed(1),
                          icon: 'star',
                        ),
                      if (game.ageRating.isNotEmpty)
                        _MetaChip(label: game.ageRating),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    game.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: text,
                      fontSize: compact ? 12.5 : 14,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.22,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    game.developer.isNotEmpty
                        ? game.developer
                        : (game.description.isNotEmpty
                            ? game.description
                            : 'Tap to start playing'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: muted,
                      fontSize: compact ? 9.5 : 10.5,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            _PlayGameButton(
              width: playWidth,
              opening: opening,
              onTap: onTap,
            ),
          ],
        ),
      ),
    );
  }

  String _prettyCategory(String raw) {
    if (raw.isEmpty) return 'Game';

    return raw
        .replaceAll('-', ' ')
        .replaceAll('_', ' ')
        .split(' ')
        .map((word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.label,
    this.icon,
  });

  final String label;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = mutedText(context);

    final iconColor =
        icon == 'star' ? const Color(0xFFE4B64A) : accentColor(context);

    return Container(
      constraints: const BoxConstraints(minHeight: 19),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withOpacity(.055)
            : const Color(0xFFF2F4F7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lineColor(context).withOpacity(.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            AppSvgIcon(icon!, size: 10, color: iconColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: muted,
              fontSize: 8.5,
              height: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayGameButton extends StatelessWidget {
  const _PlayGameButton({
    required this.width,
    required this.opening,
    required this.onTap,
  });

  final double width;
  final bool opening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = accentColor(context);

    return Semantics(
      button: true,
      label: 'Play game',
      child: InkWell(
        onTap: opening ? null : onTap,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: width,
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: opening
              ? SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF071A31)
                        : Colors.white,
                  ),
                )
              : Text(
                  'PLAY GAME',
                  maxLines: 1,
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF071A31)
                        : Colors.white,
                    fontSize: 8.5,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: .22,
                  ),
                ),
        ),
      ),
    );
  }
}

class _FeaturedHeading extends StatelessWidget {
  const _FeaturedHeading({
    required this.onPrevious,
    required this.onNext,
  });

  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);

    return SizedBox(
      height: 34,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Featured Games',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: text,
                fontSize: 17,
                height: 1.2,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
              ),
            ),
          ),
          _RoundAction(
            tooltip: 'Scroll left',
            onTap: onPrevious,
            child: AppSvgIcon('back', size: 17, color: muted),
          ),
          const SizedBox(width: 7),
          _RoundAction(
            tooltip: 'Scroll right',
            onTap: onNext,
            child: AppSvgIcon('chevron-right', size: 17, color: muted),
          ),
        ],
      ),
    );
  }
}

class _FeaturedGameCard extends StatelessWidget {
  const _FeaturedGameCard({
    required this.game,
    required this.width,
    required this.opening,
    required this.onTap,
  });

  final CatalogGame game;
  final double width;
  final bool opening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: width,
      child: Material(
        color: panelColor(context),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: opening ? null : onTap,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _GameImage(
                game: game,
                width: width,
                height: width * 4 / 3,
                radius: 0,
                fit: BoxFit.cover,
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 13, 8, 9),
                  color: dark
                      ? const Color(0xE60F0F0F)
                      : const Color(0xE6202124),
                  child: Text(
                    game.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (opening)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withOpacity(.38),
                    child: const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameImage extends StatelessWidget {
  const _GameImage({
    required this.game,
    required this.width,
    required this.height,
    required this.radius,
    this.fit = BoxFit.cover,
  });

  final CatalogGame game;
  final double width;
  final double height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final candidate =
        game.cover.trim().isNotEmpty ? game.cover : game.icon;

    final uri = BrowseItCatalogApi.instance.resolveRemote(candidate);
    final accent = accentColor(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: uri == null
            ? _ImagePlaceholder(accent: accent)
            : Image.network(
                uri.toString(),
                width: width,
                height: height,
                fit: fit,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) =>
                    _ImagePlaceholder(accent: accent),
                frameBuilder: (context, child, frame, sync) {
                  if (sync || frame != null) return child;

                  return _ImagePlaceholder(accent: accent);
                },
              ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({
    required this.accent,
  });

  final Color accent;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: softColor(context),
      child: Center(
        child: AppSvgIcon(
          'games',
          size: 25,
          color: accent.withOpacity(.68),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: pillColor(context),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    final accent = accentColor(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: accent,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Loading games…',
            style: TextStyle(
              color: mutedText(context),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppSvgIcon('games', size: 36, color: muted),
            const SizedBox(height: 14),
            Text(
              'Games are unavailable',
              style: TextStyle(
                color: text,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: muted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Try again',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}