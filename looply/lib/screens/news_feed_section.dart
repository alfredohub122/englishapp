import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth_service.dart';
import '../widgets/browseit_snackbar.dart';
import '../services/news_service.dart';
import '../shell/slide_up_push_route.dart';
import '../browser_library.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/category_pill.dart';
import '../widgets/looply_loader.dart';
import '../widgets/quality_network_image.dart';
import '../widgets/looply_popup.dart';
import 'news_article_screen.dart';

class NewsFeedSection extends StatefulWidget {
  const NewsFeedSection({super.key, this.isScrolled = false, this.category, this.showCategoryBar = true});
  final bool isScrolled;
  final String? category;
  final bool showCategoryBar;
  @override
  State<NewsFeedSection> createState() => NewsFeedSectionState();
}

class NewsFeedSectionState extends State<NewsFeedSection> {
  List<NewsArticle> _articles = const <NewsArticle>[];
  bool _loading = true;
  bool _failed = false;
  bool _loadMoreScheduled = false;
  int _visibleCount = 12;
  String _category = 'Para si';
  List<NewsArticle>? _cachedSourceArticles;
  String _cachedCategory = '';
  List<NewsArticle> _cachedVisibleArticles = const <NewsArticle>[];

  static const List<String> _categories = <String>[
    'Para si', 'África', 'Europa', 'Ásia', 'Tecnologia', 'Futebol', 'Política', 'Sociedade',
  ];
  String get _activeCategory => widget.category ?? _category;

  List<NewsArticle> get _visibleArticles {
    if (!identical(_cachedSourceArticles, _articles) || _cachedCategory != _activeCategory) {
      _cachedSourceArticles = _articles;
      _cachedCategory = _activeCategory;
      _cachedVisibleArticles = _articles.where(_matchesCategory).toList(growable: false);
    }
    return _cachedVisibleArticles;
  }

