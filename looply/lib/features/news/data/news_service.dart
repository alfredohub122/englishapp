import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/sync/cloud_sync_service.dart';

bool _newsFlag(Object? value) {
  if (value == true || value == 1) return true;
  final normalized = value?.toString().trim().toLowerCase() ?? '';
  return const {'true', '1', 'yes', 'sim', 'breaking', 'urgent', 'featured'}.contains(normalized);
}

bool _isBreakingNewsTitle(String title) => RegExp(
      r'\b(breaking|urgent|just in|developing story|live update|live updates|alert|ultima hora|última hora|urgente|ao minuto|em direto|último minuto|en desarrollo|última noticia|son dakika|速報|عاجل)\b',
      caseSensitive: false,
    ).hasMatch(title);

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
    this.category,
    this.language,
    this.country,
    this.isCommunityPost = false,
    this.communityVisibility = 'public',
    this.communityPostId,
    this.authorId,
    this.authorAvatarUrl,
    this.isMine = false,
    this.postType = 'article',
    this.status = 'published',
    this.likeCount = 0,
    this.commentCount = 0,
    this.repostCount = 0,
    this.viewCount = 0,
    this.isBreaking = false,
    this.isFeatured = false,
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
  final String? category;
  final String? language;
  final String? country;
  final bool isCommunityPost;
  final String communityVisibility;
  final String? communityPostId;
  final String? authorId;
  final String? authorAvatarUrl;
  final bool isMine;
  final String postType;
  final String status;
  final int likeCount;
  final int commentCount;
  final int repostCount;
  final int viewCount;
  final bool isBreaking;
  final bool isFeatured;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        'title': title,
        'publisher': publisher,
        'summary': summary,
        'url': url,
        'content': content,
        'imageUrl': imageUrl,
        'publishedAt': publishedAt?.toIso8601String(),
        'category': category,
        'language': language,
        'country': country,
        'isCommunityPost': isCommunityPost,
        'communityVisibility': communityVisibility,
        'communityPostId': communityPostId,
        'authorId': authorId,
        'authorAvatarUrl': authorAvatarUrl,
        'isMine': isMine,
        'postType': postType,
        'status': status,
        'likeCount': likeCount,
        'commentCount': commentCount,
        'repostCount': repostCount,
        'viewCount': viewCount,
        'isBreaking': isBreaking,
        'isFeatured': isFeatured,
      };

  factory NewsArticle.fromMap(Map<String, dynamic> map) => NewsArticle(
        id: map['id']?.toString() ?? map['url']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        publisher: map['publisher']?.toString() ?? 'Notícias',
        summary: map['summary']?.toString() ?? '',
        url: map['url']?.toString() ?? '',
        content: map['content']?.toString() ?? '',
        imageUrl: map['imageUrl']?.toString(),
        publishedAt: map['publishedAt'] == null
            ? null
            : DateTime.tryParse(map['publishedAt'].toString()),
        category: map['category']?.toString(),
        language: map['language']?.toString(),
        country: map['country']?.toString(),
        isCommunityPost: map['isCommunityPost'] == true,
        communityVisibility: map['communityVisibility']?.toString() ?? 'public',
        communityPostId: map['communityPostId']?.toString(),
        authorId: map['authorId']?.toString(),
        authorAvatarUrl: map['authorAvatarUrl']?.toString(),
        isMine: map['isMine'] == true,
        postType: map['postType']?.toString() ?? 'article',
        status: map['status']?.toString() ?? 'published',
        likeCount: (map['likeCount'] as num?)?.toInt() ?? 0,
        commentCount: (map['commentCount'] as num?)?.toInt() ?? 0,
        repostCount: (map['repostCount'] as num?)?.toInt() ?? 0,
        viewCount: (map['viewCount'] as num?)?.toInt() ?? 0,
        isBreaking: _newsFlag(map['isBreaking'] ?? map['is_breaking'] ?? map['breaking']),
        isFeatured: _newsFlag(map['isFeatured'] ?? map['is_featured'] ?? map['featured'] ?? map['isHeadline'] ?? map['is_headline']),
      );
}

class _CommunityPageData {
  const _CommunityPageData({
    required this.articles,
    required this.cursor,
    required this.cursorId,
    required this.hasMore,
  });

  final List<NewsArticle> articles;
  final int? cursor;
  final String? cursorId;
  final bool hasMore;
}

/// News reader backed by the BrowseIt Worker. RSS/GDELT remains a fallback;
/// Worker categories and published community articles are the primary feed.
class NewsService {
  NewsService._();

