import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ponte único para permissões e notificações nativas do BrowseIt.
class BrowseItNotifications {
  BrowseItNotifications._();

  static const MethodChannel _channel = MethodChannel('looply/notifications');
  static final Map<String, int> _lastProgressPercent = <String, int>{};
  static final Map<String, DateTime> _lastProgressAt = <String, DateTime>{};

  static Future<bool> _enabled(String key) async {
    try { return (await SharedPreferences.getInstance()).getBool('browseit_notification_$key') ?? true; } catch (_) { return true; }
  }

  static Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> get hasPermission async {
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openSettings() async {
    try { await _channel.invokeMethod<bool>('openSettings'); } catch (_) {}
  }

  static Future<void> aiResponse(String prompt, String response) async {
    if (!await _enabled('ai')) return;
    final clean = response.replaceAll(RegExp(r'\s+'), ' ').trim();
    await _show(
      title: 'Resposta pronta da IA',
      body: clean.isEmpty ? prompt : clean,
      id: 4200,
      completed: true,
    );
  }

  static Future<void> downloadStarted(String id, String filename) async {
    if (!await _enabled('downloads')) return;
    _lastProgressPercent.remove(id);
    _lastProgressAt.remove(id);
    return _show(
      title: 'A transferir',
      body: filename,
      id: _downloadId(id),
      progress: 0,
      ongoing: true,
    );
  }

  static Future<void> downloadProgress(String id, String filename, double progress) async {
    if (!await _enabled('downloads')) return;
    final percent = (progress * 100).round().clamp(0, 100).toInt();
    final now = DateTime.now();
    final previousPercent = _lastProgressPercent[id];
    final previousAt = _lastProgressAt[id];
    if (previousPercent == percent ||
        (percent < 100 && previousAt != null && now.difference(previousAt).inMilliseconds < 800)) {
      return Future<void>.value();
    }
    _lastProgressPercent[id] = percent;
    _lastProgressAt[id] = now;
    return _show(
      title: 'A transferir',
      body: '$filename · $percent%',
      id: _downloadId(id),
      progress: percent,
      ongoing: true,
    );
  }

  static Future<void> downloadCompleted(String id, String filename) async {
    if (!await _enabled('downloads')) return;
    _lastProgressPercent.remove(id);
    _lastProgressAt.remove(id);
    return _show(
      title: 'Transferência concluída',
      body: filename,
      id: _downloadId(id),
      progress: 100,
      completed: true,
    );
  }

  static Future<void> downloadFailed(String id, String filename) async {
    if (!await _enabled('downloads')) return;
    _lastProgressPercent.remove(id);
    _lastProgressAt.remove(id);
    return _show(
      title: 'Falha na transferência',
      body: filename,
      id: _downloadId(id),
      completed: false,
    );
  }

  static Future<void> _show({
    required String title,
    required String body,
    required int id,
    int progress = -1,
    bool ongoing = false,
    bool completed = false,
  }) async {
    try {
      await _channel.invokeMethod<bool>('show', <String, Object>{
        'title': title,
        'body': body.length > 240 ? '${body.substring(0, 237)}…' : body,
        'id': id,
        'progress': progress,
        'ongoing': ongoing,
        'completed': completed,
      });
    } catch (_) {
      // A ausência da permissão ou indisponibilidade do canal não interrompe a app.
    }
  }

  static int _downloadId(String value) {
    // FNV-1a determinístico: o mesmo download atualiza a mesma notificação.
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return 5000 + (hash % 1000000);
  }
}
