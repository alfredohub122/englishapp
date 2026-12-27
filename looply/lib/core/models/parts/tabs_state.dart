part of '../app_models.dart';

enum TabKind { orbitBrowser, browser, appScreen }

class BrowserTab {
  BrowserTab({
    required this.id,
    required this.kind,
    required this.url,
    this.title,
    this.thumbnail,
    this.isIncognito = false,
    this.canGoBack = false,
    this.canGoForward = false,
    this.appScreenLabel,
    this.appScreenIcon,
    DateTime? lastActivity,
  }) : lastActivity = lastActivity ?? DateTime.now();

  final String id;
  final TabKind kind;
  String url;
  String? title;
  Uint8List? thumbnail;
  final bool isIncognito;
  bool canGoBack;
  bool canGoForward;
  String? appScreenLabel;
  IconData? appScreenIcon;
  DateTime lastActivity;

  void touch() {
    lastActivity = DateTime.now();
  }
}

class TabsController extends ChangeNotifier {
  static const String _storageKey = 'looply_open_tabs_v1';
  static const String _activeStorageKey = 'looply_active_tab_v1';
  static const String _backupStorageKey = 'looply_open_tabs_backup_v1';
  static const String _activeBackupStorageKey = 'looply_active_tab_backup_v1';
  final List<BrowserTab> _tabs = [];
  String? _activeTabId;
  final List<Future<void>> _pendingSnapshotWrites = [];
  Timer? _persistTimer;

  List<BrowserTab> get tabs => List.unmodifiable(_tabs);
  int get count => _tabs.length;
  String? get activeTabId => _activeTabId;
  BrowserTab? get activeTab {
    if (_activeTabId == null) return null;
    for (final tab in _tabs) {
      if (tab.id == _activeTabId) return tab;
    }
    return null;
  }