  static const String _workerUrl = String.fromEnvironment('BROWSEIT_WORKER_URL', defaultValue: 'https://browseit-community.browseit-community.workers.dev');
  static const String _workerEtagKey = 'browseit_news_worker_etag_v1';
  static const String _gdeltEndpoint = 'https://api.gdeltproject.org/api/v2/doc/doc';
  // GDELT translates monitored coverage from dozens of languages into English.
  // Do not restrict sourcelang to English: the query is intentionally multilingual.
  static const String _internationalQuery =
      '(international OR global OR geopolitics OR diplomacy OR '
      '"United Nations" OR NATO OR G7 OR G20 OR conflict OR war OR election OR '
      '"world economy" OR global markets OR climate OR energy OR technology OR science OR '
      'security OR trade OR sanctions OR migration OR humanitarian OR "foreign policy")';

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': 'BrowseIt/1.0 (international news reader)',
    'Accept': 'application/json, */*;q=0.5',
  };

  // Keep TCP/TLS connections alive between feed refreshes instead of opening
  // a new socket for each request. This matters especially on mobile networks.
  static final http.Client _httpClient = http.Client();
  static final StreamController<List<NewsArticle>> _feedUpdates =
      StreamController<List<NewsArticle>>.broadcast();
  static Stream<List<NewsArticle>> get feedUpdates => _feedUpdates.stream;
  static const String _feedCacheKey = 'browseit_news_feed_cache_v2';
  static const String _openedArticlesKey = 'browseit_news_opened_articles_v2';
  static const int _communityPageSize = 50;
  static const List<String> categories = <String>[
    'Para si',
    'Ambiente',
    'Ciência',
    'Cultura',
    'Desporto',
    'Direitos Digitais',
    'Economia',
    'Educação',
    'Energia',
    'Espaço',
    'Internacional',
    'Negócios',
    'Política',
    'Saúde',
    'Segurança',
    'Tecnologia',
    'Transportes',
  ];
  static List<NewsArticle> _cachedArticles = const <NewsArticle>[];
  static bool _cacheRestored = false;
  static int? _communityCursor;
  static String? _communityCursorId;
  static bool _communityHasMore = false;
  static Future<bool>? _communityRefreshInFlight;
  static Future<List<NewsArticle>>? _communityPageInFlight;
  static bool get hasMoreCommunityPosts => _communityHasMore;
  static bool get isLoadingCommunityPage => _communityPageInFlight != null;

  static bool _includeReaderArticle(NewsArticle article) =>
      !article.url.startsWith('browseit://local-news/') &&
      (!article.isCommunityPost ||
          (article.status == 'published' && article.communityVisibility == 'public'));
  static Future<void>? _restoreInFlight;
  static DateTime? _lastSuccessfulFetch;
  static DateTime? _lastRequestStartedAt;
  static Future<List<NewsArticle>>? _inFlight;



  static Future<bool> toggleCommunityLike(NewsArticle article) async {
    final postId = article.communityPostId ?? article.id;
    return BrowseItCloudSync.togglePostLike(postId);
  }

  static Future<bool> communityLikeState(NewsArticle article) async {
    return BrowseItCloudSync.getPostLikeState(article.communityPostId ?? article.id);
  }

  static Future<List<Map<String, dynamic>>> communityComments(NewsArticle article) async {
    return BrowseItCloudSync.fetchPostComments(article.communityPostId ?? article.id);
  }

  static Future<void> addCommunityComment(NewsArticle article, String text) async {
    await BrowseItCloudSync.addPostComment(article.communityPostId ?? article.id, text);
  }


  static NewsArticle _parseCommunityPost(Map<String, dynamic> raw) {
    final id = raw['id']?.toString() ?? '';
    final title = raw['title']?.toString() ?? '';
    final text = raw['content']?.toString() ?? '';
    final publishedRaw = raw['published_at'];
    DateTime? publishedAt;
    if (publishedRaw is num) {
      publishedAt = DateTime.fromMillisecondsSinceEpoch(publishedRaw.toInt() * 1000, isUtc: true).toLocal();
    } else if (publishedRaw != null) {
      final epoch = int.tryParse(publishedRaw.toString().trim());
      publishedAt = epoch != null
          ? DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true).toLocal()
          : DateTime.tryParse(publishedRaw.toString())?.toLocal();
    }
    final image = (raw['image_url'] ?? raw['imageUrl'])?.toString();
    final plain = text.trim();
    final html = plain.split(RegExp(r'\n{2,}')).map((part) => '<p>${const HtmlEscape().convert(part).replaceAll('\n', '<br>')}</p>').join();
    return NewsArticle(
      id: id,
      title: title,
      publisher: raw['author_name']?.toString() ?? 'BrowseIt',
      summary: raw['summary']?.toString() ?? (plain.length > 220 ? '${plain.substring(0, 217)}…' : plain),
      url: 'browseit://community-post/$id',
      content: html,
      imageUrl: image == null || image.isEmpty ? null : image,
      publishedAt: publishedAt,
      category: raw['category']?.toString() ?? 'Geral',
      isCommunityPost: true,
      communityVisibility: raw['visibility']?.toString() ?? 'public',
      communityPostId: id,
      authorId: raw['author_id']?.toString(),
      authorAvatarUrl: raw['author_avatar_url']?.toString() ?? raw['author_photo_url']?.toString(),
      isMine: raw['is_mine'] == true,
      postType: raw['post_type']?.toString() ?? 'article',
      status: raw['status']?.toString() ?? 'published',
      likeCount: (raw['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (raw['comment_count'] as num?)?.toInt() ?? 0,
      repostCount: (raw['repost_count'] as num?)?.toInt() ?? 0,
      viewCount: (raw['view_count'] as num?)?.toInt() ?? 0,
    );
  }

  static int? _publishedAtSeconds(Object? value) {
    if (value is num) return value.toInt();
    if (value == null) return null;
    final raw = value.toString().trim();
    final epoch = int.tryParse(raw);
    if (epoch != null) return epoch;
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? null : parsed.millisecondsSinceEpoch ~/ 1000;
  }

  /// The Worker caps each page at 50. Pagination uses both published_at and
  /// the post ID so bulk-imported stories sharing the same timestamp are not
  /// skipped between pages.
  static Future<_CommunityPageData?> _fetchCommunityPosts({
    int? before,
    String? beforeId,
  }) async {
    try {
      const requestedLimit = _communityPageSize;
      final rawPosts = await BrowseItCloudSync.fetchCommunityFeed(
        limit: requestedLimit,
        before: before,
        beforeId: beforeId,
      );

      final articles = rawPosts
          .where((post) => post['status'] == null || post['status'] == 'published')
          .where((post) => post['visibility'] == null || post['visibility'] == 'public')
          .map(_parseCommunityPost)
          .where((post) => post.id.isNotEmpty && post.title.isNotEmpty)
          .toList(growable: false);
      final lastPost = rawPosts.isEmpty ? null : rawPosts.last;
      final cursor = lastPost == null ? null : _publishedAtSeconds(lastPost['published_at']);
      final rawCursorId = lastPost?['id']?.toString().trim();
      final cursorId = rawCursorId == null || rawCursorId.isEmpty ? null : rawCursorId;
      return _CommunityPageData(
        articles: articles,
        cursor: cursor,
        cursorId: cursorId,
        hasMore: rawPosts.length >= requestedLimit && cursor != null && cursorId != null,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _refreshCommunityPosts() async {
    final pending = _communityRefreshInFlight;
    if (pending != null) return pending;

    final request = () async {
      final initialPage = await _fetchCommunityPosts();
      // A failed request is not authoritative. Keep the previous feed intact.
      if (initialPage == null) return false;
      _CommunityPageData page = initialPage;

      // Importações em lote podem ultrapassar uma página. Buscar várias páginas
      // sequencialmente no refresh evita deixar notícias do Worker escondidas
      // até o utilizador chegar ao fundo do Home. A lista continua a ser emitida
      // por página para que os primeiros artigos apareçam imediatamente.
      final workerArticles = <NewsArticle>[];
      final nonCommunityArticles = _cachedArticles
          .where((article) => !article.isCommunityPost)
          .toList(growable: false);
      var cursor = page.cursor;
      var cursorId = page.cursorId;
      var hasMore = page.hasMore;
      var pagesLoaded = 0;

      while (true) {
        workerArticles.addAll(page.articles);
        _communityCursor = cursor;
        _communityCursorId = cursorId;
        _communityHasMore = hasMore;
        _cachedArticles = List<NewsArticle>.unmodifiable(
          _mergeArticles(workerArticles, nonCommunityArticles)
              .where(_includeReaderArticle),
        );
        if (_cachedArticles.isNotEmpty && !_feedUpdates.isClosed) {
          _feedUpdates.add(_cachedArticles);
        }
        if (workerArticles.isNotEmpty) unawaited(_persistFeedCache());

        // Load up to 20 pages (1,000 Worker posts) on refresh. If the account
        // has more, the existing near-end pagination continues the feed later.
        if (!hasMore || cursor == null || cursorId == null || pagesLoaded >= 19) {
          break;
        }

        final previousCursor = cursor;
        final previousCursorId = cursorId;
        final nextPage = await _fetchCommunityPosts(
          before: previousCursor,
          beforeId: previousCursorId,
        );
        if (nextPage == null) {
          // Preserve hasMore and the last valid cursor; a later scroll can retry.
          break;
        }
        if (nextPage.cursor == previousCursor && nextPage.cursorId == previousCursorId) {
          _communityHasMore = false;
          break;
        }
        page = nextPage;
        cursor = nextPage.cursor;
        cursorId = nextPage.cursorId;
        hasMore = nextPage.hasMore;
        pagesLoaded++;
      }

      _communityCursor = cursor;
      _communityCursorId = cursorId;
      _communityHasMore = hasMore;
      return true;
    }();

    _communityRefreshInFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_communityRefreshInFlight, request)) {
        _communityRefreshInFlight = null;
      }
    }
  }

  /// Loads the next Worker page only when the reader approaches the end of
  /// the currently loaded stories. Returned records are merged by canonical URL.
  static Future<List<NewsArticle>> fetchNextCommunityPage() async {
    await _restorePersistedCache();
    final pending = _communityPageInFlight;
    if (pending != null) return pending;
    if (!_communityHasMore || _communityCursor == null) return _cachedArticles;

    final request = () async {
      final page = await _fetchCommunityPosts(
        before: _communityCursor,
        beforeId: _communityCursorId,
      );
      if (page == null) return _cachedArticles;
      _communityCursor = page.cursor;
      _communityCursorId = page.cursorId;
      _communityHasMore = page.hasMore;
      if (page.articles.isNotEmpty) {
        _cachedArticles = List<NewsArticle>.unmodifiable(
          _mergeArticles(page.articles, _cachedArticles)
              .where(_includeReaderArticle),
        );
        if (!_feedUpdates.isClosed) _feedUpdates.add(_cachedArticles);
        unawaited(_persistFeedCache());
      }
      return _cachedArticles;
    }();

    _communityPageInFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_communityPageInFlight, request)) {
        _communityPageInFlight = null;
      }
    }
  }

  static Future<int> recordArticleView(NewsArticle article) async {
    if (article.isCommunityPost) {
      try { await BrowseItCloudSync.recordCommunityPostView(article.communityPostId ?? article.id); } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'browseit_news_views_${_stableArticleKey(article.id)}';
      final count = (prefs.getInt(key) ?? 0) + 1;
      await prefs.setInt(key, count);
      return count;
    } catch (_) { return 1; }
  }

  static Future<int> articleViews(NewsArticle article) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt('browseit_news_views_${_stableArticleKey(article.id)}') ?? 0;
    } catch (_) { return 0; }
  }

  static String _stableArticleKey(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Loads the offline feed first, then merges only unseen/new URLs from the
  /// next bounded update. A network failure never removes previously cached news.
  static Future<List<NewsArticle>> fetchLatest({bool forceRefresh = false}) async {
    await _restorePersistedCache();
    _cachedArticles = List<NewsArticle>.unmodifiable(
      _cachedArticles.where(_includeReaderArticle),
    );
    final last = _lastSuccessfulFetch;
    if (!forceRefresh && _cachedArticles.isNotEmpty && last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 15)) {
      return _cachedArticles;
    }

    final pending = _inFlight;
    if (pending != null) return pending;

    final lastRequest = _lastRequestStartedAt;
    if (!forceRefresh && _cachedArticles.isNotEmpty && lastRequest != null &&
        DateTime.now().difference(lastRequest) < const Duration(seconds: 8)) {
      return _cachedArticles;
    }

    _lastRequestStartedAt = DateTime.now();
    final request = () async {
      // Load the Community Worker posts and the publisher-news stream together.
      // Keeping these streams independent means a busy community feed never
      // suppresses world headlines or breaking stories.
      final communityRefresh = _refreshCommunityPosts();
      var publisherArticles = await _fetchAllFeeds(forceRefresh: forceRefresh);
      await communityRefresh;

      // The Worker can temporarily return an empty editorial feed while the
      // news importer is updating. GDELT is the independent fallback so the
      // headline rail can still show recent stories with images.
      if (publisherArticles.isEmpty) {
        publisherArticles = await _fetchGdelt();
      }

      if (publisherArticles.isNotEmpty) {
        _cachedArticles = List<NewsArticle>.unmodifiable(
          _mergeArticles(publisherArticles, _cachedArticles)
              .where(_includeReaderArticle),
        );
        if (!_feedUpdates.isClosed) _feedUpdates.add(_cachedArticles);
      }

      if (_cachedArticles.isNotEmpty) {
        _lastSuccessfulFetch = DateTime.now();
        unawaited(_persistFeedCache());
      }
      return _cachedArticles;
    }();
    _inFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_inFlight, request)) _inFlight = null;
    }
  }

  static Future<List<NewsArticle>> loadOfflineFeed() async {
    await _restorePersistedCache();
    return List<NewsArticle>.unmodifiable(_cachedArticles.where(_includeReaderArticle));
  }

  static Future<void> _restorePersistedCache() async {
    if (_cacheRestored) return;
    final pending = _restoreInFlight;
    if (pending != null) return pending;
    final task = () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_feedCacheKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            // Community posts are always revalidated against the live Worker.
            // This prevents a deleted/admin-removed post from resurfacing from
            // an old device cache after the server has been cleared.
            _cachedArticles = List<NewsArticle>.unmodifiable(
              decoded.whereType<Map>()
                  .map((item) => NewsArticle.fromMap(Map<String, dynamic>.from(item)))
                  .where((article) => article.url.isNotEmpty && article.title.isNotEmpty && !article.isCommunityPost)
                  .take(300),
            );
          }
        }
        // Clean opened-story history away from the feed's first-paint path.
        // Community posts remain server-authoritative and are not restored here.
        unawaited(_sanitizeOpenedStoryCache(prefs));
        // Revalidate the live Worker feed on each cold start while displaying
        // the disk cache immediately, so users do not wait on the network.
        _lastSuccessfulFetch = null;
      } catch (_) {
        // Keep the feed usable when local preferences are corrupt or unavailable.
      } finally {
        _cacheRestored = true;
      }
    }();
    _restoreInFlight = task;
    try {
      await task;
    } finally {
      _restoreInFlight = null;
    }
  }

  static Future<void> _sanitizeOpenedStoryCache(SharedPreferences prefs) async {
    try {
      final openedRaw = prefs.getString(_openedArticlesKey);
      if (openedRaw == null || openedRaw.isEmpty) return;
      final decoded = jsonDecode(openedRaw);
      if (decoded is! List) return;
      final safeOpened = decoded
          .whereType<Map>()
          .map((item) => NewsArticle.fromMap(Map<String, dynamic>.from(item)))
          .where((article) => !article.isCommunityPost)
          .map((article) => article.toMap())
          .toList(growable: false);
      await prefs.setString(_openedArticlesKey, jsonEncode(safeOpened));
    } catch (_) {
      // A malformed history entry must never block the news feed.
    }
  }

  static Future<void> clearPrivateCommunityCache() async {
    await _restorePersistedCache();
    _cachedArticles = List<NewsArticle>.unmodifiable(
      _cachedArticles.where((article) =>
        !article.isCommunityPost || article.communityVisibility == 'public'
      ),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_openedArticlesKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final safe = decoded.whereType<Map>()
              .map((item) => NewsArticle.fromMap(Map<String, dynamic>.from(item)))
              .where((article) => !article.isCommunityPost || article.communityVisibility == 'public')
              .map((article) => article.toMap())
              .toList(growable: false);
          await prefs.setString(_openedArticlesKey, jsonEncode(safe));
        }
      }
    } catch (_) {}
    await _persistFeedCache();
  }

  static Future<void> _persistFeedCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final offlineArticles = _cachedArticles
          .where((article) => !article.isCommunityPost)
          .take(300)
          .toList(growable: false);
      await prefs.setString(
        _feedCacheKey,
        jsonEncode(offlineArticles.map((article) => article.toMap()).toList(growable: false)),
      );
      await prefs.setString('${_feedCacheKey}_saved_at', DateTime.now().toIso8601String());
    } catch (_) {}
  }

  static List<NewsArticle> _mergeArticles(
    List<NewsArticle> incoming,
    List<NewsArticle> previous,
  ) {
    final byUrl = <String, NewsArticle>{};
    for (final article in incoming) {
      if (article.url.isEmpty) continue;
      byUrl[article.url] = article;
    }
    for (final old in previous) {
      if (old.url.isEmpty) continue;
      final fresh = byUrl[old.url];
      if (fresh == null) {
        byUrl[old.url] = old;
      } else if (fresh.content.isEmpty && old.content.isNotEmpty) {
        byUrl[old.url] = NewsArticle(
          id: fresh.id,
          title: fresh.title,
          publisher: fresh.publisher,
          summary: fresh.summary.isEmpty ? old.summary : fresh.summary,
          url: fresh.url,
          content: old.content,
          imageUrl: fresh.imageUrl ?? old.imageUrl,
          publishedAt: fresh.publishedAt ?? old.publishedAt,
          category: fresh.category ?? old.category,
          language: fresh.language ?? old.language,
          country: fresh.country ?? old.country,
          isCommunityPost: fresh.isCommunityPost || old.isCommunityPost,
          communityVisibility: fresh.communityVisibility != 'public'
              ? fresh.communityVisibility
              : old.communityVisibility,
          communityPostId: fresh.communityPostId ?? old.communityPostId,
          authorId: fresh.authorId ?? old.authorId,
          likeCount: fresh.likeCount > 0 ? fresh.likeCount : old.likeCount,
          commentCount: fresh.commentCount > 0 ? fresh.commentCount : old.commentCount,
          repostCount: fresh.repostCount > 0 ? fresh.repostCount : old.repostCount,
          viewCount: fresh.viewCount > 0 ? fresh.viewCount : old.viewCount,
          isBreaking: fresh.isBreaking || old.isBreaking,
          isFeatured: fresh.isFeatured || old.isFeatured,
        );
      }
    }
    final merged = byUrl.values.toList(growable: false);
    merged.sort((a, b) {
      final ad = a.publishedAt;
      final bd = b.publishedAt;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
    return merged;
  }

  /// Persists a story only after the user opens it. This makes the history
  /// screen able to reopen the local copy without pretending unopened stories
  /// have a full offline article body.
  static Future<void> saveOpenedArticle(NewsArticle article) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_openedArticlesKey);
      final decoded = raw == null || raw.isEmpty ? <dynamic>[] : jsonDecode(raw);
      final entries = <String, NewsArticle>{};
      if (decoded is List) {
        for (final item in decoded.whereType<Map>()) {
          final existing = NewsArticle.fromMap(Map<String, dynamic>.from(item));
          if (existing.url.isNotEmpty) entries[existing.url] = existing;
        }
      }
      final previous = entries[article.url];
      entries[article.url] = NewsArticle(
        id: article.id,
        title: article.title,
        publisher: article.publisher,
        summary: article.summary.isEmpty ? (previous?.summary ?? '') : article.summary,
        url: article.url,
        content: article.content.isEmpty ? (previous?.content ?? '') : article.content,
        imageUrl: article.imageUrl ?? previous?.imageUrl,
        publishedAt: article.publishedAt ?? previous?.publishedAt,
        category: article.category ?? previous?.category,
        language: article.language ?? previous?.language,
        country: article.country ?? previous?.country,
        isCommunityPost: article.isCommunityPost || (previous?.isCommunityPost ?? false),
        communityVisibility: article.communityVisibility != 'public'
            ? article.communityVisibility
            : (previous?.communityVisibility ?? 'public'),
        communityPostId: article.communityPostId ?? previous?.communityPostId,
        authorId: article.authorId ?? previous?.authorId,
        likeCount: article.likeCount,
        commentCount: article.commentCount,
        repostCount: article.repostCount,
        viewCount: article.viewCount,
        isBreaking: article.isBreaking || (previous?.isBreaking ?? false),
        isFeatured: article.isFeatured || (previous?.isFeatured ?? false),
      );
      final values = entries.values.toList(growable: false);
      await prefs.setString(_openedArticlesKey, jsonEncode(values.reversed.take(100).map((item) => item.toMap()).toList()));
    } catch (_) {}
  }

  static Future<void> saveOpenedArticleBody(NewsArticle article, String body) async {
    if (body.trim().length < 240) return;
    final updated = NewsArticle(
      id: article.id,
      title: article.title,
      publisher: article.publisher,
      summary: article.summary,
      url: article.url,
      content: body,
      imageUrl: article.imageUrl,
      publishedAt: article.publishedAt,
      category: article.category,
      language: article.language,
      country: article.country,
      isCommunityPost: article.isCommunityPost,
      communityVisibility: article.communityVisibility,
      communityPostId: article.communityPostId,
      authorId: article.authorId,
      likeCount: article.likeCount,
      commentCount: article.commentCount,
      repostCount: article.repostCount,
      viewCount: article.viewCount,
      isBreaking: article.isBreaking,
      isFeatured: article.isFeatured,
    );
    await saveOpenedArticle(updated);
  }

  static Future<NewsArticle?> findOpenedArticle(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_openedArticlesKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      for (final item in decoded.whereType<Map>()) {
        final article = NewsArticle.fromMap(Map<String, dynamic>.from(item));
        if (article.url == url) return article;
      }
    } catch (_) {}
    return null;
  }

  static Future<List<NewsArticle>> _fetchAllFeeds({required bool forceRefresh}) async {
    final aggregated = await _fetchAggregatedJsonOrGdelt(
      forceRefresh: forceRefresh,
    );
    return aggregated
        .where((article) => !article.isCommunityPost)
        .toList(growable: false);
  }

  /// Fetches one normalized JSON document from the BrowseIt Worker.
  /// When the Worker is not configured, GDELT is the single-request fallback.
  /// The old on-device HTML crawler is deliberately not invoked here.
  static Future<List<NewsArticle>> _fetchAggregatedJsonOrGdelt({required bool forceRefresh}) async {
    final base = _workerUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (base.startsWith('https://') && !base.contains('YOUR_SUBDOMAIN')) {
      try {
        final preferences = await SharedPreferences.getInstance();
        final previousEtag = preferences.getString(_workerEtagKey);
        final uri = Uri.parse('$base/api/v1/news/feed').replace(queryParameters: const <String, String>{
          'limit': '500',
        });
        final headers = <String, String>{..._headers, 'Accept': 'application/json'};
        // Normal startup can use the ETag. A manual refresh bypasses it so
        // the Worker is asked for the latest complete feed payload.
        if (!forceRefresh && previousEtag != null && previousEtag.isNotEmpty) {
          headers['If-None-Match'] = previousEtag;
        }
        headers['Cache-Control'] = forceRefresh ? 'no-cache' : 'max-age=0';
        final response = await _httpClient.get(uri, headers: headers).timeout(const Duration(seconds: 20));
        if (response.statusCode == HttpStatus.notModified) {
          _lastSuccessfulFetch = DateTime.now();
          return _cachedArticles;
        }
        if (response.statusCode == HttpStatus.notFound) {
          return _fetchGdelt();
        }
        if (response.statusCode == HttpStatus.ok && response.bodyBytes.length <= 8 * 1024 * 1024) {
          final etag = response.headers['etag'];
          if (etag != null && etag.isNotEmpty) {
            unawaited(preferences.setString(_workerEtagKey, etag).then<void>((_) {}));
          }
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          if (decoded is Map<String, dynamic>) {
            final nestedData = decoded['data'] is Map
                ? Map<String, dynamic>.from(decoded['data'] as Map)
                : const <String, dynamic>{};
            final rawItems = decoded['items'] ?? decoded['articles'] ??
                decoded['news'] ?? decoded['results'] ??
                nestedData['items'] ?? nestedData['articles'] ?? nestedData['news'];
            if (rawItems is List) {
              // Empty-but-valid feed responses are cached too, so startup does
              // not repeatedly download the same JSON while catalog import is
              // still in progress.
              _lastSuccessfulFetch = DateTime.now();
              final articles = <NewsArticle>[];
              final seen = <String>{};
              for (final raw in rawItems) {
                if (raw is! Map) continue;
                final item = _parseNormalizedArticle(Map<String, dynamic>.from(raw));
                if (item == null || !seen.add(item.url)) continue;
                articles.add(item);
                // The Worker can contain several hundred published stories.
                // Keep a generous safety ceiling without truncating at 120.
                if (articles.length >= 1000) break;
              }
              if (articles.isNotEmpty) {
                articles.sort((a, b) {
                  final ad = a.publishedAt;
                  final bd = b.publishedAt;
                  if (ad == null && bd == null) return 0;
                  if (ad == null) return 1;
                  if (bd == null) return -1;
                  return bd.compareTo(ad);
                });
                return List<NewsArticle>.unmodifiable(articles);
              }
            }
          }
        }
      } catch (_) {
        // A configured Worker is the single news transport. On a transient
        // outage, keep the cache instead of issuing another mobile request to
        // GDELT and increasing data use.
        return _cachedArticles;
      }
      return _cachedArticles;
    }
    // GDELT direct mode is only for installations with no Worker URL.
    return _fetchGdelt();
  }

  static NewsArticle? _parseNormalizedArticle(Map<String, dynamic> raw) {
    final title = _plainText(raw['title']?.toString() ?? '');
    final rawUrl = raw['url']?.toString().trim() ?? '';
    final uri = Uri.tryParse(rawUrl);
    if (title.length < 8 || uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final url = uri.replace(fragment: '').toString();
    final imageValue = raw['imageUrl'] ?? raw['image_url'];
    final publishedValue = raw['publishedAt'] ?? raw['published_at'];
    return NewsArticle(
      id: raw['id']?.toString().trim().isNotEmpty == true ? raw['id'].toString() : url,
      title: title,
      publisher: raw['publisher']?.toString().trim().isNotEmpty == true
          ? raw['publisher'].toString().trim()
          : _publisherName(uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '')),
      summary: _plainText(raw['summary']?.toString() ?? ''),
      url: url,
      imageUrl: imageValue == null || imageValue.toString().trim().isEmpty
          ? null
          : _normalizeImageUrl(imageValue.toString(), uri),
      publishedAt: publishedValue == null ? null : DateTime.tryParse(publishedValue.toString())?.toLocal(),
      category: raw['category']?.toString(),
      language: raw['language']?.toString(),
      country: raw['country']?.toString(),
      isBreaking: _newsFlag(raw['isBreaking'] ?? raw['is_breaking'] ?? raw['breaking']) || _isBreakingNewsTitle(title),
      isFeatured: _newsFlag(raw['isFeatured'] ?? raw['is_featured'] ?? raw['featured'] ?? raw['isHeadline'] ?? raw['is_headline']),
    );
  }

  static Future<List<NewsArticle>> _fetchGdelt() async {
    final uri = Uri.parse(_gdeltEndpoint).replace(queryParameters: <String, String>{
      'query': _internationalQuery,
      'mode': 'ArtList',
      'format': 'json',
      'maxrecords': '75',
      'timespan': '24h',
      'sort': 'DateDesc',
    });

    try {
      final response = await _httpClient.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (response.statusCode != HttpStatus.ok || response.bodyBytes.length > 4 * 1024 * 1024) {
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

      // No publisher HTML requests during feed loading. RSS/GDELT metadata is enough.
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
    if (_isExcludedDomain(host) || _isLowQualityHeadline(rawTitle)) return null;

    final sourceCountry = raw['sourcecountry']?.toString().trim() ?? '';
    final language = raw['language']?.toString().trim() ?? '';
    // Keep source-country and language metadata instead of dropping non-English editions.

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
      category: _inferArticleCategory(rawTitle),
      language: language.isEmpty ? null : language,
      country: sourceCountry.isEmpty ? null : sourceCountry,
      isBreaking: _isBreakingNewsTitle(rawTitle),
      isFeatured: false,
    );
  }

  static bool _isExcludedDomain(String host) {
    const blocked = <String>{
      'facebook.com', 'instagram.com', 'tiktok.com', 'youtube.com', 'youtu.be',
      'x.com', 'twitter.com', 'reddit.com', 'pinterest.com', 'telegram.me',
      't.me', 'whatsapp.com', 'threads.net',
    };
    return blocked.any((domain) => host == domain || host.endsWith('.$domain'));
  }

  static String _inferArticleCategory(String title) {
    final value = title.toLowerCase();
    if (RegExp(r'\b(football|soccer|fifa|uefa|premier league|champions league|afcon)\b').hasMatch(value)) return 'Desporto';
    if (RegExp(r'\b(artificial intelligence|technology|software|smartphone|cybersecurity|startup)\b').hasMatch(value)) return 'Tecnologia';
    if (RegExp(r'\b(election|parliament|president|government|minister|politics|policy|diplomacy)\b').hasMatch(value)) return 'Política';
    if (RegExp(r'\b(economy|markets|business|trade|inflation|finance)\b').hasMatch(value)) return 'Economia';
    if (RegExp(r'\b(spacecraft|asteroid|planet|nasa|esa|space|telescope)\b').hasMatch(value)) return 'Espaço';
    if (RegExp(r'\b(climate|environment|wildlife|pollution|weather|carbon)\b').hasMatch(value)) return 'Ambiente';
    if (RegExp(r'\b(health|hospital|disease|vaccine|medical)\b').hasMatch(value)) return 'Saúde';
    if (RegExp(r'\b(education|school|university|students)\b').hasMatch(value)) return 'Educação';
    return 'Internacional';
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

  /// Fetches clean paragraphs from the publisher. It does not bypass paywalls
  /// or synthesize missing article text.
  static Future<String?> fetchArticleBody(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    try {
      final response = await _httpClient.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300 || response.bodyBytes.length > 2 * 1024 * 1024) return null;
      final html = utf8.decode(response.bodyBytes, allowMalformed: true);
      final articleMatch = RegExp(r'<article\b[^>]*>([\s\S]*?)</article>', caseSensitive: false).firstMatch(html);
      final itempropMatch = RegExp(r"""<[^>]+itemprop=["']articleBody["'][^>]*>([\s\S]*?)</[^>]+>""", caseSensitive: false).firstMatch(html);
      final mainMatch = RegExp(r'<main\b[^>]*>([\s\S]*?)</main>', caseSensitive: false).firstMatch(html);
      // Never fall back to the entire page: sidebars, related stories and
      // navigation content were being mistaken for the article itself.
      final source = articleMatch?.group(1) ?? itempropMatch?.group(1) ?? mainMatch?.group(1);
      if (source == null || source.isEmpty) return null;
      final cleanedSource = source
          .replaceAll(RegExp(r'<(script|style|nav|footer|header|aside|form|noscript|figure|figcaption)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false), ' ')
          .replaceAll(RegExp(r'<!--([\s\S]*?)-->'), ' ');
      final articleTitle = _plainText(
        _metaContent(html, property: 'og:title') ??
        _metaContent(html, name: 'twitter:title') ??
        (RegExp(r'<h1\b[^>]*>([\s\S]*?)</h1>', caseSensitive: false).firstMatch(source)?.group(1) ?? ''),
      ).toLowerCase();
      final titleWords = articleTitle.split(RegExp(r'[^a-z0-9áéíóúâêôãõç]+'))
          .where((word) => word.length >= 4).toSet();
      final paragraphs = RegExp(r'<p\b[^>]*>([\s\S]*?)</p>', caseSensitive: false)
          .allMatches(cleanedSource)
          .map((match) => _plainText(match.group(1) ?? ''))
          .where((value) => value.length >= 55 && !_looksLikeBoilerplate(value))
          .take(24)
          .toList(growable: false);
      if (paragraphs.isEmpty) return null;
      if (titleWords.isNotEmpty) {
        final opening = paragraphs.take(3).join(' ').toLowerCase();
        final overlap = titleWords.where(opening.contains).length;
        if (overlap == 0) return null;
      }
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
