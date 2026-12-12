import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../shell/slide_up_push_route.dart';
import '../services/news_service.dart';
import '../browser_library.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/category_pill.dart';
import '../widgets/looply_loader.dart';
import '../widgets/quality_network_image.dart';
import 'news_article_screen.dart';
import 'news_compose_screen.dart';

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

  static const List<String> _categories = <String>[
    'Para si', 'África', 'Europa', 'Ásia', 'Tecnologia', 'Futebol', 'Política', 'Sociedade',
  ];
  String get _activeCategory => widget.category ?? _category;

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

  void addLocalArticle(NewsArticle article) {
    if (!mounted) return;
    setState(() {
      _articles = <NewsArticle>[article, ..._articles.where((item) => item.url != article.url)];
      _category = 'Para si';
      _visibleCount = 12;
      _failed = false;
    });
  }

  void loadMoreIfNeeded() {
    if (!mounted || _loading || _failed || _loadMoreScheduled) return;
    final total = _articles.where(_matchesCategory).length;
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

  Future<void> _publish() async {
    final result = await Navigator.of(context).push<NewsArticle>(BrowseItSlideUpRoute<NewsArticle>(builder: (_) => const NewsComposeScreen()));
    if (result == null || !mounted) return;
    setState(() { _articles = <NewsArticle>[result, ..._articles.where((item) => item.url != result.url)]; _category = 'Para si'; _visibleCount = 12; });
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    // O feed é uma timeline, não um card de sites: usa o fundo da página.
    final surface = pageBg(context);
    final visibleArticles = _articles.where(_matchesCategory).toList(growable: false);

    if (_loading && _articles.isEmpty) {
      return Container(width: double.infinity, color: surface, padding: const EdgeInsets.symmetric(vertical: 35), child: const Center(child: BrowseItLoader(size: 42, strokeWidth: 3.5)));
    }
    if (_failed) {
      return Container(width: double.infinity, color: surface, padding: const EdgeInsets.fromLTRB(18, 22, 18, 18), child: Column(children: [
        AppSvgIcon('search-engine', size: 25, color: muted), const SizedBox(height: 9),
        Text('Não foi possível carregar o feed.', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4), Text('Verifica a ligação ou tenta atualizar o feed.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
        const SizedBox(height: 12), TextButton.icon(onPressed: () { setState(() { _loading = true; _failed = false; }); refresh(); }, icon: AppSvgIcon('refresh', size: 22, color: muted), label: Text('Tentar novamente', style: TextStyle(color: text, fontWeight: FontWeight.w500))),
      ]));
    }

    final count = visibleArticles.length.clamp(0, _visibleCount).toInt();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 360), curve: Curves.easeInOutCubicEmphasized,
      padding: EdgeInsets.fromLTRB(widget.isScrolled ? 18 : 0, 4, widget.isScrolled ? 18 : 0, 5),
      decoration: BoxDecoration(color: surface),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.showCategoryBar) SizedBox(height: 38, child: Row(children: [
          Expanded(child: ListView.separated(
            scrollDirection: Axis.horizontal, itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 2),
            itemBuilder: (context, index) {
              final category = _categories[index];
              return BrowseItCategoryPill(label: category, selected: _activeCategory == category, compact: true, onTap: () => setState(() { _category = category; _visibleCount = 12; }));
            },
          )),
          const SizedBox(width: 7),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _publish,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: Icon(Symbols.edit_rounded, size: 21, color: mainText(context)),
            ),
          ),
        ])),
        Divider(height: 1, color: lineColor(context)),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 420), reverseDuration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeInOutCubicEmphasized, switchOutCurve: Curves.easeInOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, .018), end: Offset.zero).animate(animation), child: child)),
          child: Column(key: ValueKey<String>(_activeCategory), children: [
            if (count == 0) Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Ainda não há notícias nesta categoria.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 8), TextButton.icon(onPressed: refresh, icon: AppSvgIcon('refresh', size: 22, color: muted), label: Text('Atualizar notícias', style: TextStyle(color: text, fontWeight: FontWeight.w500))),
            ])) else for (var index = 0; index < count; index++) ...[
              AnimatedBuilder(animation: bookmarksController, builder: (context, _) => _NewsTile(
                key: ValueKey(visibleArticles[index].id), article: visibleArticles[index],
                relativeDate: _relativeDate(visibleArticles[index].publishedAt),
                isBookmarked: bookmarksController.contains(visibleArticles[index].url),
                onOpen: () => _open(visibleArticles[index]), onComments: () => _open(visibleArticles[index], comments: true),
                onBookmark: () => _toggleBookmark(visibleArticles[index]),
                onShare: () => _share(visibleArticles[index]), onRepost: () => _repost(visibleArticles[index]),
              )),
              if (index < count - 1) Divider(height: 1, indent: 1, endIndent: 1, color: lineColor(context)),
            ],
          ]),
        ),
      ]),
    );
  }

  Future<void> _share(NewsArticle article) async {
    try {
      await const MethodChannel('looply/native_ui').invokeMethod<void>('shareText', {'text': '${article.title}\n${article.url}', 'subject': article.title});
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: '${article.title}\n${article.url}'));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ligação copiada.')));
    }
  }

  Future<void> _repost(NewsArticle article) async {
    final repost = await NewsService.repostLocally(article);
    if (!mounted) return;
    setState(() { _articles = <NewsArticle>[repost, ..._articles.where((item) => item.url != repost.url)]; });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Republicação guardada no teu feed local.')));
  }
}

