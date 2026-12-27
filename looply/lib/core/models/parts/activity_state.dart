part of '../app_models.dart';

enum ActivityKind { site, game }

class ActivityEntry {
  ActivityEntry({required this.kind, required this.title, required this.url, DateTime? timestamp})
      : timestamp = timestamp ?? DateTime.now();
  final ActivityKind kind;
  final String title;
  final String url;
  final DateTime timestamp;
}

String _activityEntryKey(ActivityEntry entry) =>
    '${entry.kind.name}|${entry.url}|${entry.timestamp.microsecondsSinceEpoch}';

class ActivityController extends ChangeNotifier {
  static const String _storageKey = 'looply_browsing_history_v1';
  final List<ActivityEntry> _entries = [];
  List<ActivityEntry> get entries => List.unmodifiable(_entries.reversed);

  Future<void> restore() async {
    _entries.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) _entries.addAll(decoded.whereType<Map>().map((item) {
          final kindName = item['kind'];
          final title = item['title'];
          final url = item['url'];
          final timestamp = item['timestamp'];
          if (kindName is! String || title is! String || url is! String) return null;
          ActivityKind? kind;
          for (final candidate in ActivityKind.values) {
            if (candidate.name == kindName) { kind = candidate; break; }
          }
          if (kind == null) return null;
          return ActivityEntry(
            kind: kind,
            title: title,
            url: url,
            timestamp: timestamp is String ? DateTime.tryParse(timestamp) : null,
          );
        }).whereType<ActivityEntry>().toList().take(200));
      }
    } catch (_) {}
    notifyListeners();
  }

  void log(ActivityKind kind, String title, String url) {
    if (url.trim().isEmpty) return;
    final now = DateTime.now();
    if (_entries.isNotEmpty) {
      final latest = _entries.last;
      if (latest.url == url && now.difference(latest.timestamp).inSeconds < 3) return;
    }
    _entries.add(ActivityEntry(kind: kind, title: title, url: url, timestamp: now));
    if (_entries.length > 200) _entries.removeAt(0);
    notifyListeners();
    unawaited(_persist());
  }

  void removeEntries(Iterable<ActivityEntry> entries) {
    final keys = entries.map(_activityEntryKey).toSet();
    if (keys.isEmpty) return;
    _entries.removeWhere((entry) => keys.contains(_activityEntryKey(entry)));
    notifyListeners();
    unawaited(_persist());
  }

  void clear() {
    _entries.clear();
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> flushPersistence() => _persist();

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = _entries.map((entry) => <String, Object?>{
        'kind': entry.kind.name,
        'title': entry.title,
        'url': entry.url,
        'timestamp': entry.timestamp.toIso8601String(),
      }).toList();
      await prefs.setString(_storageKey, jsonEncode(payload));
    } catch (_) {}
  }
}

final ActivityController activityController = ActivityController();

// A aba especial do Orbit Browser mantém uma única instância persistente,
// reutilizada em toda a navegação da aplicação (como um separador fixo).
