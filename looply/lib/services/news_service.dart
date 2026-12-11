import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class NewsArticle {
  const NewsArticle({
    required this.id,
    required this.title,
    required this.publisher,
    required this.summary,
    required this.url,
    this.content = '',
    this.imageUrl,
    this.publishedAt,
  });

  final String id;
  final String title;
  final String publisher;
  final String summary;
  final String url;
  /// Clean article HTML, fetched only from the publisher when the article opens.
  final String content;
  final String? imageUrl;
  final DateTime? publishedAt;
}

class _ArticleMetadata {
  const _ArticleMetadata({this.summary = '', this.imageUrl});
  final String summary;
  final String? imageUrl;
}

/// International news collector backed by GDELT DOC 2.0.
/// GDELT returns a large, worldwide article list; full article text remains
/// hosted by the publisher and is never copied into the feed.
class NewsService {
  NewsService._();

  /// Bridge to the native on-device RSS generator (OkHttp + Jsoup).
  static const MethodChannel _nativeRssChannel = MethodChannel('browseit/news_rss');

  static const String _gdeltEndpoint = 'https://api.gdeltproject.org/api/v2/doc/doc';
  static const String _internationalQuery =
      'sourcelang:English (international OR global OR geopolitics OR diplomacy OR '
      '"United Nations" OR NATO OR G7 OR G20 OR conflict OR war OR election OR '
      '"world economy" OR global markets OR climate OR energy OR technology OR science OR '
      'security OR trade OR sanctions OR migration OR humanitarian OR "foreign policy")';

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': 'BrowseIt/1.0 (international news reader)',
    'Accept': 'application/json, text/html;q=0.8, */*;q=0.5',
  };

  static List<NewsArticle> _cachedArticles = const <NewsArticle>[];
  static DateTime? _lastSuccessfulFetch;
  static DateTime? _lastRequestStartedAt;
  static Future<List<NewsArticle>>? _inFlight;

  static const Set<String> _trustedPublisherDomains = <String>{
    'reuters.com', 'apnews.com', 'afp.com', 'bbc.com', 'bbc.co.uk', 'cnn.com',
    'aljazeera.com', 'aljazeera.net', 'theguardian.com', 'nytimes.com',
    'washingtonpost.com', 'ft.com', 'bloomberg.com', 'wsj.com', 'cnbc.com',
    'npr.org', 'pbs.org', 'politico.com', 'axios.com', 'thehill.com',
    'time.com', 'newsweek.com', 'fortune.com', 'marketwatch.com', 'economist.com',
    'foreignpolicy.com', 'foreignaffairs.com', 'dw.com', 'france24.com',
    'euronews.com', 'rfi.fr', 'sky.com', 'independent.co.uk', 'telegraph.co.uk',
    'scmp.com', 'nikkei.com', 'asia.nikkei.com', 'japantimes.co.jp',
    'channelnewsasia.com', 'straitstimes.com', 'thehindu.com', 'hindustantimes.com',
    'economictimes.indiatimes.com', 'timesofindia.indiatimes.com', 'koreaherald.com',
    'koreatimes.co.kr', 'taipeitimes.com', 'taiwannews.com.tw', 'bangkokpost.com',
    'thenationalnews.com', 'arabnews.com', 'gulfnews.com', 'haaretz.com',
    'timesofisrael.com', 'middleeasteye.net', 'al-monitor.com', 'iranintl.com',
    'africanews.com', 'theafricareport.com', 'allafrica.com', 'dailymaverick.co.za',
    'news24.com', 'businessdailyafrica.com', 'theeastafrican.co.ke',
    'nature.com', 'science.org', 'sciencemag.org', 'technologyreview.com',
    'wired.com', 'theverge.com', 'arstechnica.com', 'newscientist.com',
    'sciencenews.org', 'space.com', 'theconversation.com', 'businessinsider.com',
    'abcnews.go.com', 'cbsnews.com', 'nbcnews.com', 'voanews.com', 'theatlantic.com',
  };

  /// Returns up to 250 recent international articles. Calls are coalesced and
  /// successful results are cached briefly to avoid triggering GDELT rate limits.
  static Future<List<NewsArticle>> fetchLatest({bool forceRefresh = false}) async {
    final last = _lastSuccessfulFetch;
    if (!forceRefresh && _cachedArticles.isNotEmpty && last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 2)) {
      return _cachedArticles;
    }

    final pending = _inFlight;
    if (pending != null) return pending;

    // DOC 2.0 is a shared public service. Keep at least five seconds between
    // completed requests, including manual pull-to-refresh gestures.
    final lastRequest = _lastRequestStartedAt;
    if (_cachedArticles.isNotEmpty && lastRequest != null &&
        DateTime.now().difference(lastRequest) < const Duration(seconds: 5)) {
      return _cachedArticles;
    }

    _lastRequestStartedAt = DateTime.now();
    final request = _fetchNativeRssOrGdelt(forceRefresh: forceRefresh);
    _inFlight = request;
    try {
      final articles = await request;
      if (articles.isNotEmpty) {
        _cachedArticles = List<NewsArticle>.unmodifiable(articles);
        _lastSuccessfulFetch = DateTime.now();
      }
      return articles.isNotEmpty ? articles : _cachedArticles;
    } finally {
      if (identical(_inFlight, request)) _inFlight = null;
    }
  }

  /// Generates the feed from public news sites directly on the Android
  /// device. GDELT is kept only as a fallback for unsupported/non-Android
  /// platforms or when the native crawler cannot extract usable articles.
  static Future<List<NewsArticle>> _fetchNativeRssOrGdelt({required bool forceRefresh}) async {
    if (Platform.isAndroid) {
      try {
        final response = await _nativeRssChannel.invokeMapMethod<String, dynamic>(
          'generate',
          <String, Object>{
            'forceRefresh': forceRefresh,
            'maxArticles': 120,
          },
        );

        final rawArticles = response?['articles'];
        if (rawArticles is List) {
          final articles = <NewsArticle>[];
          for (final raw in rawArticles) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final title = item['title']?.toString().trim() ?? '';
            final url = item['url']?.toString().trim() ?? '';
            if (title.isEmpty || url.isEmpty) continue;

            final image = item['imageUrl']?.toString().trim();
            final published = item['publishedAt']?.toString().trim();
            articles.add(NewsArticle(
              id: item['id']?.toString() ?? url,
              title: title,
              publisher: item['publisher']?.toString().trim().isNotEmpty == true
                  ? item['publisher'].toString().trim()
                  : 'Notícias',
              summary: item['summary']?.toString() ?? '',
              url: url,
              imageUrl: image == null || image.isEmpty ? null : image,
              publishedAt: published == null || published.isEmpty
                  ? null
                  : DateTime.tryParse(published),
            ));
          }

          if (articles.isNotEmpty) {
            return List<NewsArticle>.unmodifiable(articles);
          }
        }
      } on PlatformException {
        // If the native bridge reports an error, keep the existing fallback.
      } on MissingPluginException {
        // Tests and non-native runtimes may not register the Android channel.
      } catch (_) {
        // A blocked publisher must not break the whole news screen.
      }
    }

    return _fetchGdelt();
  }

  static Future<List<NewsArticle>> _fetchGdelt() async {
    final uri = Uri.parse(_gdeltEndpoint).replace(queryParameters: <String, String>{
      'query': _internationalQuery,
      'mode': 'ArtList',
      'format': 'json',
      'maxrecords': '250',
      'timespan': '7d',
      'sort': 'DateDesc',
    });

    try {
      final response = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 22));
      if (response.statusCode != HttpStatus.ok || response.bodyBytes.length > 12 * 1024 * 1024) {
        return _cachedArticles;
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) return _cachedArticles;
      final rawArticles = decoded['articles'];
      if (rawArticles is! List) return _cachedArticles;

      final articles = <NewsArticle>[];
      final seen = <String>{};
      for (final raw in rawArticles) {
        if (raw is! Map) continue;
        final article = _parseGdeltArticle(Map<String, dynamic>.from(raw));
        if (article == null || !seen.add(article.url)) continue;
        articles.add(article);
        if (articles.length == 250) break;
      }

      // Enrich the first page with publisher-provided descriptions and use
      // only images that are unlikely to be tiny thumbnails.
      await _hydrateArticleMetadata(articles.take(8).toList(growable: false), articles);
      articles.sort((a, b) {
        final ad = a.publishedAt;
        final bd = b.publishedAt;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return bd.compareTo(ad);
      });
      return articles;
    } catch (_) {
      return _cachedArticles;
    }
  }

  static NewsArticle? _parseGdeltArticle(Map<String, dynamic> raw) {
    final rawTitle = _plainText(raw['title']?.toString() ?? '');
    final rawUrl = raw['url']?.toString().trim() ?? '';
    final uri = Uri.tryParse(rawUrl);
    if (rawTitle.length < 18 || uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;

    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    if (_isExcludedDomain(host) || !_isTrustedPublisher(host) || _isLowQualityHeadline(rawTitle)) return null;

    final sourceCountry = raw['sourcecountry']?.toString().trim() ?? '';
    // The source-country field describes the publisher, not the event location.
    // Excluding Angola-based publishers keeps the feed from turning local.
    if (sourceCountry.toLowerCase() == 'angola') return null;

    final language = raw['language']?.toString().trim() ?? '';
    if (language.isNotEmpty && language.toLowerCase() != 'english') return null;

    final articleUrl = uri.replace(fragment: '').toString();
    final image = _normalizeImageUrl(raw['socialimage']?.toString(), uri);
    final date = _parseGdeltDate(raw['seendate']?.toString());
    return NewsArticle(
      id: articleUrl,
      title: rawTitle,
      publisher: _publisherName(host),
      summary: '',
      url: articleUrl,
      imageUrl: image,
      publishedAt: date,
    );
  }

  static bool _isTrustedPublisher(String host) =>
      _trustedPublisherDomains.any((domain) => host == domain || host.endsWith('.$domain'));

  static bool _isExcludedDomain(String host) {
    const blocked = <String>{
      'facebook.com', 'instagram.com', 'tiktok.com', 'youtube.com', 'youtu.be',
      'x.com', 'twitter.com', 'reddit.com', 'pinterest.com', 'telegram.me',
      't.me', 'whatsapp.com', 'threads.net',
    };
    return blocked.any((domain) => host == domain || host.endsWith('.$domain'));
  }

  static bool _isLowQualityHeadline(String title) {
    final clean = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').trim();
    const rejected = <String>{
      'home', 'homepage', 'latest news', 'breaking news', 'live updates',
      'watch live', 'video', 'photos', 'opinion', 'subscribe',
    };
    return rejected.contains(clean) || clean.split(RegExp(r'\s+')).length < 4;
  }

  static String _publisherName(String host) {
    const known = <String, String>{
      'reuters.com': 'Reuters',
      'apnews.com': 'Associated Press',
      'bbc.com': 'BBC News',
      'bbc.co.uk': 'BBC News',
      'theguardian.com': 'The Guardian',
      'aljazeera.com': 'Al Jazeera',
      'dw.com': 'DW',
      'france24.com': 'France 24',
      'euronews.com': 'Euronews',
      'npr.org': 'NPR',
      'cnbc.com': 'CNBC',
      'nytimes.com': 'The New York Times',
      'washingtonpost.com': 'The Washington Post',
      'ft.com': 'Financial Times',
      'thehindu.com': 'The Hindu',
      'scmp.com': 'South China Morning Post',
      'japantimes.co.jp': 'The Japan Times',
      'africanews.com': 'Africanews',
    };
    for (final entry in known.entries) {
      if (host == entry.key || host.endsWith('.${entry.key}')) return entry.value;
    }
    final label = host.split('.').first.replaceAll(RegExp(r'[-_]'), ' ');
    return label.isEmpty ? 'Fonte internacional' : label.split(' ').map((part) => part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}').join(' ');
  }

  static DateTime? _parseGdeltDate(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$').firstMatch(value.trim());
    if (match == null) return DateTime.tryParse(value)?.toLocal();
    try {
      return DateTime.utc(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
        int.parse(match.group(6)!),
      ).toLocal();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _hydrateArticleMetadata(List<NewsArticle> batch, List<NewsArticle> articles) async {
    // Only the first eight stories are enriched, in a single bounded batch.
    // GDELT already supplies headline, publisher, date and social image for
    // the entire 250-result list, so enrichment must not serialize feed load.
    final group = batch.take(8).toList(growable: false);
    final updates = await Future.wait<_ArticleMetadata?>(
      group.map((article) => _fetchArticleMetadata(article.url)),
    ).timeout(const Duration(seconds: 6), onTimeout: () => List<_ArticleMetadata?>.filled(group.length, null));
    for (var index = 0; index < group.length; index++) {
      final metadata = updates[index];
      if (metadata == null) continue;
      final articleIndex = articles.indexWhere((item) => item.id == group[index].id);
      if (articleIndex < 0) continue;
      final old = articles[articleIndex];
      articles[articleIndex] = NewsArticle(
        id: old.id,
        title: old.title,
        publisher: old.publisher,
        summary: metadata.summary.isNotEmpty ? metadata.summary : old.summary,
        url: old.url,
        content: old.content,
        imageUrl: old.imageUrl ?? metadata.imageUrl,
        publishedAt: old.publishedAt,
      );
    }
  }

  static Future<_ArticleMetadata?> _fetchArticleMetadata(String url) async {
    try {
      final response = await http.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 5));
      if (response.statusCode < 200 || response.statusCode >= 400 || response.bodyBytes.length > 2 * 1024 * 1024) return null;
      final html = utf8.decode(response.bodyBytes, allowMalformed: true);
      final baseUri = response.request?.url ?? Uri.parse(url);
      final description = _firstMeta(html, const <(String, String)>[
        ('og:description', 'property'),
        ('description', 'name'),
        ('twitter:description', 'name'),
      ]);
      final candidates = <String?>[
        _metaContent(html, property: 'og:image'),
        _metaContent(html, property: 'og:image:secure_url'),
        _metaContent(html, name: 'twitter:image'),
        _metaContent(html, name: 'twitter:image:src'),
        _linkImage(html),
      ];
      String? image;
      final width = int.tryParse(_metaContent(html, property: 'og:image:width') ?? '');
      final height = int.tryParse(_metaContent(html, property: 'og:image:height') ?? '');
      for (final candidate in candidates) {
        final normalized = _normalizeImageUrl(candidate, baseUri);
        if (normalized == null) continue;
        if (width != null && width < 720) continue;
        if (height != null && height < 405) continue;
        image = normalized;
        break;
      }
      return _ArticleMetadata(summary: _plainText(description ?? ''), imageUrl: image);
    } catch (_) {
      return null;
    }
  }

  /// Fetches clean paragraphs from the publisher. It does not bypass paywalls
  /// or synthesize missing article text.
  static Future<String?> fetchArticleBody(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    try {
      final response = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 9));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      if (response.bodyBytes.length > 2 * 1024 * 1024) return null;
      final html = utf8.decode(response.bodyBytes, allowMalformed: true);
      final articleMatch = RegExp(r'<article\b[^>]*>([\s\S]*?)</article>', caseSensitive: false).firstMatch(html);
      final source = articleMatch?.group(1) ?? html;
      final cleanedSource = source
          .replaceAll(RegExp(r'<(script|style|nav|footer|header|aside|form|noscript)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'<!--([\s\S]*?)-->'), ' ');
      final paragraphs = RegExp(r'<p\b[^>]*>([\s\S]*?)</p>', caseSensitive: false)
          .allMatches(cleanedSource)
          .map((match) => _plainText(match.group(1) ?? ''))
          .where((value) => value.length >= 45 && !_looksLikeBoilerplate(value))
          .take(36)
          .toList(growable: false);
      if (paragraphs.isEmpty) return null;
      final length = paragraphs.fold<int>(0, (sum, value) => sum + value.length);
      if (length < 240) return null;
      return paragraphs.map((value) => '<p>${const HtmlEscape().convert(value)}</p>').join();
    } catch (_) {
      return null;
    }
  }

  static bool _looksLikeBoilerplate(String value) {
    final lower = value.toLowerCase();
    return lower.length < 45 ||
        lower.contains('subscribe to our newsletter') ||
        lower.contains('sign up for our newsletter') ||
        lower.contains('all rights reserved') ||
        lower.contains('cookie policy') ||
        lower.contains('privacy policy') ||
        lower.contains('read more:');
  }

  static String? _normalizeImageUrl(String? candidate, Uri pageUri) {
    if (candidate == null || candidate.trim().isEmpty) return null;
    try {
      final uri = pageUri.resolve(_decodeEntities(candidate.trim()));
      if (uri.scheme != 'https' || uri.host.isEmpty || _looksLikeThumbnail(uri)) return null;
      return uri.toString();
    } catch (_) {
      return null;
    }
  }

  /// Rejects explicit thumbnail/small-size variants. Unknown dimensions are
  /// retained only when publishers use a regular social image URL.
  static bool _looksLikeThumbnail(Uri uri) {
    final path = uri.path.toLowerCase();
    if (RegExp(r'(^|[/_-])(thumb|thumbnail|small|tiny|avatar)([/_-]|$)').hasMatch(path)) return true;

    final parameters = uri.queryParameters;
    int? dimension(Set<String> keys) {
      for (final entry in parameters.entries) {
        if (!keys.contains(entry.key.toLowerCase())) continue;
        final value = int.tryParse(entry.value);
        if (value != null) return value;
      }
      return null;
    }
    final widthValue = dimension(const <String>{'w', 'width', 'wid', 'imagewidth'});
    final heightValue = dimension(const <String>{'h', 'height', 'hei', 'imageheight'});
    if (widthValue != null && widthValue < 720) return true;
    if (heightValue != null && heightValue < 405) return true;

    final dimensions = RegExp(r'(^|[/_-])(\d{2,4})x(\d{2,4})([/_.-]|$)').firstMatch(path);
    if (dimensions != null) {
      final width = int.tryParse(dimensions.group(2) ?? '0') ?? 0;
      final height = int.tryParse(dimensions.group(3) ?? '0') ?? 0;
      if (width < 720 || height < 405) return true;
    }
    return false;
  }

  static String? _firstMeta(String html, List<(String, String)> descriptors) {
    for (final descriptor in descriptors) {
      final value = descriptor.$2 == 'property'
          ? _metaContent(html, property: descriptor.$1)
          : _metaContent(html, name: descriptor.$1);
      if (value != null && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  static String? _metaContent(String html, {String? property, String? name}) {
    final tags = RegExp(r'<meta\b[^>]*>', caseSensitive: false).allMatches(html);
    final key = property ?? name;
    if (key == null) return null;
    final keyAttribute = property == null ? 'name' : 'property';
    for (final match in tags) {
      final tag = match.group(0) ?? '';
      if (_htmlAttribute(tag, keyAttribute)?.toLowerCase() != key.toLowerCase()) continue;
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
      if (rel == 'image_src') return _htmlAttribute(tag, 'href');
    }
    return null;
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

  static String? _htmlAttribute(String tag, String attribute) {
    final escaped = RegExp.escape(attribute);
    final doubleQuoted = RegExp('\\b$escaped\\s*=\\s*"([^"]+)"', caseSensitive: false).firstMatch(tag);
    if (doubleQuoted != null) return doubleQuoted.group(1);
    final singleQuoted = RegExp("\\b$escaped\\s*=\\s*'([^']+)'", caseSensitive: false).firstMatch(tag);
    return singleQuoted?.group(1);
  }
}
