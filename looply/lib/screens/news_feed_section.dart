import 'dart:async';

import 'package:material_ui/material_ui.dart';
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
    final text = '${article.title} ${article.summary} ${article.publisher}'.toLowerCase();
    switch (_activeCategory) {
      case 'África':
        return RegExp(r'\b(africa|african|africanews|africa report|theafricareport|dailymaverick|afcon|caf|angola|nigeria|kenya|ghana|south africa|moçambique|mozambique)\b').hasMatch(text);
      case 'Europa':
        return RegExp(r'\b(europe|european|europa|european union|eu commission|euronews|france|france24|dw|germany|ukraine|britain|british)\b').hasMatch(text);
      case 'Ásia':
        return RegExp(r'\b(asia|asian|china|japan|india|korea|taiwan|singapore|channelnewsasia|thehindu|pakistan|bangladesh|scmp|nikkei)\b').hasMatch(text);
      case 'Tecnologia':
        return RegExp(r'\b(technology|tech|artificial intelligence|ai|software|hardware|smartphone|cybersecurity|startup|the verge|theverge|ars technica|arstechnica)\b').hasMatch(text);
      case 'Futebol':
        return RegExp(r'\b(futebol|football|soccer|liga|seleção|champions|afcon|africa cup|fifa|caf|cafonline|espn|premier league|la liga)\b').hasMatch(text);
      case 'Política':
        return RegExp(r'\b(política|politica|eleição|eleicoes|presidente|governo|parlamento|partido|election|minister)\b').hasMatch(text);
      case 'Sociedade':
        return RegExp(r'\b(sociedade|community|educação|saúde|hospital|crime|justiça|society|school|people)\b').hasMatch(text);
      default:
        return true;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final offline = await NewsService.loadOfflineFeed();
      if (!mounted) return;
      if (offline.isNotEmpty) {
        setState(() {
          _articles = offline;
          _loading = false;
          _failed = false;
        });
      }
      final articles = await NewsService.fetchLatest();
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _loading = false;
        _failed = articles.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _articles.isEmpty;
      });
    }
  }

  Future<void> refresh() async {
    try {
      final articles = await NewsService.fetchLatest(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _articles = articles;
        _loading = false;
        _failed = articles.isEmpty;
        _visibleCount = 12;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _articles.isEmpty;
      });
    }
  }

  /// Chamado pela rolagem principal: acrescenta o próximo lote sem botão
  /// intermediário, até esgotar os artigos devolvidos pela API internacional GDELT.
  void loadMoreIfNeeded() {
    if (!mounted || _loading || _failed || _loadMoreScheduled) return;
    final total = _articles.where(_matchesCategory).length;
    if (_visibleCount >= total) return;
    _loadMoreScheduled = true;
    setState(() => _visibleCount = (_visibleCount + 12).clamp(0, total).toInt());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreScheduled = false;
    });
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

  void _open(NewsArticle article) {
    activityController.log(ActivityKind.site, article.title, article.url);
    unawaited(NewsService.saveOpenedArticle(article));
    Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => NewsArticleScreen(article: article)));
  }

  void _toggleBookmark(NewsArticle article) {
    final current = bookmarksController.entries.where((entry) => entry.url == article.url).toList(growable: false);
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
    final surface = widget.isScrolled ? pageBg(context) : settingsCardColor(context);
    final visibleArticles = _articles.where(_matchesCategory).toList(growable: false);

    if (_loading && _articles.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 35),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(23)),
        child: const Center(child: BrowseItLoader(size: 48, strokeWidth: 5)),
      );
    }

    if (_failed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(23)),
        child: Column(children: [
          AppSvgIcon('search-engine', size: 25, color: muted),
          const SizedBox(height: 9),
          Text('Não foi possível carregar o feed.', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Verifica a ligação ou tenta atualizar o feed.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () {
              setState(() {
                _loading = true;
                _failed = false;
              });
              refresh();
            },
            icon: AppSvgIcon('refresh', size: 24, color: muted),
            label: Text('Tentar novamente', style: TextStyle(color: text, fontWeight: FontWeight.w500)),
          ),
        ]),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
      padding: EdgeInsets.fromLTRB(widget.isScrolled ? 18 : 12, 5, widget.isScrolled ? 18 : 12, 5),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(widget.isScrolled ? 0 : 13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showCategoryBar)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 3),
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  return BrowseItCategoryPill(
                    label: category,
                    selected: _activeCategory == category,
                    onTap: () => setState(() {
                      _category = category;
                      _visibleCount = 12;
                    }),
                  );
                },
              ),
            ),
          Divider(height: 1, color: lineColor(context)),
          if (visibleArticles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Ainda não há notícias nesta categoria.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _loading = true;
                      _failed = false;
                    });
                    refresh();
                  },
                  icon: AppSvgIcon('refresh', size: 24, color: muted),
                  label: Text('Atualizar notícias', style: TextStyle(color: text, fontWeight: FontWeight.w500)),
                ),
              ]),
            )
          else
            for (var index = 0; index < visibleArticles.length.clamp(0, _visibleCount); index++) ...[
              AnimatedBuilder(
                animation: bookmarksController,
                builder: (context, _) => _NewsTile(
                  article: visibleArticles[index],
                  relativeDate: _relativeDate(visibleArticles[index].publishedAt),
                  expanded: widget.isScrolled,
                  isBookmarked: bookmarksController.contains(visibleArticles[index].url),
                  onTap: () => _open(visibleArticles[index]),
                  onBookmark: () => _toggleBookmark(visibleArticles[index]),
                ),
              ),
              if (index < visibleArticles.length.clamp(0, _visibleCount) - 1)
                Divider(height: 1, indent: 2, endIndent: 2, color: lineColor(context)),
            ],
        ],
      ),
    );
  }
}

class _NewsTile extends StatelessWidget {
  const _NewsTile({
    required this.article,
    required this.relativeDate,
    required this.expanded,
    required this.onTap,
    required this.isBookmarked,
    required this.onBookmark,
  });

  final NewsArticle article;
  final String relativeDate;
  final bool expanded;
  final VoidCallback onTap;
  final bool isBookmarked;
  final VoidCallback onBookmark;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeInOutCubic,
          padding: EdgeInsets.symmetric(
            vertical: expanded ? 17 : 12,
            horizontal: expanded ? 2 : 1,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(article.publisher, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .1))),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onBookmark,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 2, 2),
                        child: AppSvgIcon(
                          isBookmarked ? 'heart-filled' : 'heart',
                          size: 21,
                          color: isBookmarked ? const Color(0xFFE85D93) : muted,
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 5),
                  Text(article.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 13.5, height: 1.32, fontWeight: FontWeight.w600)),
                  if (article.summary.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(article.summary, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 11.5, height: 1.32)),
                  ],
                  const SizedBox(height: 7),
                  Text(relativeDate, style: TextStyle(color: muted, fontSize: 10.5)),
                ]),
              ),
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 112,
                  height: 98,
                  child: article.imageUrl == null
                      ? ColoredBox(
                          color: pillColor(context),
                          child: Center(child: AppSvgIcon('search-engine', color: muted, size: 25)),
                        )
                      : QualityNetworkImage(
                          url: article.imageUrl!,
                          fallback: ColoredBox(
                            color: pillColor(context),
                            child: Center(child: AppSvgIcon('search-engine', color: muted, size: 25)),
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