  bool _matchesCategory(NewsArticle article) {
    if (_activeCategory == 'Para si') return true;
    final text = '${article.title} ${article.summary} ${article.publisher} ${article.content}'.toLowerCase();
    switch (_activeCategory) {
      case 'África': return RegExp(r'\b(africa|african|africanews|africa report|theafricareport|dailymaverick|afcon|caf|angola|nigeria|kenya|ghana|south africa|moçambique|mozambique|senegal|egito|egypt|tanzania|uganda|rwanda|ethiopia)\b').hasMatch(text);
      case 'Europa': return RegExp(r'\b(europe|european|europa|european union|eu commission|euronews|france|france24|dw|germany|ukraine|britain|british|spain|italy|portugal|poland|sweden|norway)\b').hasMatch(text);
      case 'Ásia': return RegExp(r'\b(asia|asian|china|japan|india|korea|taiwan|singapore|channelnewsasia|thehindu|pakistan|bangladesh|scmp|nikkei|indonesia|vietnam|thailand|malaysia)\b').hasMatch(text);
      case 'Tecnologia': return RegExp(r'\b(technology|tech|artificial intelligence|\bai\b|software|hardware|smartphone|cybersecurity|startup|the verge|theverge|ars technica|arstechnica|technologyreview|wired)\b').hasMatch(text);
      case 'Futebol': return RegExp(r'\b(futebol|football|soccer|liga|seleção|champions|afcon|africa cup|fifa|caf|cafonline|espn|premier league|la liga|bundesliga|serie a|uefa)\b').hasMatch(text);
      case 'Política': return RegExp(r'\b(política|politica|eleição|eleicoes|presidente|governo|parlamento|partido|election|minister)\b').hasMatch(text);
      case 'Sociedade': return RegExp(r'\b(sociedade|community|educação|saúde|hospital|crime|justiça|society|school|people)\b').hasMatch(text);
      default: return true;
    }
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final offline = await NewsService.loadOfflineFeed();
      if (!mounted) return;
      if (offline.isNotEmpty) setState(() { _articles = offline; _loading = false; _failed = false; });
      final articles = await NewsService.fetchLatest();
      if (!mounted) return;
      setState(() { _articles = articles; _loading = false; _failed = articles.isEmpty; });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _failed = _articles.isEmpty; });
    }
  }

  Future<void> refresh() async {
    try {
      final articles = await NewsService.fetchLatest(forceRefresh: true);
      if (!mounted) return;
      setState(() { _articles = articles; _loading = false; _failed = articles.isEmpty; _visibleCount = 12; });
    } catch (_) { if (mounted) setState(() { _loading = false; _failed = _articles.isEmpty; }); }
  }


  void loadMoreIfNeeded() {
    if (!mounted || _loading || _failed || _loadMoreScheduled) return;
    final total = _visibleArticles.length;
    if (_visibleCount >= total) return;
    _loadMoreScheduled = true;
    setState(() => _visibleCount = (_visibleCount + 12).clamp(0, total).toInt());
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreScheduled = false);
  }

  String _relativeDate(DateTime? date) {
    if (date == null) return 'Recentemente';
    final difference = DateTime.now().difference(date.toLocal());
    if (difference.isNegative || difference.inMinutes < 1) return 'Agora';
    if (difference.inMinutes < 60) return 'há ${difference.inMinutes} min';
    if (difference.inHours < 24) return 'há ${difference.inHours} h';
    if (difference.inDays < 7) return 'há ${difference.inDays} d';
    final value = date.toLocal();
    return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}';
  }

  Future<void> _open(NewsArticle article, {bool comments = false}) async {
    activityController.log(ActivityKind.site, article.title, article.url);
    await NewsService.saveOpenedArticle(article);
    if (!mounted) return;
    await Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => NewsArticleScreen(article: article, openComments: comments)));
  }

  void _toggleBookmark(NewsArticle article) {
    final current = bookmarksController.entries.where((entry) => entry.url == article.url).toList(growable: false);
    if (current.isNotEmpty) { bookmarksController.remove(current.first.id); } else { bookmarksController.add(article.title, article.url); }
  }


  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final surface = pageBg(context);

    if (_loading && _articles.isEmpty) {
      return SliverToBoxAdapter(
        child: Container(
          width: double.infinity,
          color: surface,
          padding: const EdgeInsets.symmetric(vertical: 35),
          child: const Center(child: BrowseItLoader(size: 42, strokeWidth: 3.5)),
        ),
      );
    }

    if (_failed) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final reloadButtonBg = isDark ? const Color(0xFFF2F2F2) : const Color(0xFF2A2A2A);
      final reloadButtonFg = isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF5F5F5);
      return SliverToBoxAdapter(
        child: Container(
          width: double.infinity,
          color: surface,
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: Column(children: [
            Text('Não foi possível carregar o feed.', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Verifica a ligação ou tenta atualizar o feed.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: reloadButtonBg,
                foregroundColor: reloadButtonFg,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () { setState(() { _loading = true; _failed = false; }); refresh(); },
              child: const Text('Recarregar', style: TextStyle(fontWeight: FontWeight.w500)),
            ),
          ]),
        ),
      );
    }

    final visibleArticles = _visibleArticles;
    final count = visibleArticles.length.clamp(0, _visibleCount).toInt();
    const horizontal = 0.0;
    final slivers = <Widget>[];

    if (widget.showCategoryBar) {
      slivers.add(SliverToBoxAdapter(
        child: Container(
          color: surface,
          padding: EdgeInsets.fromLTRB(horizontal, 4, horizontal, 5),
          child: SizedBox(height: 44, child: Row(children: [
            Expanded(child: BrowseItUnderlineTabs(
              categories: _categories,
              selected: _activeCategory,
              onSelected: (category) => setState(() { _category = category; _visibleCount = 12; }),
              height: 44,
              labelPadding: const EdgeInsets.symmetric(horizontal: 10),
            )),
          ])),
        ),
      ));
    }

    slivers.add(SliverToBoxAdapter(
      child: Container(
        color: surface,
        padding: EdgeInsets.symmetric(horizontal: horizontal),
        child: Divider(height: 1, color: lineColor(context)),
      ),
    ));

    if (count == 0) {
      slivers.add(SliverToBoxAdapter(
        child: Container(
          color: surface,
          padding: EdgeInsets.fromLTRB(horizontal + 18, 20, horizontal + 18, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Ainda não há notícias nesta categoria.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: refresh,
              icon: AppSvgIcon('refresh', size: 22, color: muted),
              label: Text('Atualizar notícias', style: TextStyle(color: text, fontWeight: FontWeight.w500)),
            ),
          ]),
        ),
      ));
    } else {
      slivers.add(SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: horizontal),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              if (index.isOdd) {
                return Divider(height: 1, indent: 1, endIndent: 1, color: lineColor(context));
              }
              final articleIndex = index ~/ 2;
              final article = visibleArticles[articleIndex];
              return Container(
                color: surface,
                child: AnimatedBuilder(
                  animation: bookmarksController,
                  builder: (context, _) => _NewsTile(
                    key: ValueKey(article.id),
                    article: article,
                    relativeDate: _relativeDate(article.publishedAt),
                    isBookmarked: bookmarksController.contains(article.url),
                    onOpen: () => _open(article),
                    onComments: () => _open(article, comments: true),
                    onBookmark: () => _toggleBookmark(article),
                  ),
                ),
              );
            },
            childCount: count * 2 - 1,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
          ),
        ),
      ));
    }

    return SliverMainAxisGroup(slivers: slivers);
  }


}

