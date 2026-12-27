part of '../app_models.dart';

class SearchEngine {
  const SearchEngine({required this.name, required this.domain, required this.urlTemplate, this.assetPath});
  final String name;
  final String domain;
  final String urlTemplate;
  final String? assetPath;
  String buildUrl(String query) => urlTemplate.replaceAll('{q}', Uri.encodeQueryComponent(query));
  String get faviconUrl => 'https://www.google.com/s2/favicons?domain=$domain&sz=128';
}

const List<SearchEngine> searchEngines = [
  SearchEngine(name: 'Google', domain: 'google.com', urlTemplate: 'https://www.google.com/search?q={q}'),
  SearchEngine(name: 'Bing', domain: 'bing.com', urlTemplate: 'https://www.bing.com/search?q={q}'),
  SearchEngine(name: 'DuckDuckGo', domain: 'duckduckgo.com', urlTemplate: 'https://duckduckgo.com/?q={q}'),
  SearchEngine(name: 'Yahoo', domain: 'yahoo.com', urlTemplate: 'https://search.yahoo.com/search?p={q}'),
  SearchEngine(name: 'Brave', domain: 'search.brave.com', urlTemplate: 'https://search.brave.com/search?q={q}'),
  SearchEngine(name: 'Ecosia', domain: 'ecosia.org', urlTemplate: 'https://www.ecosia.org/search?q={q}'),
];

class SearchEngineController extends ValueNotifier<SearchEngine> {
  SearchEngineController() : super(searchEngines.first);

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString('looply_search_engine') ?? searchEngines.first.name;
      value = searchEngines.first;
      SearchEngine? engine;
      for (final item in searchEngines) {
        if (item.name == name) { engine = item; break; }
      }
      if (engine != null) value = engine;
    } catch (_) {}
  }

  void select(SearchEngine engine) {
    value = engine;
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('looply_search_engine', value.name);
    } catch (_) {}
  }
}



final SearchEngineController activeSearchEngine = SearchEngineController();

/// Pesquisas recentes persistentes, independentes do histórico de navegação.
class SearchHistoryController extends ChangeNotifier {
  static const String _storageKey = 'looply_search_history_v1';
  final List<String> _queries = <String>[];
  List<String> get queries => List.unmodifiable(_queries);

  Future<void> restore() async {
    _queries.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _queries.addAll(decoded.whereType<String>().map((value) => value.trim())
              .where((value) => value.isNotEmpty).take(30));
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  void add(String query) {
    final value = query.trim();
    if (value.isEmpty) return;
    _queries.removeWhere((item) => item.toLowerCase() == value.toLowerCase());
    _queries.insert(0, value);
    if (_queries.length > 30) _queries.removeRange(30, _queries.length);
    notifyListeners();
    unawaited(_persist());
  }

  void remove(String query) {
    _queries.remove(query);
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> flushPersistence() => _persist();

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_queries));
    } catch (_) {}
  }
}

final SearchHistoryController searchHistoryController = SearchHistoryController();

enum SiteCategory {
  downloads,
  social,
  entretenimento,
  noticias,
  destaque,
  produtividade,
  desenvolvimento,
  ia,
  apostas,
  compras,
  viagens,
  financas,
  personalizados,
}

const Map<SiteCategory, String> siteCategoryLabels = {
  SiteCategory.downloads: 'Baixar',
  SiteCategory.social: 'Social',
  SiteCategory.entretenimento: 'Vídeo',
  SiteCategory.noticias: 'Notícias',
  SiteCategory.destaque: 'Destaques',
  SiteCategory.produtividade: 'Produtividade',

  SiteCategory.desenvolvimento: 'Desenvolvimento',
  SiteCategory.ia: 'Inteligência artificial',
  SiteCategory.apostas: 'Apostas desportivas',
  SiteCategory.compras: 'Compras',
  SiteCategory.viagens: 'Viagens',
  SiteCategory.financas: 'Finanças e serviços',
  SiteCategory.personalizados: 'Os meus sites',
};

String siteCategoryLabel(SiteCategory category) =>
    siteCategoryLabels[category] ?? category.name;