class _NewsTile extends StatefulWidget {
  const _NewsTile({super.key, required this.article, required this.relativeDate, required this.isBookmarked, required this.onOpen, required this.onComments, required this.onBookmark, required this.onShare, required this.onRepost});
  final NewsArticle article;
  final String relativeDate;
  final bool isBookmarked;
  final Future<void> Function() onOpen;
  final Future<void> Function() onComments;
  final VoidCallback onBookmark;
  final VoidCallback onShare;
  final VoidCallback onRepost;
  @override
  State<_NewsTile> createState() => _NewsTileState();
}

class _NewsTileState extends State<_NewsTile> {
  bool _liked = false;
  int _likes = 0;
  int _views = 0;
  int _comments = 0;
  String get _key => base64Url.encode(utf8.encode(widget.article.id)).replaceAll('=', '');

  @override
  void initState() { super.initState(); _restore(); }
  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final rawComments = prefs.getString('browseit_news_comments_${base64Url.encode(utf8.encode(widget.article.id))}');
    final viewCount = await NewsService.articleViews(widget.article);
    var commentCount = 0;
    if (rawComments != null) {
      try { final decoded = jsonDecode(rawComments); if (decoded is List) commentCount = decoded.length; } catch (_) {}
    }
    if (!mounted) return;
    setState(() { _liked = prefs.getBool('browseit_news_like_$_key') ?? false; _likes = prefs.getInt('browseit_news_like_count_$_key') ?? 0; _views = viewCount; _comments = commentCount; });
  }

  Future<void> _toggleLike() async {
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
    if (host == null || host.isEmpty) return null;
    return 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128';
  }

  Widget _publisherAvatar(BuildContext context) {
    final favicon = _faviconUrl(widget.article.url);
    final letter = widget.article.publisher.trim().isEmpty
        ? 'B'
        : widget.article.publisher.trim().substring(0, 1).toUpperCase();
    return ClipOval(
      child: SizedBox(
        width: 38,
        height: 38,
        child: favicon == null
            ? _avatarFallback(context, letter)
            : QualityNetworkImage(
                url: favicon,
                width: 38,
                height: 38,
                fit: BoxFit.cover,
                minWidth: 1,
                minHeight: 1,
                fallback: _avatarFallback(context, letter),
              ),
      ),
    );
  }

  Widget _avatarFallback(BuildContext context, String letter) => ColoredBox(
        color: pillColor(context),
        child: Center(child: Text(letter, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w700, fontSize: 14))),
      );

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);
    final summary = widget.article.summary.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          _publisherAvatar(context),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.article.publisher, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text('${widget.article.url.startsWith('browseit://') ? 'BrowseIt' : (Uri.tryParse(widget.article.url)?.host ?? widget.article.publisher)}  ·  ${widget.relativeDate}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 11.5)),
          ])),
          if (widget.isBookmarked)
            Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Symbols.bookmark_rounded, size: 19, color: accent)),
        ]),
        const SizedBox(height: 12),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(_open()),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.article.title, style: TextStyle(color: text, fontSize: 16, height: 1.36, fontWeight: FontWeight.w500)),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(summary, style: TextStyle(color: text, fontSize: 15.5, height: 1.4)),
            ],
            if (widget.article.imageUrl != null && widget.article.imageUrl!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(17),
                child: QualityNetworkImage(
                  url: widget.article.imageUrl!,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  fallback: ColoredBox(
                    color: pillColor(context),
                    child: Center(child: Icon(Symbols.image_not_supported_rounded, size: 28, color: muted)),
                  ),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 11),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _FeedAction(icon: Symbols.chat_bubble_outline_rounded, label: _compact(_comments), color: muted, onTap: () { unawaited(_openComments()); }),
            _FeedAction(icon: Symbols.repeat_rounded, label: '', color: muted, onTap: widget.onRepost),
            _FeedAction(icon: _liked ? Symbols.favorite_rounded : Symbols.favorite_border_rounded, label: _compact(_likes), color: _liked ? const Color(0xFFE85D93) : muted, onTap: _toggleLike),
            _FeedAction(icon: Symbols.bar_chart_rounded, label: _compact(_views), color: muted, onTap: null),
            _FeedAction(icon: Symbols.share_rounded, label: '', color: muted, onTap: widget.onShare),
          ],
        ),
      ]),
    );
  }

  String _compact(int value) => value >= 1000000 ? '${(value / 1000000).toStringAsFixed(1)}M' : value >= 1000 ? '${(value / 1000).toStringAsFixed(1)}k' : '$value';
}

class _FeedAction extends StatelessWidget {
  const _FeedAction({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 21, color: color),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: color, fontSize: 11.5)),
            ],
          ]),
        ),
      );
}