  Future<Directory> _tabSnapshotDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}tab_snapshots');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  String _safeTabSnapshotName(String id) =>
      '${id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.png';

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final candidates = <String>[
        prefs.getString(_storageKey) ?? '',
        prefs.getString(_backupStorageKey) ?? '',
      ].where((value) => value.isNotEmpty).toList(growable: false);

      // Pick the newest complete snapshot by valid tab count. This also
      // recovers when a process is killed between the primary and backup write.
      List<dynamic> decodedTabs = const <dynamic>[];
      var bestCount = -1;
      for (final raw in candidates) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            final validCount = decoded.where((item) =>
              item is Map && item['id'] is String && item['kind'] is String && item['url'] is String
            ).length;
            if (validCount > bestCount) {
              bestCount = validCount;
              decodedTabs = decoded;
            }
          }
        } catch (_) {}
      }

      if (decodedTabs.isNotEmpty) {
        final directory = await _tabSnapshotDirectory();
        for (final item in decodedTabs) {
          if (item is! Map) continue;
          final id = item['id'];
          final kindName = item['kind'];
          final url = item['url'];
          if (id is! String || kindName is! String || url is! String) continue;
          if (url.trim().toLowerCase() == 'looply://ai-search') {
            unawaited(_deleteTabSnapshot(id));
            continue;
          }
          TabKind? kind;
          for (final candidate in TabKind.values) {
            if (candidate.name == kindName) { kind = candidate; break; }
          }
          if (kind == null) continue;
          Uint8List? thumbnail;
          final thumbnailFile = item['thumbnailFile'];
          if (thumbnailFile is String) {
            try {
              final file = File('${directory.path}${Platform.pathSeparator}$thumbnailFile');
              if (await file.exists()) thumbnail = await file.readAsBytes();
            } catch (_) {}
          }
          if (thumbnail == null) {
            final thumbnailBase64 = item['thumbnailBase64'];
            if (thumbnailBase64 is String) {
              try { thumbnail = base64Decode(thumbnailBase64); } catch (_) {}
            }
          }
          final lastActivity = item['lastActivity'];
          _tabs.add(BrowserTab(
            id: id,
            kind: kind,
            url: url,
            title: item['title'] is String ? item['title'] as String : null,
            thumbnail: thumbnail,
            appScreenLabel: item['appScreenLabel'] is String ? item['appScreenLabel'] as String : null,
            appScreenIcon: kind == TabKind.appScreen ? _iconForRestoredScreen(url) : null,
            lastActivity: lastActivity is String ? DateTime.tryParse(lastActivity) : null,
          ));
        }
      }

      // Home, Activity and Games are three screens of the same application
      // shell, not three independent tabs. Older versions could have saved one
      // card per screen; keep only the most recently used shell card.
      final appScreenTabs = _tabs.where((tab) => tab.kind == TabKind.appScreen).toList();
      if (appScreenTabs.length > 1) {
        appScreenTabs.sort((a, b) => b.lastActivity.compareTo(a.lastActivity));
        for (final obsolete in appScreenTabs.skip(1)) {
          _tabs.remove(obsolete);
          unawaited(_deleteTabSnapshot(obsolete.id));
        }
      }

      final activeId = prefs.getString(_activeStorageKey) ??
          prefs.getString(_activeBackupStorageKey);
      if (activeId != null && _tabs.any((tab) =>
          tab.id == activeId && tab.kind != TabKind.appScreen && !tab.isIncognito)) {
        _activeTabId = activeId;
      } else {
        final restorableActive = _tabs.where((tab) => tab.kind != TabKind.appScreen).toList(growable: false);
        _activeTabId = restorableActive.isEmpty ? null : restorableActive.last.id;
      }
    } catch (_) {
      // Sessões corrompidas não impedem o arranque com abas vazias.
    }
    notifyListeners();
  }

  IconData _iconForRestoredScreen(String key) => switch (key) {
    'home_screen' => AppIcons.house,
    'activity_screen' => AppIcons.clockCounterClockwise,
    'games_screen' || 'discover_screen' => AppIcons.sportsEsports,
    _ => AppIcons.squaresFour,
  };

  String _generateTabId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${_tabs.length}_${identityHashCode(this)}';

  BrowserTab createBrowserTab(String url, {String? title, bool isIncognito = false}) {
    final tab = BrowserTab(
      id: _generateTabId(),
      kind: TabKind.browser,
      url: url,
      title: title,
      isIncognito: isIncognito,
    );
    _tabs.add(tab);
    notifyListeners();
    if (!isIncognito) _schedulePersist();
    return tab;
  }

  void activate(String id) {
    if (_activeTabId == id) return;
    _activeTabId = id;
    final tab = getTab(id);
    tab?.touch();
    notifyListeners();
    if (tab != null && !tab.isIncognito) _schedulePersist();
  }

  void updateTab(
    String id, {
    String? url,
    String? title,
    Uint8List? thumbnail,
    bool? canGoBack,
    bool? canGoForward,
  }) {
    final tab = getTab(id);
    if (tab == null) return;
    if (url != null) tab.url = url;
    if (title != null) tab.title = title;
    if (canGoBack != null) tab.canGoBack = canGoBack;
    if (canGoForward != null) tab.canGoForward = canGoForward;
    if (thumbnail != null) {
      tab.thumbnail = thumbnail;
      if (!tab.isIncognito) {
        _trackSnapshotWrite(id, thumbnail);
      }
    }
    tab.touch();
    notifyListeners();

    if (!tab.isIncognito) {
      if (tab.kind != TabKind.appScreen && tab.url.isNotEmpty) {
        unawaited(SessionStore.instance.saveLastPage(
          url: tab.url,
          title: (tab.title?.trim().isNotEmpty ?? false) ? tab.title! : tab.url,
        ));
      }
      // Persist all tab kinds, including the shell-screen cards and their
      // latest thumbnails. The lifecycle flush is only a safety net.
      _schedulePersist();
    }
  }

  // Reaproveita a aba fixa do Orbit Browser se já existir; caso contrário,
  // cria-a. Só deve existir uma instância de TabKind.orbitBrowser de cada vez.
  BrowserTab upsertOrbitBrowserTab(String? url) {
    final existing = getOrbitBrowserTab();
    if (existing != null) {
      if (url != null && url.isNotEmpty) {
        existing.url = url;
      }
      existing.touch();
      notifyListeners();
      _schedulePersist();
      return existing;
    }
    final tab = BrowserTab(
      id: _generateTabId(),
      kind: TabKind.orbitBrowser,
      url: url ?? '',
    );
    _tabs.add(tab);
    notifyListeners();
    _schedulePersist();
    return tab;
  }

  // Reaproveita a única aba do shell (Home / Activity / Games), atualizando
  // o destino, rótulo, ícone e miniatura; não cria uma aba separada por tela.
  BrowserTab upsertAppScreenTab(
    String screenKey,
    String label,
    IconData icon,
    Uint8List? thumbnail,
  ) {
    // All shell destinations share one persistent tab card. Its URL records
    // which shell screen was visible when the card was last captured.
    final existing = getAppScreen(screenKey);
    if (existing != null) {
      existing.url = screenKey;
      existing.title = label;
      existing.appScreenLabel = label;
      existing.appScreenIcon = icon;
      if (thumbnail != null) {
        existing.thumbnail = thumbnail;
        _trackSnapshotWrite(existing.id, thumbnail);
      }
      existing.touch();
      notifyListeners();
      _schedulePersist();
      return existing;
    }
    final tab = BrowserTab(
      id: _generateTabId(),
      kind: TabKind.appScreen,
      url: screenKey,
      title: label,
      thumbnail: thumbnail,
      appScreenLabel: label,
      appScreenIcon: icon,
    );
    _tabs.add(tab);
    if (thumbnail != null) _trackSnapshotWrite(tab.id, thumbnail);
    notifyListeners();
    _schedulePersist();
    return tab;
  }

  void _trackSnapshotWrite(String id, Uint8List bytes) {
    final pending = _saveTabSnapshot(id, bytes);
    _pendingSnapshotWrites.add(pending);
    unawaited(pending.whenComplete(() => _pendingSnapshotWrites.remove(pending)));
  }

  Future<void> _saveTabSnapshot(String id, Uint8List bytes) async {
    try {
      final directory = await _tabSnapshotDirectory();
      final file = File('${directory.path}${Platform.pathSeparator}${_safeTabSnapshotName(id)}');
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      // A grelha continua a funcionar com a miniatura em memória se o disco falhar.
    }
  }

  Future<void> _deleteTabSnapshot(String id) async {
    try {
      if (_pendingSnapshotWrites.isNotEmpty) {
        await Future.wait<void>(_pendingSnapshotWrites.toList(growable: false));
      }
      final directory = await _tabSnapshotDirectory();
      final file = File('${directory.path}${Platform.pathSeparator}${_safeTabSnapshotName(id)}');
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> clearStoredSnapshots() async {
    try {
      if (_pendingSnapshotWrites.isNotEmpty) {
        await Future.wait<void>(_pendingSnapshotWrites.toList(growable: false));
      }
      final directory = await _tabSnapshotDirectory();
      if (await directory.exists()) {
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.png')) {
            await entity.delete();
          }
        }
      }
    } catch (_) {}
  }

  void closeTab(String id) {
    _tabs.removeWhere((tab) => tab.id == id);
    unawaited(_deleteTabSnapshot(id));
    if (_activeTabId == id) {
      _activeTabId = _tabs.where((tab) => tab.kind != TabKind.appScreen).isNotEmpty
          ? _tabs.firstWhere((tab) => tab.kind != TabKind.appScreen).id
          : null;
    }
    notifyListeners();
    _schedulePersist();
  }

  void reorderById(String movingId, String targetId) {
    final from = _tabs.indexWhere((tab) => tab.id == movingId);
    final target = _tabs.indexWhere((tab) => tab.id == targetId);
    if (from < 0 || target < 0 || from == target) return;

    final moving = _tabs.removeAt(from);
    // Depois da remoção, o índice do alvo desloca-se quando o cartão veio
    // de uma posição anterior. Inserir imediatamente antes do alvo deixa
    // os restantes cartões preencherem o espaço com AnimatedPositioned.
    final destination = from < target ? target - 1 : target;
    final safeDestination = destination.clamp(0, _tabs.length).toInt();
    _tabs.insert(safeDestination, moving);
    notifyListeners();
    _schedulePersist();
  }

  void closeTabs(Iterable<String> ids) {
    final removed = ids.toSet();
    if (removed.isEmpty) return;
    _tabs.removeWhere((tab) => removed.contains(tab.id));
    for (final id in removed) { unawaited(_deleteTabSnapshot(id)); }
    if (_activeTabId != null && removed.contains(_activeTabId)) {
      final remaining = _tabs.where((tab) => tab.kind != TabKind.appScreen).toList(growable: false);
      _activeTabId = remaining.isEmpty ? null : remaining.first.id;
    }
    notifyListeners();
    _schedulePersist();
  }

  void closeAllTabs() {
    for (final tab in _tabs) { unawaited(_deleteTabSnapshot(tab.id)); }
    _tabs.clear();
    _activeTabId = null;
    notifyListeners();
    _schedulePersist();
  }

  BrowserTab? getTab(String id) {
    for (final tab in _tabs) {
      if (tab.id == id) return tab;
    }
    return null;
  }

  BrowserTab? getAppScreen(String screenKey) {
    // There is a single card for the whole shell (Home / Activity / Games).
    if (screenKey.isEmpty) return null;
    for (final tab in _tabs) {
      if (tab.kind == TabKind.appScreen) return tab;
    }
    return null;
  }

  BrowserTab? getOrbitBrowserTab() {
    for (final tab in _tabs) {
      if (tab.kind == TabKind.orbitBrowser) return tab;
    }
    return null;
  }

  Future<void> flushPersistence() {
    _persistTimer?.cancel();
    return _persistNow();
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 70), _persistNow);
  }

  Future<void> _persistNow() async {
    try {
      if (_pendingSnapshotWrites.isNotEmpty) {
        await Future.wait<void>(_pendingSnapshotWrites.toList(growable: false));
      }
      final prefs = await SharedPreferences.getInstance();
      final payload = _tabs
          .where((tab) => !tab.isIncognito)
          .map((tab) {
            final thumbnail = tab.thumbnail;
            return <String, Object?>{
              'id': tab.id,
              'kind': tab.kind.name,
              'url': tab.url,
              'title': tab.title,
              'appScreenLabel': tab.appScreenLabel,
              'thumbnailFile': thumbnail != null ? _safeTabSnapshotName(tab.id) : null,
              'thumbnailBase64': thumbnail != null && thumbnail.length <= 70000
                  ? base64Encode(thumbnail)
                  : null,
              'lastActivity': tab.lastActivity.toIso8601String(),
            };
          })
          .toList();
      final encoded = jsonEncode(payload);
      // Keep two independent snapshots. The backup is intentionally written
      // after the main key and is used if a device/process interruption leaves
      // one preference stale or malformed.
      await prefs.setString(_storageKey, encoded);
      await prefs.setString(_backupStorageKey, encoded);
      if (_activeTabId == null || !_tabs.any((tab) => tab.id == _activeTabId && tab.kind != TabKind.appScreen && !tab.isIncognito)) {
        await prefs.remove(_activeStorageKey);
        await prefs.remove(_activeBackupStorageKey);
      } else {
        await prefs.setString(_activeStorageKey, _activeTabId!);
        await prefs.setString(_activeBackupStorageKey, _activeTabId!);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    unawaited(_persistNow());
    super.dispose();
  }
}

final TabsController tabsController = TabsController();