class QuickSite {
  const QuickSite({
    required this.name,
    required this.url,
    this.assetPath,
    this.iconBase64,
    this.faviconUrl,
    this.category = SiteCategory.destaque,
  });
  final String name;
  final String? assetPath;
  final String url;
  final String? iconBase64;
  final String? faviconUrl;
  final SiteCategory category;
}


const List<QuickSite> allSites = <QuickSite>[
  // Downloads and software.
  QuickSite(name: 'F-Droid', url: 'https://f-droid.org', category: SiteCategory.downloads),
  QuickSite(name: 'APKMirror', url: 'https://www.apkmirror.com', category: SiteCategory.downloads),
  QuickSite(name: 'GitHub', url: 'https://github.com', category: SiteCategory.downloads),
  QuickSite(name: 'SourceForge', url: 'https://sourceforge.net', category: SiteCategory.downloads),
  QuickSite(name: 'Archive.org', url: 'https://archive.org', category: SiteCategory.downloads),
  QuickSite(name: 'Uptodown', url: 'https://www.uptodown.com', category: SiteCategory.downloads),
  QuickSite(name: 'APKPure', url: 'https://apkpure.com', category: SiteCategory.downloads),
  QuickSite(name: 'IzzyOnDroid', url: 'https://apt.izzysoft.de', category: SiteCategory.downloads),
  QuickSite(name: 'FossHub', url: 'https://www.fosshub.com', category: SiteCategory.downloads),
  QuickSite(name: 'Mozilla Add-ons', url: 'https://addons.mozilla.org', category: SiteCategory.downloads),

  // Social networks and communities.
  QuickSite(name: 'Tumblr', url: 'https://www.tumblr.com', category: SiteCategory.social),
  QuickSite(name: 'LinkedIn', url: 'https://www.linkedin.com', category: SiteCategory.social),
  QuickSite(name: 'Pinterest', url: 'https://www.pinterest.com', category: SiteCategory.social),
  QuickSite(name: 'Snapchat', url: 'https://www.snapchat.com', category: SiteCategory.social),
  QuickSite(name: 'X', url: 'https://x.com', category: SiteCategory.social),
  QuickSite(name: 'Blogger', url: 'https://www.blogger.com', category: SiteCategory.social),
  QuickSite(name: 'Facebook', url: 'https://www.facebook.com', category: SiteCategory.social),
  QuickSite(name: 'Instagram', url: 'https://www.instagram.com', category: SiteCategory.social),
  QuickSite(name: 'WhatsApp', url: 'https://web.whatsapp.com', category: SiteCategory.social),
  QuickSite(name: 'Reddit', url: 'https://www.reddit.com', category: SiteCategory.social),
  QuickSite(name: 'Discord', url: 'https://discord.com', category: SiteCategory.social),
  QuickSite(name: 'Telegram', url: 'https://web.telegram.org', category: SiteCategory.social),
  QuickSite(name: 'Threads', url: 'https://www.threads.net', category: SiteCategory.social),
  QuickSite(name: 'Mastodon', url: 'https://mastodon.social', category: SiteCategory.social),
  QuickSite(name: 'Bluesky', url: 'https://bsky.app', category: SiteCategory.social),
  QuickSite(name: 'Signal', url: 'https://signal.org', category: SiteCategory.social),
  QuickSite(name: 'Medium', url: 'https://medium.com', category: SiteCategory.social),
  QuickSite(name: 'Quora', url: 'https://www.quora.com', category: SiteCategory.social),

  // Video and streaming.
  QuickSite(name: 'YouTube', url: 'https://www.youtube.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Vimeo', url: 'https://vimeo.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Dailymotion', url: 'https://www.dailymotion.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Twitch', url: 'https://www.twitch.tv', category: SiteCategory.entretenimento),
  QuickSite(name: 'Netflix', url: 'https://www.netflix.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Prime Video', url: 'https://www.primevideo.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Disney+', url: 'https://www.disneyplus.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Max', url: 'https://www.max.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Crunchyroll', url: 'https://www.crunchyroll.com', category: SiteCategory.entretenimento),
  QuickSite(name: 'Plex', url: 'https://www.plex.tv', category: SiteCategory.entretenimento),
  QuickSite(name: 'Pluto TV', url: 'https://pluto.tv', category: SiteCategory.entretenimento),
  QuickSite(name: 'TED', url: 'https://www.ted.com', category: SiteCategory.entretenimento),

  // News publishers.
  QuickSite(name: 'BBC News', url: 'https://www.bbc.com/news', category: SiteCategory.noticias),
  QuickSite(name: 'Reuters', url: 'https://www.reuters.com', category: SiteCategory.noticias),
  QuickSite(name: 'DW', url: 'https://www.dw.com', category: SiteCategory.noticias),
  QuickSite(name: 'Al Jazeera', url: 'https://www.aljazeera.com', category: SiteCategory.noticias),
  QuickSite(name: 'ANGOP', url: 'https://www.angop.ao', category: SiteCategory.noticias),
  QuickSite(name: 'Africanews', url: 'https://www.africanews.com', category: SiteCategory.noticias),
  QuickSite(name: 'Euronews', url: 'https://www.euronews.com', category: SiteCategory.noticias),
  QuickSite(name: 'France 24', url: 'https://www.france24.com', category: SiteCategory.noticias),
  QuickSite(name: 'Associated Press', url: 'https://apnews.com', category: SiteCategory.noticias),
  QuickSite(name: 'Ver Angola', url: 'https://www.verangola.net', category: SiteCategory.noticias),
  QuickSite(name: 'Jornal de Angola', url: 'https://www.jornaldeangola.ao', category: SiteCategory.noticias),
  QuickSite(name: 'VOA', url: 'https://www.voaportugues.com', category: SiteCategory.noticias),
  QuickSite(name: 'The Guardian', url: 'https://www.theguardian.com', category: SiteCategory.noticias),
  QuickSite(name: 'CNN', url: 'https://edition.cnn.com', category: SiteCategory.noticias),

  // Search, productivity and work.
  QuickSite(name: 'Google', url: 'https://www.google.com', category: SiteCategory.destaque),
  QuickSite(name: 'Bing', url: 'https://www.bing.com', category: SiteCategory.destaque),
  QuickSite(name: 'DuckDuckGo', url: 'https://duckduckgo.com', category: SiteCategory.destaque),
  QuickSite(name: 'Brave Search', url: 'https://search.brave.com', category: SiteCategory.destaque),
  QuickSite(name: 'Wikipedia', url: 'https://www.wikipedia.org', category: SiteCategory.produtividade),
  QuickSite(name: 'Google Drive', url: 'https://drive.google.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Google Docs', url: 'https://docs.google.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Notion', url: 'https://www.notion.so', category: SiteCategory.produtividade),
  QuickSite(name: 'Trello', url: 'https://trello.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Canva', url: 'https://www.canva.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Google Translate', url: 'https://translate.google.com', category: SiteCategory.produtividade),
  QuickSite(name: 'DeepL', url: 'https://www.deepl.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Gmail', url: 'https://mail.google.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Outlook', url: 'https://outlook.live.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Google Calendar', url: 'https://calendar.google.com', category: SiteCategory.produtividade),
  QuickSite(name: 'Dropbox', url: 'https://www.dropbox.com', category: SiteCategory.produtividade),

  // Developer resources.
  QuickSite(name: 'GitLab', url: 'https://gitlab.com', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'Stack Overflow', url: 'https://stackoverflow.com', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'npm', url: 'https://www.npmjs.com', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'pub.dev', url: 'https://pub.dev', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'MDN Web Docs', url: 'https://developer.mozilla.org', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'Replit', url: 'https://replit.com', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'CodePen', url: 'https://codepen.io', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'Docker Hub', url: 'https://hub.docker.com', category: SiteCategory.desenvolvimento),
  QuickSite(name: 'DEV Community', url: 'https://dev.to', category: SiteCategory.desenvolvimento),

  // AI services.
  QuickSite(name: 'BrowseIt AI', url: 'browseit://ai', category: SiteCategory.ia),
  QuickSite(name: 'ChatGPT', url: 'https://chatgpt.com', category: SiteCategory.ia),
  QuickSite(name: 'Gemini', url: 'https://gemini.google.com', category: SiteCategory.ia),
  QuickSite(name: 'Claude', url: 'https://claude.ai', category: SiteCategory.ia),
  QuickSite(name: 'Perplexity', url: 'https://www.perplexity.ai', category: SiteCategory.ia),
  QuickSite(name: 'Hugging Face', url: 'https://huggingface.co', category: SiteCategory.ia),
  QuickSite(name: 'OpenRouter', url: 'https://openrouter.ai', category: SiteCategory.ia),

  // Shopping.
  QuickSite(name: 'Amazon', url: 'https://www.amazon.com', category: SiteCategory.compras),
  QuickSite(name: 'AliExpress', url: 'https://www.aliexpress.com', category: SiteCategory.compras),
  QuickSite(name: 'eBay', url: 'https://www.ebay.com', category: SiteCategory.compras),
  QuickSite(name: 'Jumia', url: 'https://www.jumia.com', category: SiteCategory.compras),
  QuickSite(name: 'Etsy', url: 'https://www.etsy.com', category: SiteCategory.compras),
  QuickSite(name: 'Temu', url: 'https://www.temu.com', category: SiteCategory.compras),

  // Travel.
  QuickSite(name: 'Booking.com', url: 'https://www.booking.com', category: SiteCategory.viagens),
  QuickSite(name: 'Airbnb', url: 'https://www.airbnb.com', category: SiteCategory.viagens),
  QuickSite(name: 'Tripadvisor', url: 'https://www.tripadvisor.com', category: SiteCategory.viagens),
  QuickSite(name: 'Skyscanner', url: 'https://www.skyscanner.net', category: SiteCategory.viagens),
  QuickSite(name: 'Google Maps', url: 'https://maps.google.com', category: SiteCategory.viagens),

  // Finance and services.
  QuickSite(name: 'PayPal', url: 'https://www.paypal.com', category: SiteCategory.financas),
  QuickSite(name: 'Wise', url: 'https://wise.com', category: SiteCategory.financas),
  QuickSite(name: 'XE', url: 'https://www.xe.com', category: SiteCategory.financas),
  QuickSite(name: 'TradingView', url: 'https://www.tradingview.com', category: SiteCategory.financas),
  QuickSite(name: 'Investing.com', url: 'https://www.investing.com', category: SiteCategory.financas),
  QuickSite(name: 'Yahoo Finance', url: 'https://finance.yahoo.com', category: SiteCategory.financas),

  // Sports betting (existing category retained).
  QuickSite(name: 'BantuBet', url: 'https://www.bantubet.com', category: SiteCategory.apostas),
  QuickSite(name: 'PremierBet', url: 'https://www.premierbet.com', category: SiteCategory.apostas),
];


