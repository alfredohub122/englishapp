import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../localization.dart';
import '../browser_library.dart';
import '../models.dart';
import '../services/news_service.dart';
import '../shell/slide_up_push_route.dart';
import '../theme.dart';
import '../widgets/browseit_snackbar.dart';
import '../widgets/category_pill.dart';
import '../widgets/looply_loader.dart';
import '../widgets/quality_network_image.dart';
import 'news_article_screen.dart';

class NewsFeedSection extends StatefulWidget {
  const NewsFeedSection({
    super.key,
    this.isScrolled = false,
    this.category,
    this.showCategoryBar = true,
  });

  final bool isScrolled;
  final String? category;
  final bool showCategoryBar;

  @override
  State<NewsFeedSection> createState() => NewsFeedSectionState();
}

class NewsFeedSectionState extends State<NewsFeedSection> {

  List<NewsArticle> _articles = const <NewsArticle>[];
  final Set<String> _dismissedArticleIds = <String>{};
  bool _loading = true;
  bool _failed = false;
  bool _loadingMore = false;
  bool _loadMoreScheduled = false;
  StreamSubscription<List<NewsArticle>>? _feedUpdateSubscription;
  int _visibleCount = 12;
  String _category = 'Para si';
  List<NewsArticle>? _cachedSourceArticles;
  String _cachedCategory = '';
  List<NewsArticle> _cachedVisibleArticles = const <NewsArticle>[];

  static const List<String> _categories = NewsService.categories;

  String get _activeCategory => widget.category ?? _category;

  List<NewsArticle> get _visibleArticles {
    if (!identical(_cachedSourceArticles, _articles) ||
        _cachedCategory != _activeCategory) {
      _cachedSourceArticles = _articles;
      _cachedCategory = _activeCategory;
      _cachedVisibleArticles = _articles
          .where(_matchesCategory)
          .toList(growable: false);
    }

    if (_dismissedArticleIds.isEmpty) return _cachedVisibleArticles;
    return _cachedVisibleArticles
        .where((article) => !_dismissedArticleIds.contains(article.id))
        .toList(growable: false);
  }

  bool _matchesCategory(NewsArticle article) {
    if (_activeCategory == 'Para si') return true;
    return article.category?.trim().toLowerCase() == _activeCategory.toLowerCase();
  }

