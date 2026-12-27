part of '../app_models.dart';

const Set<String> adBlockDomains = {
  'doubleclick.net', 'googlesyndication.com', 'googleadservices.com',
  'google-analytics.com', 'googletagmanager.com', 'googletagservices.com',
  'adservice.google.com', 'adsystem.com', 'amazon-adsystem.com', 'facebook.net',
  'connect.facebook.net', 'fbcdn.net', 'ads.facebook.com', 'taboola.com',
  'outbrain.com', 'criteo.com', 'criteo.net', 'adroll.com', 'adnxs.com',
  'rubiconproject.com', 'pubmatic.com', 'openx.net', 'casalemedia.com',
  'smartadserver.com', 'advertising.com', 'adform.net', 'adtech.com', 'media.net',
  'yieldmo.com', 'bidswitch.net', 'contextweb.com', 'exoclick.com', 'popads.net',
  'propellerads.com', 'revcontent.com', 'mgid.com', 'zedo.com', 'adblade.com',
  'adcolony.com', 'applovin.com', 'chartboost.com', 'unityads.unity3d.com',
  'vungle.com', 'inmobi.com', 'mopub.com', 'scorecardresearch.com',
  'quantserve.com', 'hotjar.com', 'mixpanel.com', 'segment.io', 'segment.com',
  'amplitude.com', 'crazyegg.com', 'optimizely.com', 'newrelic.com', 'nr-data.net',
  'bugsnag.com', 'sentry.io', 'intercom.io', 'drift.com', 'onesignal.com',
  'pushwoosh.com', 'branch.io', 'adjust.com', 'appsflyer.com', 'kochava.com',
  'tapjoy.com', 'ironsrc.com', 'smaato.net', 'sharethrough.com', 'teads.tv',
  'triplelift.com', 'spotxchange.com', 'adsrvr.org', 'turn.com', 'mathtag.com',
  'bluekai.com', 'krxd.net', 'demdex.net', 'everesttech.net', 'serving-sys.com',
  'atdmt.com', 'adbrite.com', 'adtechus.com', 'burstnet.com', 'chitika.com',
  'clicksor.com', 'infolinks.com', 'kontera.com', 'lijit.com', 'media6degrees.com',
  'pointroll.com', 'quantcast.com', 'rlcdn.com', 'simpli.fi', 'tribalfusion.com',
  'tremorhub.com', 'undertone.com', 'yieldlab.net', 'zergnet.com', 'popcash.net',
  'adsterra.com', 'propellerclick.com', 'clickadu.com', 'galaksion.com',
  'adspyglass.com', 'hilltopads.net', 'juicyads.com', 'trafficjunky.com',
  'exosrv.com', 'moatads.com', 'adsafeprotected.com', 'doubleverify.com',
  'ensighten.com', 'tynt.com', 'addthis.com', 'sharethis.com', 'disqus.com',
  'gemius.pl', 'histats.com', 'statcounter.com', 'clicky.com', 'getclicky.com',
  'woopra.com', 'kissmetrics.com', 'heap.io', 'fullstory.com', 'luckyorange.com',
  'trafficstars.com', 'plugrush.com', 'tsyndicate.com', 'adcash.com',
  'adnium.com', 'ero-advertising.com', 'adxpansion.com', 'onclickads.net',
  'onclickalgo.com', 'onclckmn.com', 'adk2x.com', 'adtrafico.com', 'bebi.com',
  'a-ads.com', 'trafficfactory.biz',
  'mouseflow.com', 'smartlook.com', 'clarity.ms',
};

// Preferências persistentes do motor do navegador e da aparência dos sites.
final ValueNotifier<bool> adBlockEnabled = ValueNotifier<bool>(true);
final ValueNotifier<bool> navigationAcceleratorEnabled = ValueNotifier<bool>(true);
final ValueNotifier<bool> forceDarkWebsitesEnabled = ValueNotifier<bool>(false);
final ValueNotifier<bool> siteThemeFollowsAppEnabled = ValueNotifier<bool>(true);
final ValueNotifier<bool> adaptiveToolbarColorEnabled = ValueNotifier<bool>(false);
final ValueNotifier<bool> browserAutoHideToolbarEnabled = ValueNotifier<bool>(true);
final ValueNotifier<bool> browserPullToRefreshEnabled = ValueNotifier<bool>(true);

bool _runtimePreferenceListenersAttached = false;