class _NewsTile extends StatefulWidget {
  const _NewsTile({super.key, required this.article, required this.relativeDate, required this.isBookmarked, required this.onOpen, required this.onComments, required this.onBookmark});
  final NewsArticle article;
  final String relativeDate;
  final bool isBookmarked;
  final Future<void> Function() onOpen;
  final Future<void> Function() onComments;
  final VoidCallback onBookmark;
  @override
  State<_NewsTile> createState() => _NewsTileState();
}

class _NewsTileState extends State<_NewsTile> {
  bool _liked = false;
  bool _bookmarked = false;
  bool _faviconFailed = false;
  int _likes = 0;
  int _views = 0;
  int _comments = 0;

  String get _key => base64Url.encode(utf8.encode(widget.article.id)).replaceAll('=', '');
  @override
  void initState() {
    super.initState();
    _bookmarked = widget.isBookmarked;
    _restore();
  }

  @override
  void didUpdateWidget(covariant _NewsTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.url != widget.article.url) {
      _faviconFailed = false;
      _bookmarked = widget.isBookmarked;
    } else if (oldWidget.isBookmarked != widget.isBookmarked) {
      _bookmarked = widget.isBookmarked;
    }
  }

  void _toggleBookmark() {
    setState(() => _bookmarked = !_bookmarked);
    widget.onBookmark();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final rawComments = prefs.getString('browseit_news_comments_${_key}');
    final viewCount = await NewsService.articleViews(widget.article);
    var commentCount = 0;
    if (rawComments != null) {
      try {
        final decoded = jsonDecode(rawComments);
        if (decoded is List) commentCount = decoded.length;
      } catch (_) {}
    }
    var liked = prefs.getBool('browseit_news_like_$_key') ?? false;
    if (widget.article.isCommunityPost) {
      try { liked = await NewsService.communityLikeState(widget.article); } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _liked = liked;
      _likes = widget.article.isCommunityPost
          ? widget.article.likeCount
          : (prefs.getInt('browseit_news_like_count_$_key') ?? 0);
      _views = widget.article.isCommunityPost ? widget.article.viewCount : viewCount;
      _comments = widget.article.isCommunityPost ? widget.article.commentCount : commentCount;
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
        if (mounted) showBrowseItSnackbar(context, SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
      }
      return;
    }
    final next = !_liked;
    final count = (_likes + (next ? 1 : -1)).clamp(0, 1 << 30).toInt();
    setState(() { _liked = next; _likes = count; });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('browseit_news_like_$_key', next);
    await prefs.setInt('browseit_news_like_count_$_key', count);
  }

  Future<void> _open() async {
    final count = await NewsService.recordArticleView(widget.article);
    if (mounted) setState(() => _views = count);
    await widget.onOpen();
    if (mounted) await _restore();
  }

  Future<void> _openComments() async {
    final count = await NewsService.recordArticleView(widget.article);
    if (mounted) setState(() => _views = count);
    await widget.onComments();
    if (mounted) await _restore();
  }


  String? _faviconUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    final host = uri?.host.toLowerCase();
    if (host == null || host.isEmpty || rawUrl.startsWith('browseit://')) return null;
    return 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128';
  }

  Widget? _publisherAvatar(double size) {
    final ownPhoto = widget.article.isMine ? authController.value?.photoUrl : null;
    final avatarUrl = widget.article.isCommunityPost
        ? (widget.article.authorAvatarUrl ?? ownPhoto)
        : _faviconUrl(widget.article.url);
    final favicon = avatarUrl;
    if (favicon == null || favicon.isEmpty || _faviconFailed) return null;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: QualityNetworkImage(
          url: favicon,
          width: size,
          height: size,
          fit: BoxFit.cover,
          minWidth: 1,
          minHeight: 1,
          fallback: ColoredBox(
            color: pillColor(context),
            child: Center(child: AppSvgIcon('article', size: size * .42, color: mutedText(context))),
          ),
          onError: () {
            if (mounted && !_faviconFailed) setState(() => _faviconFailed = true);
          },
        ),
      ),
    );
  }

  String _compact(int value) => value >= 1000000
      ? '${(value / 1000000).toStringAsFixed(1)}M'
      : value >= 1000
          ? '${(value / 1000).toStringAsFixed(1)} mil'
          : '$value';

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width.clamp(280.0, 720.0).toDouble();
    final text = mainText(context);
    final muted = mutedText(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final publisher = widget.article.publisher.trim().isEmpty
        ? 'BrowseIt News'
        : widget.article.publisher.trim();
    final avatarSize = (width * .092).clamp(34.0, 48.0).toDouble();
    final title = widget.article.title.trim();
    final summary = widget.article.summary.trim();
    final postCopy = summary.isEmpty ? title : '$title\n$summary';
    final imageUrl = widget.article.imageUrl?.trim();
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    final publisherAvatar = _publisherAvatar(avatarSize);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 6, 10),
              child: Row(
                children: [
                  Container(
                    width: avatarSize,
                    height: avatarSize,
                    decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle),
                    clipBehavior: Clip.antiAlias,
                    child: publisherAvatar ?? Center(
                      child: AppSvgIcon('article', size: avatarSize * .48, color: muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          publisher,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: text, fontSize: 14.8, fontWeight: FontWeight.w700, letterSpacing: -.2),
                        ),
                        const SizedBox(height: 5),
                        Text(widget.relativeDate, style: TextStyle(color: muted, fontSize: 13.2, fontWeight: FontWeight.w400)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  LooplyPopupMenuButton<String>(
                    tooltip: 'Mais opções',
                    menuWidth: 190,
                    svgIcon: 'more-vertical',
                    actions: <LooplyPopupAction<String>>[
                      LooplyPopupAction(value: 'bookmark', label: _bookmarked ? 'Remover favorito' : 'Guardar favorito', svgIcon: _bookmarked ? 'bookmark-filled' : 'bookmark'),
                    ],
                    onSelected: (value) {
                      if (value == 'bookmark') _toggleBookmark();
                    },
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(_open()),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: postCopy, style: TextStyle(color: text, fontSize: 15.6, fontWeight: FontWeight.w400, height: 1.34, letterSpacing: -.12)),
                    TextSpan(text: ' Ler mais', style: TextStyle(color: muted, fontSize: 14.5, fontWeight: FontWeight.w500, height: 1.34)),
                  ]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (hasImage)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_open()),
                child: Hero(
                  tag: 'browseit-news-image-${widget.article.id}',
                  child: QualityNetworkImage(
                    url: imageUrl!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    minWidth: 1,
                    minHeight: 1,
                    preserveOriginalAspectRatio: true,
                    fallback: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ColoredBox(color: pillColor(context)),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _FeedAction(
                    icon: _liked ? 'thumbs-up-filled' : 'thumbs-up',
                    label: _compact(_likes),
                    color: _liked ? accentColor(context) : text,
                    size: 24,
                    labelSize: 13.2,
                    onTap: _toggleLike,
                  ),
                  _FeedAction(icon: 'comment', label: _compact(_comments), color: text, size: 24, labelSize: 13.2, onTap: () => unawaited(_openComments())),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedAction extends StatelessWidget {
  const _FeedAction({required this.icon, required this.label, required this.color, required this.size, required this.labelSize, required this.onTap});
  final String icon;
  final String label;
  final Color color;
  final double size;
  final double labelSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AppSvgIcon(icon, size: size, color: color),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: color, fontSize: labelSize, height: 1)),
            ],
          ]),
        ),
      );
}