  @override
  void didUpdateWidget(covariant NewsFeedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category) {
      _visibleCount = 12;
      _cachedSourceArticles = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureCategoryHasStories();
      });
    }
  }

  Future<void> _ensureCategoryHasStories() async {
    if (_activeCategory == 'Para si' || _visibleArticles.isNotEmpty) return;
    for (var attempt = 0; attempt < 5; attempt++) {
      if (!mounted || !NewsService.hasMoreCommunityPosts || _loadingMore) return;
      final before = _articles.length;
      await _loadNextCommunityPage();
      if (!mounted || _visibleArticles.isNotEmpty || _articles.length <= before) return;
    }
  }

  Future<void> _loadNextCommunityPage() async {
    if (_loadingMore || !NewsService.hasMoreCommunityPosts) return;
    setState(() => _loadingMore = true);
    try {
      final articles = await NewsService.fetchNextCommunityPage();
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _cachedSourceArticles = null;
        _failed = false;
      });
    } catch (_) {
      // Keep every loaded story visible; the next scroll can retry the page.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _feedUpdateSubscription = NewsService.feedUpdates.listen((articles) {
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _cachedSourceArticles = null;
        _loading = false;
        _failed = articles.isEmpty && !_loadingMore;
      });
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final offline = await NewsService.loadOfflineFeed();
      if (!mounted) return;
      if (offline.isNotEmpty) {
        // The previously saved feed is rendered before any network request.
        // The live refresh below updates it when the Worker responds.
        setState(() {
          _articles = offline;
          _cachedSourceArticles = null;
          _loading = false;
          _failed = false;
        });
      }

      final articles = await NewsService.fetchLatest();
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _cachedSourceArticles = null;
        _loading = false;
        _failed = articles.isEmpty;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _articles.isEmpty;
        });
      }
    }
  }

  Future<void> refresh() async {
    try {
      final articles = await NewsService.fetchLatest(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _dismissedArticleIds.clear();
        _loading = false;
        _failed = articles.isEmpty;
        _visibleCount = 12;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _articles.isEmpty;
        });
      }
    }
  }

  @override
  void dispose() {
    _feedUpdateSubscription?.cancel();
    super.dispose();
  }

  void _dismissArticle(NewsArticle article) {
    if (!mounted) return;
    setState(() => _dismissedArticleIds.add(article.id));
  }

  void loadMoreIfNeeded() {
    if (!mounted || _loading || _failed || _loadMoreScheduled) return;
    final total = _visibleArticles.length;
    _loadMoreScheduled = true;
    if (_visibleCount < total) {
      setState(() {
        _visibleCount = (_visibleCount + 12).clamp(0, total).toInt();
      });
    }
    final reachedLoadedEdge = _visibleCount >= math.max(0, total - 8);
    if (reachedLoadedEdge && NewsService.hasMoreCommunityPosts && !_loadingMore) {
      _loadNextCommunityPage();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
    });
  }

  String _relativeDate(DateTime? date) {
    if (date == null) return appText('recently', context);
    final difference = DateTime.now().difference(date.toLocal());
    if (difference.isNegative || difference.inMinutes < 1) return appText('now', context);
    if (difference.inMinutes < 60) return appText('minutes_ago', context).replaceAll('{count}', difference.inMinutes.toString());
    if (difference.inHours < 24) return appText('hours_ago', context).replaceAll('{count}', difference.inHours.toString());
    if (difference.inDays < 7) return appText('days_ago', context).replaceAll('{count}', difference.inDays.toString());
    final value = date.toLocal();
    return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}';
  }

  Future<void> _open(NewsArticle article) async {
    activityController.log(ActivityKind.site, article.title, article.url);
    await NewsService.saveOpenedArticle(article);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      BrowseItSlideUpRoute<void>(
        builder: (_) => NewsArticleScreen(article: article),
      ),
    );
  }

  Future<void> _openComments(NewsArticle article) async {
    activityController.log(ActivityKind.site, article.title, article.url);
    await NewsService.saveOpenedArticle(article);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      BrowseItSlideUpRoute<void>(
        builder: (_) => NewsArticleScreen(
          article: article,
          openComments: true,
        ),
      ),
    );
  }

  void _toggleBookmark(NewsArticle article) {
    final current = bookmarksController.entries
        .where((entry) => entry.url == article.url)
        .toList(growable: false);
    if (current.isNotEmpty) {
      bookmarksController.remove(current.first.id);
    } else {
      bookmarksController.add(article.title, article.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final surface = pageBg(context);
    final divider = lineColor(context);

    if (_loading && _articles.isEmpty) {
      return SliverToBoxAdapter(
        child: ColoredBox(
          color: surface,
          child: const SizedBox(
            width: double.infinity,
            height: 90,
            child: Center(
              child: BrowseItLoader(size: 42, strokeWidth: 3.5),
            ),
          ),
        ),
      );
    }

    if (_failed) {
      return SliverToBoxAdapter(
        child: Container(
          width: double.infinity,
          color: surface,
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: Column(
            children: [
              Text(
                appText('news_feed_failed', context),
                style: TextStyle(
                  color: text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                appText('news_feed_connection', context),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: muted,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor(context),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _failed = false;
                  });
                  refresh();
                },
                child: Text(
                  appText('reload', context),
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final visibleArticles = _visibleArticles;
    final count = visibleArticles.length.clamp(0, _visibleCount).toInt();
    final screenWidth = MediaQuery.sizeOf(context).width;
    final sidePadding = screenWidth > 760
        ? (screenWidth - 760) / 2 + 12
        : (screenWidth <= 380 ? 10.0 : 12.0);
    final slivers = <Widget>[];

    if (widget.showCategoryBar) {
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            color: surface,
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 5),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: BrowseItUnderlineTabs(
                      categories: _categories,
                      displayLabels: _categories.map((category) => newsCategoryText(category, context)).toList(growable: false),
                      selected: _activeCategory,
                      onSelected: (category) {
                        setState(() {
                          _category = category;
                          _visibleCount = 12;
                          _cachedSourceArticles = null;
                        });
                        _ensureCategoryHasStories();
                      },
                      height: 44,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    slivers.add(
      SliverToBoxAdapter(
        child: Container(
          color: surface,
          padding: EdgeInsets.symmetric(horizontal: sidePadding),
          child: Divider(
            height: 1,
            thickness: 1,
            color: divider,
          ),
        ),
      ),
    );

    if (count == 0) {
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            color: surface,
            padding: EdgeInsets.fromLTRB(
              sidePadding + 18,
              20,
              sidePadding + 18,
              20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  appText('no_news_category', context),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: refresh,
                  child: Text(
                    appText('refresh_news', context),
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      slivers.add(
        SliverPadding(
          padding: EdgeInsets.fromLTRB(sidePadding, 12, sidePadding, 24),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                if (index.isOdd) {
                  return SizedBox(
                    height: 1,
                    child: ColoredBox(color: divider),
                  );
                }

                final articleIndex = index ~/ 2;
                final article = visibleArticles[articleIndex];
                return ColoredBox(
                  color: surface,
                  child: AnimatedBuilder(
                    animation: bookmarksController,
                    builder: (context, _) => _NewsTile(
                      key: ValueKey(article.id),
                      article: article,
                      relativeDate: _relativeDate(article.publishedAt),
                      isBookmarked: bookmarksController.contains(article.url),
                      onOpen: () => _open(article),
                      onComments: () => _openComments(article),
                      onBookmark: () => _toggleBookmark(article),
                      onDismiss: () => _dismissArticle(article),
                    ),
                  ),
                );
              },
              childCount: count * 2,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
            ),
          ),
        ),
      );
    }

    if (_loadingMore) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 26),
            child: Center(
              child: BrowseItLoader(size: 26, strokeWidth: 2.2),
            ),
          ),
        ),
      );
    }

    return SliverMainAxisGroup(slivers: slivers);
  }
}

class _NewsTile extends StatefulWidget {
  const _NewsTile({
    super.key,
    required this.article,
    required this.relativeDate,
    required this.isBookmarked,
    required this.onOpen,
    required this.onComments,
    required this.onBookmark,
    required this.onDismiss,
  });

  final NewsArticle article;
  final String relativeDate;
  final bool isBookmarked;
  final Future<void> Function() onOpen;
  final Future<void> Function() onComments;
  final VoidCallback onBookmark;
  final VoidCallback onDismiss;

  @override
  State<_NewsTile> createState() => _NewsTileState();
}

class _NewsTileState extends State<_NewsTile> {
  Color get _textColor => mainText(context);
  Color get _mutedColor => mutedText(context);
  Color get _imagePlaceholder => panelColor(context);

  bool _bookmarked = false;
  bool _liked = false;
  int _likes = 0;

  String get _key =>
      base64Url.encode(utf8.encode(widget.article.id)).replaceAll('=', '');

  @override
  void initState() {
    super.initState();
    _bookmarked = widget.isBookmarked;
    _restore();
  }

  @override
  void didUpdateWidget(covariant _NewsTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isBookmarked != widget.isBookmarked) {
      _bookmarked = widget.isBookmarked;
    }
  }

  String get _publisher {
    final value = widget.article.publisher.trim();
    return value.isEmpty ? 'BrowseIt News' : value;
  }

  List<String> get _images => _resolveArticleImages(widget.article);

  bool get _isVideo {
    if (_readArticleFlag(widget.article, const [
      'isVideo',
      'is_video',
      'hasVideo',
      'has_video',
    ])) {
      return true;
    }
    final mediaType = _readArticleString(widget.article, const [
      'mediaType',
      'media_type',
      'type',
    ]).toLowerCase();
    final title = widget.article.title.toLowerCase();
    return mediaType.contains('video') ||
        mediaType.contains('vídeo') ||
        title.contains('vídeo') ||
        title.contains('video');
  }

  bool get _isSensitive {
    if (_readArticleFlag(widget.article, const [
      'isSensitive',
      'is_sensitive',
      'blurImage',
      'blur_image',
    ])) {
      return true;
    }
    final title = widget.article.title.toLowerCase();
    return title.contains('íntimo') ||
        title.contains('intimo') ||
        title.contains('intimidade') ||
        title.contains('explícito') ||
        title.contains('explicito');
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    var liked = prefs.getBool('browseit_news_like_$_key') ?? false;
    if (widget.article.isCommunityPost) {
      try {
        liked = await NewsService.communityLikeState(widget.article);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _liked = liked;
      _likes = widget.article.isCommunityPost
          ? widget.article.likeCount
          : (prefs.getInt('browseit_news_like_count_$_key') ?? 0);
    });
  }

  Future<void> _toggleLike() async {
    if (widget.article.isCommunityPost) {
      try {
        final liked = await NewsService.toggleCommunityLike(widget.article);
        if (!mounted) return;
        setState(() {
          _liked = liked;
          _likes = (_likes + (liked ? 1 : -1)).clamp(0, 1 << 30).toInt();
        });
      } catch (error) {
        if (mounted) {
          showBrowseItSnackbar(
            context,
            SnackBar(
              content: Text(
                error.toString().replaceFirst('Bad state: ', ''),
              ),
            ),
          );
        }
      }
      return;
    }

    final next = !_liked;
    final count = (_likes + (next ? 1 : -1)).clamp(0, 1 << 30).toInt();
    setState(() {
      _liked = next;
      _likes = count;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('browseit_news_like_$_key', next);
    await prefs.setInt('browseit_news_like_count_$_key', count);
  }

  Future<void> _open() async {
    await NewsService.recordArticleView(widget.article);
    if (!mounted) return;
    await widget.onOpen();
    if (mounted) await _restore();
  }

  Future<void> _openComments() async {
    await NewsService.recordArticleView(widget.article);
    if (!mounted) return;
    await widget.onComments();
    if (mounted) await _restore();
  }

  Future<void> _showBookmarkMenu() async {
    final renderObject = context.findRenderObject();
    final overlayObject = Overlay.of(context).context.findRenderObject();
    if (renderObject is! RenderBox || overlayObject is! RenderBox) return;

    final topLeft = renderObject.localToGlobal(
      Offset.zero,
      ancestor: overlayObject,
    );
    final rect = Rect.fromLTWH(
      topLeft.dx,
      topLeft.dy,
      renderObject.size.width,
      renderObject.size.height,
    );
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(rect, Offset.zero & overlayObject.size),
      color: popupSurfaceColor(context),
      elevation: 8,
      items: [
        PopupMenuItem<String>(
          value: 'bookmark',
          child: Text(
            _bookmarked ? appText('remove_bookmark', context) : appText('save_news', context),
            style: TextStyle(
              color: _textColor,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        PopupMenuItem<String>(
          value: 'like',
          child: Text(
            _liked ? appText('remove_like', context) : appText('like_news', context),
            style: TextStyle(
              color: _textColor,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        PopupMenuItem<String>(
          value: 'comments',
          child: Text(
            appText('view_comments', context),
            style: TextStyle(
              color: _textColor,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );

    if (!mounted || selected == null) return;
    switch (selected) {
      case 'bookmark':
        setState(() => _bookmarked = !_bookmarked);
        widget.onBookmark();
        break;
      case 'like':
        await _toggleLike();
        break;
      case 'comments':
        await _openComments();
        break;
    }
  }

  TextStyle get _titleStyle => TextStyle(
        color: _textColor,
        fontFamily: 'Roboto',
        fontSize: 16,
        height: 1.42,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.12,
      );

  TextStyle get _metaStyle => TextStyle(
        color: _mutedColor,
        fontFamily: 'Roboto',
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w400,
      );

  double _measureTitleHeight(
    BuildContext context,
    String title,
    double maxWidth,
    int maxLines,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: title, style: _titleStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return painter.height;
  }

  Widget _metadata(double availableWidth) {
    final maxSourceWidth = availableWidth * .58;
    return SizedBox(
      height: 17,
      child: Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxSourceWidth),
            child: Text(
              _publisher,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _metaStyle,
              softWrap: false,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.relativeDate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _metaStyle,
              softWrap: false,
            ),
          ),
          const SizedBox(width: 2),
          Semantics(
            button: true,
            label: appText('remove_news', context),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDismiss,
              child: const SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  child: CustomPaint(
                    size: Size(18, 18),
                    painter: _DismissIconPainter(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _image(String url, {required double width, required double height, bool first = false}) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: height,
        child: QualityNetworkImage(
          url: url,
          width: width,
          height: height,
          fit: BoxFit.cover,
          minWidth: 1,
          minHeight: 1,
          fallback: ColoredBox(color: _imagePlaceholder),
        ),
      ),
    );

    Widget displayed = image;
    if (first && _isSensitive) {
      displayed = ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Transform.scale(
          scale: 1.12,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: image,
          ),
        ),
      );
    }

    if (first && _isVideo) {
      displayed = Stack(
        fit: StackFit.expand,
        children: [
          displayed,
          Center(
            child: Container(
              width: 25,
              height: 25,
              decoration: const BoxDecoration(
                color: Color(0x94000000),
                shape: BoxShape.circle,
              ),
              child: const CustomPaint(painter: _PlayTrianglePainter()),
            ),
          ),
        ],
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_open()),
      onDoubleTap: () => unawaited(_toggleLike()),
      child: Hero(
        tag: 'browseit-news-image-${widget.article.id}',
        child: displayed,
      ),
    );
  }

  Widget _singleImageCard(
    BuildContext context,
    double availableWidth,
    String title,
    String imageUrl,
  ) {
    final imageWidth = availableWidth * .318;
    final imageHeight = imageWidth / 1.38;
    final textWidth = math.max(0.0, availableWidth - imageWidth - 10).toDouble();
    final titleHeight = _measureTitleHeight(context, title, textWidth, 3);
    const metaHeight = 17.0;
    final rowHeight = math.max(imageHeight, titleHeight + 8 + metaHeight).toDouble();

    return SizedBox(
      height: rowHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(_open()),
                  onDoubleTap: () => unawaited(_toggleLike()),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: _titleStyle,
                    ),
                  ),
                ),
                _metadata(textWidth),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _image(
            imageUrl,
            width: imageWidth,
            height: imageHeight,
            first: true,
          ),
        ],
      ),
    );
  }

  Widget _collageCard(
    BuildContext context,
    double availableWidth,
    String title,
    List<String> images,
  ) {
    final collageHeight = availableWidth <= 356 ? 82.0 : 100.0;
    final imageWidth = (availableWidth - 6) / 3;
    final shownImages = images.take(3).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(_open()),
          onDoubleTap: () => unawaited(_toggleLike()),
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _titleStyle,
            ),
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: collageHeight,
            child: Row(
              children: [
                for (var index = 0; index < 3; index++) ...[
                  if (index > 0) const SizedBox(width: 3),
                  SizedBox(
                    width: imageWidth,
                    height: collageHeight,
                    child: index < shownImages.length
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => unawaited(_open()),
                            onDoubleTap: () => unawaited(_toggleLike()),
                            child: index == 0
                                ? Hero(
                                    tag: 'browseit-news-image-${widget.article.id}',
                                    child: QualityNetworkImage(
                                      url: shownImages[index],
                                      width: imageWidth,
                                      height: collageHeight,
                                      fit: BoxFit.cover,
                                      minWidth: 1,
                                      minHeight: 1,
                                      fallback: ColoredBox(
                                        color: _imagePlaceholder,
                                      ),
                                    ),
                                  )
                                : QualityNetworkImage(
                                    url: shownImages[index],
                                    width: imageWidth,
                                    height: collageHeight,
                                    fit: BoxFit.cover,
                                    minWidth: 1,
                                    minHeight: 1,
                                    fallback: ColoredBox(
                                      color: _imagePlaceholder,
                                    ),
                                  ),
                          )
                        : ColoredBox(color: _imagePlaceholder),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        _metadata(availableWidth),
      ],
    );
  }

  Widget _textOnlyCard(
    BuildContext context,
    double availableWidth,
    String title,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(_open()),
          onDoubleTap: () => unawaited(_toggleLike()),
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _titleStyle,
            ),
          ),
        ),
        const SizedBox(height: 8),
        _metadata(availableWidth),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawTitle = widget.article.title.trim();
    final title = rawTitle.isEmpty ? appText('untitled_news', context) : rawTitle;
    final images = _images;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = math.min(constraints.maxWidth, 760.0).toDouble();
        Widget cardContent;
        if (images.length >= 2) {
          cardContent = _collageCard(context, availableWidth, title, images);
        } else if (images.isNotEmpty) {
          cardContent = _singleImageCard(
            context,
            availableWidth,
            title,
            images.first,
          );
        } else {
          cardContent = _textOnlyCard(context, availableWidth, title);
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: _showBookmarkMenu,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: cardContent,
              ),
            ),
          ),
        );
      },
    );
  }
}