Future<void> restoreRuntimeSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    adBlockEnabled.value = prefs.getBool('looply_ad_block_enabled') ?? true;
    navigationAcceleratorEnabled.value = prefs.getBool('looply_navigation_accelerator_enabled') ?? true;
    forceDarkWebsitesEnabled.value = prefs.getBool('looply_force_dark_websites') ?? false;
    siteThemeFollowsAppEnabled.value = prefs.getBool('looply_site_theme_follows_app') ?? true;
    adaptiveToolbarColorEnabled.value = prefs.getBool('looply_adaptive_toolbar_color') ?? false;
    browserAutoHideToolbarEnabled.value = prefs.getBool('looply_browser_auto_hide_toolbar') ?? true;
    browserPullToRefreshEnabled.value = prefs.getBool('looply_browser_pull_to_refresh_enabled') ?? true;
    if (_runtimePreferenceListenersAttached) return;
    _runtimePreferenceListenersAttached = true;
    void persist(String key, ValueNotifier<bool> notifier) {
      notifier.addListener(() => unawaited(prefs.setBool(key, notifier.value)));
    }
    persist('looply_ad_block_enabled', adBlockEnabled);
    persist('looply_navigation_accelerator_enabled', navigationAcceleratorEnabled);
    persist('looply_force_dark_websites', forceDarkWebsitesEnabled);
    persist('looply_site_theme_follows_app', siteThemeFollowsAppEnabled);
    persist('looply_adaptive_toolbar_color', adaptiveToolbarColorEnabled);
    persist('looply_browser_auto_hide_toolbar', browserAutoHideToolbarEnabled);
    persist('looply_browser_pull_to_refresh_enabled', browserPullToRefreshEnabled);
  } catch (_) {}
}


class AdBlockStats extends ChangeNotifier {
  AdBlockStats._();
  static final AdBlockStats instance = AdBlockStats._();

  static const String _storageKey = 'looply_adblock_daily_history_v2';
  static const String _usageStorageKey = 'looply_app_usage_days_v1';
  static const MethodChannel _nativeStatsChannel = MethodChannel('looply/native_adblock');
  final Map<String, int> _dailyCounts = <String, int>{};
  final Set<String> _usageDays = <String>{};
  Timer? _notifyTimer;
  Timer? _persistTimer;
  bool _restored = false;

  bool get isRestored => _restored;
  int get totalBlocked => _dailyCounts.values.fold<int>(0, (sum, value) => sum + value);
  Map<String, int> get dailyHistory => Map.unmodifiable(_dailyCounts);

  List<int> get dailyBuckets => List<int>.generate(7, (index) {
    final date = DateTime.now().subtract(Duration(days: 6 - index));
    return countForDate(date);
  }, growable: false);

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  int countForDate(DateTime date) => _dailyCounts[dateKey(date)] ?? 0;
  bool wasUsedOn(DateTime date) =>
      _usageDays.contains(dateKey(date)) || countForDate(date) > 0;

  /// Rótulos e totais de anúncios bloqueados para os 7 dias mais recentes
  /// (usado na vista "Day" do gráfico de barras da tela de Atividade).
  List<MapEntry<String, int>> get dayView {
    const labels = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
    return List<MapEntry<String, int>>.generate(7, (index) {
      final date = DateTime.now().subtract(Duration(days: 6 - index));
      return MapEntry(labels[date.weekday % 7], countForDate(date));
    }, growable: false);
  }