String faviconAssetForUrl(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '') ?? '';
  final safe = host.replaceAll(RegExp(r'[^a-z0-9.-]'), '_');
  return 'assets/icons/favicons/$safe.png';
}

class CustomSitesController extends ChangeNotifier {
  static const String _storageKey = 'looply_custom_sites_v1';
  final List<QuickSite> _sites = [];
  List<QuickSite> get sites => List.unmodifiable(_sites);

  Future<void> restore() async {
    _sites.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) _sites.addAll(decoded.whereType<Map>().map((item) {
          final name = item['name'];
          final url = item['url'];
          if (name is! String || url is! String) return null;
          // Remove the old AI Search shortcut. BrowseIt AI is now a built-in
          // application card and must not be duplicated as a custom website.
          if (url.trim().toLowerCase() == 'looply://ai-search') return null;
          return QuickSite(
            name: name,
            url: url,
            iconBase64: item['iconBase64'] is String ? item['iconBase64'] as String : null,
            faviconUrl: item['faviconUrl'] is String ? item['faviconUrl'] as String : null,
            category: SiteCategory.personalizados,
          );
        }).whereType<QuickSite>());
      }
    } catch (_) {
      // Dados de sites inválidos não impedem a abertura do Looply.
    }
    notifyListeners();
  }

  Future<void> add(QuickSite site) async {
    _sites.removeWhere((item) => item.url == site.url);
    _sites.insert(0, site);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String url) async {
    _sites.removeWhere((item) => item.url == url);
    notifyListeners();
    await _persist();
  }

  Future<void> flushPersistence() => _persist();

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = _sites.map((site) => <String, Object?>{
        'name': site.name,
        'url': site.url,
        'iconBase64': site.iconBase64,
        'faviconUrl': site.faviconUrl,
      }).toList();
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {}
  }
}

final CustomSitesController customSitesController = CustomSitesController();