List<String> _resolveArticleImages(NewsArticle article) {
  final result = <String>[];

  void addUrl(dynamic value) {
    if (value is String) {
      final url = value.trim();
      final uri = Uri.tryParse(url);
      if (uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty &&
          !result.contains(url)) {
        result.add(url);
      }
      return;
    }

    if (value is Map) {
      for (final key in const [
        'url',
        'src',
        'imageUrl',
        'image_url',
        'srcUrl',
      ]) {
        if (value[key] is String) addUrl(value[key]);
      }
      return;
    }

    if (value is Iterable) {
      for (final item in value) {
        addUrl(item);
      }
    }
  }

  addUrl(article.imageUrl);

  // Accept optional gallery fields without requiring changes to NewsArticle.
  // Older feed objects that expose only imageUrl continue to work unchanged.
  final dynamic rawArticle = article;
  final List<dynamic Function()> optionalImageGetters = [
    () => rawArticle.imageUrls,
    () => rawArticle.images,
    () => rawArticle.galleryImages,
    () => rawArticle.gallery_images,
    () => rawArticle.mediaUrls,
    () => rawArticle.media_urls,
    () => rawArticle.image_url,
  ];
  for (final getter in optionalImageGetters) {
    try {
      addUrl(getter());
    } catch (_) {
      // This field is optional in the current NewsArticle model.
    }
  }

  // Also recognize image links embedded in article HTML or Markdown content.
  final imagePattern = RegExp(
    r'''(?:src\s*=\s*["']([^"']+)["']|!?\[[^\]]*\]\((https?://[^)\s]+)\))''',
    caseSensitive: false,
  );
  for (final source in [article.summary, article.content]) {
    for (final match in imagePattern.allMatches(source)) {
      addUrl(match.group(1) ?? match.group(2));
    }
  }

  return result.take(3).toList(growable: false);
}

