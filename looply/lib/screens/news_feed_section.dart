import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import '../services/news_service.dart';
import '../theme.dart';
import '../widgets/material_symbols.dart';
import 'news_article_screen.dart';

class NewsFeedSection extends StatefulWidget {
  const NewsFeedSection({super.key});

  @override
  State<NewsFeedSection> createState() => _NewsFeedSectionState();
}

class _NewsFeedSectionState extends State<NewsFeedSection> {
  List<NewsArticle> _articles = const <NewsArticle>[];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final articles = await NewsService.fetchLatest();
    if (!mounted) return;
    setState(() {
      _articles = articles;
      _loading = false;
      _failed = articles.isEmpty;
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
    Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(builder: (_) => NewsArticleScreen(article: article)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final surface = settingsCardColor(context);

    if (_loading && _articles.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 35),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(23)),
        child: const Center(child: CircularProgressIndicator.adaptive()),
      );
    }

    if (_failed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(23)),
        child: Column(children: [
          AppMaterialIcon(AppIcons.wifiSlash, size: 25, color: muted),
          const SizedBox(height: 9),
          Text('Não foi possível carregar o feed.', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('As notícias voltam a ser carregadas quando abrires novamente esta página.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
        ]),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(25)),
      child: Column(
        children: [
          for (var index = 0; index < _articles.length; index++) ...[
            _NewsTile(
              article: _articles[index],
              relativeDate: _relativeDate(_articles[index].publishedAt),
              onTap: () => _open(_articles[index]),
            ),
            if (index < _articles.length - 1)
              Divider(height: 1, indent: 2, endIndent: 2, color: lineColor(context)),
          ],
        ],
      ),
    );
  }
}

class _NewsTile extends StatelessWidget {
  const _NewsTile({required this.article, required this.relativeDate, required this.onTap});

  final NewsArticle article;
  final String relativeDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(article.publisher, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .1)),
                  const SizedBox(height: 5),
                  Text(article.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 13.5, height: 1.32, fontWeight: FontWeight.w650)),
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
                          child: Center(child: AppMaterialIcon(AppIcons.browser, color: muted, size: 25)),
                        )
                      : Image.network(
                          article.imageUrl!,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          loadingBuilder: (context, child, progress) => progress == null
                              ? child
                              : ColoredBox(
                                  color: pillColor(context),
                                  child: const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator.adaptive(strokeWidth: 2))),
                                ),
                          errorBuilder: (_, __, ___) => ColoredBox(
                            color: pillColor(context),
                            child: Center(child: AppMaterialIcon(AppIcons.browser, color: muted, size: 25)),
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