  /// Totais por semana (segunda a domingo) das últimas 7 semanas, incluindo
  /// a semana atual (usado na vista "Week").
  List<MapEntry<String, int>> get weekView {
    final now = DateTime.now();
    final currentMonday = now.subtract(Duration(days: now.weekday - 1));
    return List<MapEntry<String, int>>.generate(7, (index) {
      final mondayOfWeek = currentMonday.subtract(Duration(days: 7 * (6 - index)));
      var total = 0;
      for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
        total += countForDate(mondayOfWeek.add(Duration(days: dayOffset)));
      }
      return MapEntry('S${index + 1}', total);
    }, growable: false);
  }

  /// Totais por mês dos últimos 7 meses, incluindo o mês atual
  /// (usado na vista "Month").
  List<MapEntry<String, int>> get monthView {
    const labels = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];
    final now = DateTime.now();
    return List<MapEntry<String, int>>.generate(7, (index) {
      final monthsAgo = 6 - index;
      final targetMonthIndex = now.month - 1 - monthsAgo;
      final year = now.year + (targetMonthIndex < 0 ? ((targetMonthIndex + 1) ~/ 12) - 1 : targetMonthIndex ~/ 12);
      final month = ((targetMonthIndex % 12) + 12) % 12 + 1;
      var total = 0;
      for (final key in _dailyCounts.keys) {
        final parts = key.split('-');
        if (parts.length != 3) continue;
        final keyYear = int.tryParse(parts[0]);
        final keyMonth = int.tryParse(parts[1]);
        if (keyYear == year && keyMonth == month) total += _dailyCounts[key] ?? 0;
      }
      return MapEntry(labels[month - 1], total);
    }, growable: false);
  }

  /// Totais por ano dos últimos 5 anos (usado na vista "Year").
  List<MapEntry<String, int>> get yearView {
    final now = DateTime.now();
    return List<MapEntry<String, int>>.generate(5, (index) {
      final year = now.year - (4 - index);
      var total = 0;
      for (final key in _dailyCounts.keys) {
        final parts = key.split('-');
        if (parts.length != 3) continue;
        if (int.tryParse(parts[0]) == year) total += _dailyCounts[key] ?? 0;
      }
      return MapEntry(year.toString(), total);
    }, growable: false);
  }

  /// Uso (verdadeiro/falso) de cada dia da semana atual (segunda a domingo),
  /// usado para marcar os "checks" do Day Streak. Dias futuros são sempre
  /// falsos, mesmo que a semana ainda não tenha terminado.
  List<bool> get currentWeekUsage {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return List<bool>.generate(7, (index) {
      final day = monday.add(Duration(days: index));
      final todayAtMidnight = DateTime(now.year, now.month, now.day);
      final dayAtMidnight = DateTime(day.year, day.month, day.day);
      if (dayAtMidnight.isAfter(todayAtMidnight)) return false;
      return wasUsedOn(day);
    }, growable: false);
  }

  /// Sequência atual de dias consecutivos de uso, terminando hoje ou ontem
  /// (se hoje ainda não tiver uso registado, a sequência de ontem continua
  /// a contar como "em curso" até à meia-noite).
  int get currentStreak {
    final now = DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    if (!wasUsedOn(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (wasUsedOn(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  bool _nativeListenerAttached = false;

  void _attachNativeStatsListener() {
    if (_nativeListenerAttached || defaultTargetPlatform != TargetPlatform.android) return;
    _nativeListenerAttached = true;
    _nativeStatsChannel.setMethodCallHandler((call) async {
      if (call.method == 'statsChanged') await restore();
    });
  }

  Future<void> restore() async {
    _attachNativeStatsListener();
    _dailyCounts.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _dailyCounts
            ..clear()
            ..addEntries(decoded.entries.where((entry) =>
              entry.key is String && entry.value is num && (entry.value as num) >= 0
            ).map((entry) => MapEntry(entry.key as String, (entry.value as num).toInt())));
        }
      }
      _usageDays.clear();
      final rawUsage = prefs.getString(_usageStorageKey);
      if (rawUsage != null && rawUsage.isNotEmpty) {
        final decodedUsage = jsonDecode(rawUsage);
        if (decodedUsage is List) {
          _usageDays.addAll(decodedUsage.whereType<String>().where(
            (key) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key),
          ));
        }
      }
    } catch (_) {
      // Dados antigos/corrompidos não impedem o arranque do navegador.
    } finally {
      // Datas antigas com histórico de navegação são reconhecidas como dias
      // de utilização. O dia atual também é registado ao abrir a aplicação.
      for (final entry in activityController.entries) {
        _usageDays.add(dateKey(entry.timestamp));
      }
      _usageDays.add(dateKey(DateTime.now()));
      if (_usageDays.length > 730) {
        final ordered = _usageDays.toList()..sort();
        _usageDays.removeAll(ordered.take(_usageDays.length - 730));
      }
      _restored = true;
      unawaited(_persistUsageDays());
      notifyListeners();
    }
  }

  Future<void> _persistUsageDays() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ordered = _usageDays.toList()..sort();
      await prefs.setString(_usageStorageKey, jsonEncode(ordered));
    } catch (_) {}
  }

  void registerBlock({DateTime? at}) {
    final key = dateKey(at ?? DateTime.now());
    _dailyCounts[key] = (_dailyCounts[key] ?? 0) + 1;

    // Mantém no máximo dois anos de histórico, evitando crescimento ilimitado
    // do SharedPreferences em sessões de navegação longas.
    if (_dailyCounts.length > 730) {
      final keys = _dailyCounts.keys.toList()..sort();
      for (final oldKey in keys.take(_dailyCounts.length - 730)) {
        _dailyCounts.remove(oldKey);
      }
    }

    _notifyTimer?.cancel();
    _notifyTimer = Timer(const Duration(milliseconds: 180), notifyListeners);
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 650), () {
      unawaited(_persist());
    });
  }

  void clear() {
    _dailyCounts.clear();
    _notifyTimer?.cancel();
    _persistTimer?.cancel();
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> flushPersistence() => _persist();

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(_dailyCounts));
    } catch (_) {}
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    _persistTimer?.cancel();
    super.dispose();
  }
}

bool isAdBlockedUrl(String url) {
  if (!adBlockEnabled.value) return false;
  final uri = Uri.tryParse(url);
  final host = uri?.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (host == null || host.isEmpty) return false;
  if (adBlockDomains.any((domain) => host == domain || host.endsWith('.$domain'))) {
    return true;
  }

  // Heurísticas conservadoras usadas também para rejeitar popups publicitários
  // de subdomínios/hosts novos que ainda não constam na lista de domínios.
  const adHostLabels = <String>{
    'ad', 'ads', 'adserver', 'adservice', 'advert', 'advertising', 'banner',
    'popunder', 'popads', 'clickunder', 'tracker', 'tracking', 'pixel',
    'beacon', 'affiliate', 'sponsored', 'impression', 'prebid', 'adunit',
  };
  final labels = host.split('.').expand((part) => part.split('-'));
  if (labels.any(adHostLabels.contains)) return true;

  final path = uri?.path.toLowerCase() ?? '';
  if (RegExp(r'(?:^|/)(?:ads?|adserver|adservice|advert(?:ising)?|banners?|popunder|clickunder|trackers?|tracking|pixels?|beacons?|impressions?|vast)(?:[/._-]|$)')
      .hasMatch(path)) {
    return true;
  }
  return false;
}