bool _readArticleFlag(NewsArticle article, List<String> properties) {
  final dynamic rawArticle = article;
  for (final property in properties) {
    try {
      dynamic value;
      switch (property) {
        case 'isVideo':
          value = rawArticle.isVideo;
          break;
        case 'is_video':
          value = rawArticle.is_video;
          break;
        case 'hasVideo':
          value = rawArticle.hasVideo;
          break;
        case 'has_video':
          value = rawArticle.has_video;
          break;
        case 'isSensitive':
          value = rawArticle.isSensitive;
          break;
        case 'is_sensitive':
          value = rawArticle.is_sensitive;
          break;
        case 'blurImage':
          value = rawArticle.blurImage;
          break;
        case 'blur_image':
          value = rawArticle.blur_image;
          break;
      }
      if (value == true || value == 1 || value == 'true') return true;
    } catch (_) {
      // Optional property not present on this model version.
    }
  }
  return false;
}

String _readArticleString(NewsArticle article, List<String> properties) {
  final dynamic rawArticle = article;
  for (final property in properties) {
    try {
      dynamic value;
      switch (property) {
        case 'mediaType':
          value = rawArticle.mediaType;
          break;
        case 'media_type':
          value = rawArticle.media_type;
          break;
        case 'type':
          value = rawArticle.type;
          break;
      }
      if (value is String && value.trim().isNotEmpty) return value.trim();
    } catch (_) {
      // Optional property not present on this model version.
    }
  }
  return '';
}

class _DismissIconPainter extends CustomPainter {
  const _DismissIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF666666)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final rect = Rect.fromLTWH(
      size.width * 3.5 / 24,
      size.height * 3.5 / 24,
      size.width * 17 / 24,
      size.height * 17 / 24,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(size.width * 5 / 24),
      ),
      paint,
    );

    final start = size.width * 9 / 24;
    final end = size.width * 15 / 24;
    canvas.drawLine(Offset(start, start), Offset(end, end), paint);
    canvas.drawLine(Offset(end, start), Offset(start, end), paint);
  }

  @override
  bool shouldRepaint(covariant _DismissIconPainter oldDelegate) => false;
}

class _PlayTrianglePainter extends CustomPainter {
  const _PlayTrianglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(size.width * .42, size.height * .27)
      ..lineTo(size.width * .42, size.height * .73)
      ..lineTo(size.width * .72, size.height * .5)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PlayTrianglePainter oldDelegate) => false;
}

