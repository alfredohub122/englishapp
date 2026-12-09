import 'dart:io';

import 'package:http/http.dart' as http;

class NewsArticle {
  const NewsArticle({
    required this.id,
    required this.title,
    required this.publisher,
    required this.summary,
    required this.url,
    this.imageUrl,
    this.publishedAt,
  });

  final String id;
  final String title;
  final String publisher;
  final String summary;
  final String url;
  final String? imageUrl;
  final DateTime? publishedAt;
}

/// Agrega RSS do Google News com foco em fontes reconhecidas e complementa
/// as imagens a partir de og:image / twitter:image das páginas dos editores.
/// O artigo integral continua alojado e pertence à respetiva publicação.
class NewsService {
  NewsService._();

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': 'BrowseIt/1.0 (Android; news reader)',
    'Accept': 'application/rss+xml, application/xml, text/xml;q=0.9, text/html;q=0.8, */*;q=0.5',
  };

  static const String _trustedSourcesQuery =
      '(site:reuters.com OR site:apnews.com OR site:bbc.com OR site:bbc.co.uk OR site:dw.com '
      'OR site:voaportugues.com OR site:africanews.com OR site:euronews.com '
      'OR site:aljazeera.com OR site:theguardian.com)';

  static Future<List<NewsArticle>> fetchLatest() async {
    const edition = <String, String>{
      'hl': 'pt-PT',
      'gl': 'AO',
      'ceid': 'AO:pt-PT',
    };

    final feeds = await Future.wait<List<NewsArticle>>([
      _fetch(Uri.https('news.google.com', '/rss/search', <String, String>{
        ...edition,
        'q': 'Angola OR África OR Portugal $_trustedSourcesQuery',
      })),
      _fetch(Uri.https('news.google.com', '/rss/search', <String, String>{
        ...edition,
        'q': 'mundo OR economia OR ciência OR tecnologia $_trustedSourcesQuery',
      })),
    ]);

    final combined = <NewsArticle>[];
    final seen = <String>{};
    for (final feed in feeds) {
      for (final article in feed) {
        if (seen.add(article.url)) combined.add(article);
      }
    }

    // Último recurso: mantém o feed editorial do Google News quando a
    // pesquisa filtrada não está disponível na região ou na rede do utilizador.
    if (combined.isEmpty) {
      final fallback = await _fetch(Uri.https('news.google.com', '/rss', edition));
      combined.addAll(fallback);
    }

    combined.sort((a, b) {
      final aDate = a.publishedAt;
      final bDate = b.publishedAt;
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });

    final articles = combined.take(12).toList(growable: true);
    await _hydrateMissingImages(articles);
    return articles;
  }

  static Future<List<NewsArticle>> _fetch(Uri uri) async {
    try {
      final response = await http.get(uri, headers: _headers).timeout(
            const Duration(seconds: 18),
          );
      if (response.statusCode != 200) return const <NewsArticle>[];
      return parseRss(response.body);
    } catch (_) {
      return const <NewsArticle>[];
    }
  }

  static Future<void> _hydrateMissingImages(List<NewsArticle> articles) async {
    // Evita abrir demasiadas ligações em simultâneo e dá prioridade às
    // primeiras notícias que aparecem no ecrã inicial.
    for (var start = 0; start < articles.length; start += 4) {
      final batch = articles.skip(start).take(4).toList(growable: false);
      final updates = await Future.wait<String?>(
        batch.map((article) => article.imageUrl == null ? _articlePageImage(article.url) : Future<String?>.value(article.imageUrl)),
      );
      for (var index = 0; index < batch.length; index++) {
        final image = updates[index];
        if (image == null || batch[index].imageUrl != null) continue;
        final articleIndex = articles.indexWhere((item) => item.id == batch[index].id);
        if (articleIndex < 0) continue;
        final old = articles[articleIndex];
        articles[articleIndex] = NewsArticle(
          id: old.id,
          title: old.title,
          publisher: old.publisher,
          summary: old.summary,
          url: old.url,
          imageUrl: image,
          publishedAt: old.publishedAt,
        );
      }
    }
  }

  static Future<String?> _articlePageImage(String url) async {
    try {
      final response = await http.get(Uri.parse(url), headers: _headers).timeout(
            const Duration(seconds: 5),
          );
      if (response.statusCode < 200 || response.statusCode >= 400) return null;
      final html = response.body;
      final candidates = <String?>[
        _metaContent(html, property: 'og:image'),
        _metaContent(html, property: 'og:image:secure_url'),
        _metaContent(html, name: 'twitter:image'),
        _metaContent(html, name: 'twitter:image:src'),
        _metaContent(html, property: 'twitter:image'),
        _linkImage(html),
      ];
      for (final candidate in candidates) {
        final image = _normalizeImageUrl(candidate, response.request?.url ?? Uri.parse(url));
        if (image != null) return image;
      }
    } catch (_) {}
    return null;
  }

  static String? _metaContent(String html, {String? property, String? name}) {
    final tags = RegExp(r'<meta\b[^>]*>', caseSensitive: false).allMatches(html);
    for (final match in tags) {
      final tag = match.group(0) ?? '';
      final key = property ?? name;
      if (key == null) continue;
      final keyAttribute = property == null ? 'name' : 'property';
      final value = _htmlAttribute(tag, keyAttribute);
      if (value?.toLowerCase() != key.toLowerCase()) continue;
      final content = _htmlAttribute(tag, 'content');
      if (content != null && content.trim().isNotEmpty) return _decodeEntities(content.trim());
    }
    return null;
  }

  static String? _linkImage(String html) {
    final tags = RegExp(r'<link\b[^>]*>', caseSensitive: false).allMatches(html);
    for (final match in tags) {
      final tag = match.group(0) ?? '';
      final rel = _htmlAttribute(tag, 'rel')?.toLowerCase() ?? '';
      if (rel != 'image_src') continue;
      return _htmlAttribute(tag, 'href');
    }
    return null;
  }

  static String? _normalizeImageUrl(String? candidate, Uri pageUri) {
    if (candidate == null || candidate.trim().isEmpty) return null;
    try {
      final uri = pageUri.resolve(_decodeEntities(candidate.trim()));
      if ((uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
        return uri.scheme == 'http' ? uri.replace(scheme: 'https').toString() : uri.toString();
      }
    } catch (_) {}
    return null;
  }

  static List<NewsArticle> parseRss(String xml) {
    final items = RegExp(r'<item\b[^>]*>([\s\S]*?)</item>', caseSensitive: false).allMatches(xml);
    final result = <NewsArticle>[];
    final seen = <String>{};

    for (final item in items) {
      final block = item.group(1) ?? '';
      final rawTitle = _tag(block, 'title');
      final title = _plainText(rawTitle);
      final link = _plainText(_tag(block, 'link'));
      if (title.isEmpty || link.isEmpty) continue;
      final uri = Uri.tryParse(link);
      if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) continue;
      if (!seen.add(uri.toString())) continue;

      final publisher = _plainText(_tag(block, 'source'));
      final summaryRaw = _tag(block, 'description');
      final summary = _plainText(summaryRaw);
      final dateText = _plainText(_tag(block, 'pubDate'));
      final image = _imageFrom(block, summaryRaw);
      final date = _parseDate(dateText);
      result.add(
        NewsArticle(
          id: uri.toString(),
          title: title,
          publisher: publisher.isNotEmpty ? publisher : _publisherFromTitle(title),
          summary: summary,
          url: uri.toString(),
          imageUrl: image,
          publishedAt: date,
        ),
      );
      if (result.length >= 24) break;
    }

    result.sort((a, b) {
      final aDate = a.publishedAt;
      final bDate = b.publishedAt;
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return result;
  }

  static String _tag(String source, String name) {
    final escaped = RegExp.escape(name);
    final match = RegExp('<$escaped(?:\\s[^>]*)?>([\\s\\S]*?)</$escaped>', caseSensitive: false).firstMatch(source);
    return match?.group(1)?.trim() ?? '';
  }

  static String _plainText(String value) {
    var text = value
        .replaceAll(RegExp(r'<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>'), ' ');
    text = _decodeEntities(_decodeEntities(text));
    text = text
        .replaceAll(RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _decodeEntities(text).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _decodeEntities(String value) {
    var result = value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ');
    result = result.replaceAllMapped(RegExp(r'&#(x[0-9a-fA-F]+|[0-9]+);'), (match) {
      final raw = match.group(1) ?? '';
      final codePoint = raw.startsWith('x')
          ? int.tryParse(raw.substring(1), radix: 16)
          : int.tryParse(raw);
      return codePoint == null ? match.group(0)! : String.fromCharCode(codePoint);
    });
    return result;
  }

  static String? _imageFrom(String block, String description) {
    final decodedDescription = _decodeEntities(description);
    final candidates = <String>[
      _attribute(block, 'media:thumbnail', 'url'),
      _attribute(block, 'media:content', 'url'),
      _attribute(block, 'enclosure', 'url'),
      _attribute(block, 'itunes:image', 'href'),
      _attribute(decodedDescription, 'img', 'src'),
    ];
    for (final candidate in candidates) {
      final uri = Uri.tryParse(candidate);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
        return uri.scheme == 'http' ? uri.replace(scheme: 'https').toString() : uri.toString();
      }
    }
    return null;
  }

  static String _attribute(String source, String tag, String attribute) {
    final tagPattern = RegExp.escape(tag);
    final attrPattern = RegExp.escape(attribute);
    final prefix = '<$tagPattern\\b[^>]*\\b$attrPattern=';
    final doubleQuoted = RegExp('$prefix"([^"]+)"', caseSensitive: false).firstMatch(source);
    if (doubleQuoted != null) return doubleQuoted.group(1) ?? '';
    final singleQuoted = RegExp("$prefix'([^']+)'", caseSensitive: false).firstMatch(source);
    return singleQuoted?.group(1) ?? '';
  }

  static String? _htmlAttribute(String tag, String attribute) {
    final escaped = RegExp.escape(attribute);
    final doubleQuoted = RegExp('\\b$escaped\\s*=\\s*"([^"]+)"', caseSensitive: false).firstMatch(tag);
    if (doubleQuoted != null) return doubleQuoted.group(1);
    final singleQuoted = RegExp("\\b$escaped\\s*=\\s*'([^']+)'", caseSensitive: false).firstMatch(tag);
    return singleQuoted?.group(1);
  }

  static DateTime? _parseDate(String value) {
    if (value.isEmpty) return null;
    final iso = DateTime.tryParse(value);
    if (iso != null) return iso.toLocal();
    try {
      return HttpDate.parse(value).toLocal();
    } catch (_) {
      return null;
    }
  }

  static String _publisherFromTitle(String title) {
    final separator = title.lastIndexOf(' - ');
    if (separator > 0 && separator < title.length - 3) {
      return title.substring(separator + 3).trim();
    }
    return 'Fonte';
  }
}
