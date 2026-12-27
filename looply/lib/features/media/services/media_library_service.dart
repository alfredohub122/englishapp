import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MediaFileEntry {
  const MediaFileEntry({
    required this.id,
    required this.uri,
    required this.name,
    required this.title,
    required this.artist,
    required this.album,
    required this.mimeType,
    required this.size,
    required this.duration,
    required this.dateAdded,
    required this.width,
    required this.height,
    this.artwork,
    this.thumbnail,
  });

  final String id;
  final String uri;
  final String name;
  final String title;
  final String artist;
  final String album;
  final String mimeType;
  final int size;
  final int duration;
  final int dateAdded;
  final int width;
  final int height;
  final Uint8List? artwork;
  final Uint8List? thumbnail;

  factory MediaFileEntry.fromMap(Map<Object?, Object?> map) {
    int number(String key) => (map[key] as num?)?.toInt() ?? 0;
    String string(String key) => map[key]?.toString() ?? '';
    return MediaFileEntry(
      id: string('id'),
      uri: string('uri'),
      name: string('name'),
      title: string('title').isEmpty ? string('name') : string('title'),
      artist: string('artist').isEmpty ? 'Artista desconhecido' : string('artist'),
      album: string('album').isEmpty ? 'Álbum desconhecido' : string('album'),
      mimeType: string('mimeType'),
      size: number('size'),
      duration: number('duration'),
      dateAdded: number('dateAdded'),
      width: number('width'),
      height: number('height'),
      artwork: map['artwork'] is Uint8List ? map['artwork'] as Uint8List : null,
      thumbnail: map['thumbnail'] is Uint8List ? map['thumbnail'] as Uint8List : null,
    );
  }

  String get subtitle => artist == 'Artista desconhecido' ? album : artist;
}


class DocumentLibraryEntry {
  const DocumentLibraryEntry({required this.id, required this.uri, required this.name, required this.mimeType, required this.size, required this.modifiedAt});
  final String id;
  final String uri;
  final String name;
  final String mimeType;
  final int size;
  final int modifiedAt;

  factory DocumentLibraryEntry.fromMap(Map<Object?, Object?> map) => DocumentLibraryEntry(
        id: map['id']?.toString() ?? map['uri']?.toString() ?? '',
        uri: map['uri']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Documento',
        mimeType: map['mimeType']?.toString() ?? 'application/octet-stream',
        size: (map['size'] as num?)?.toInt() ?? 0,
        modifiedAt: (map['modifiedAt'] as num?)?.toInt() ?? 0,
      );
}

class MediaLibraryService {
  MediaLibraryService._();

  static const MethodChannel _library = MethodChannel('looply/media_library');
  static const MethodChannel _player = MethodChannel('looply/media_player');
  static const MethodChannel _documents = MethodChannel('looply/document_library');
  static final ValueNotifier<MediaFileEntry?> currentTrack = ValueNotifier<MediaFileEntry?>(null);
  static final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> playerExpanded = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> miniPlayerVisible = ValueNotifier<bool>(true);
  static List<MediaFileEntry> currentQueue = <MediaFileEntry>[];
  static final ValueNotifier<String?> recentTrackId = ValueNotifier<String?>(null);
  static const String _recentTrackKey = 'browseit_recently_played_track_v1';
  static final Map<String, MediaFileEntry> _knownTracks = <String, MediaFileEntry>{};
  static bool _handlerAttached = false;

  static void _attachPlayerEvents() {
    if (_handlerAttached) return;
    _handlerAttached = true;
    _player.setMethodCallHandler((call) async {
      if (call.method != 'stateChanged' || call.arguments is! Map) return;
      final data = Map<Object?, Object?>.from(call.arguments as Map);
      final id = data['trackId']?.toString();
      final nextTrack = id == null ? null : _knownTracks[id];
      if (nextTrack != null) currentTrack.value = nextTrack;
      isPlaying.value = data['isPlaying'] == true;
      final position = (data['position'] as num?)?.toInt() ?? 0;
      if (id != null && id.isNotEmpty) {
        recentTrackId.value = id;
        unawaited(SharedPreferences.getInstance().then<void>((prefs) async { await prefs.setString(_recentTrackKey, id); }));
      }
    });
  }

  static Future<void> restoreRecentTrackId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      recentTrackId.value = prefs.getString(_recentTrackKey);
    } catch (_) {
      recentTrackId.value = null;
    }
  }

  static Future<List<MediaFileEntry>> query(String kind, {int offset = 0, int limit = 48, String? id}) async {
    final rows = await _library.invokeListMethod<Object?>('query', {'kind': kind, 'offset': offset, 'limit': limit, if (id != null) 'id': id});
    return (rows ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(MediaFileEntry.fromMap)
        .toList(growable: false);
  }

  /// O Android consulta documentos pelo MediaStore/SAF na etapa nativa.
  /// Esta API Dart já define o contrato usado pela tela DocumentsScreen.
  static Future<List<DocumentLibraryEntry>> queryDocuments({int offset = 0, int limit = 80}) async {
    final rows = await _documents.invokeListMethod<Object?>('query', <String, Object>{'offset': offset, 'limit': limit.clamp(1, 100).toInt()});
    return (rows ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(DocumentLibraryEntry.fromMap)
        .where((entry) => entry.uri.isNotEmpty)
        .toList(growable: false);
  }

  static Future<void> openDocument(DocumentLibraryEntry entry) async {
    await _documents.invokeMethod<bool>('open', <String, Object>{'uri': entry.uri, 'name': entry.name, 'mimeType': entry.mimeType});
  }

  static Future<void> open(MediaFileEntry entry) async {
    await _library.invokeMethod<bool>('open', {
      'uri': entry.uri,
      'name': entry.name,
      'mimeType': entry.mimeType,
    });
  }

  static Future<void> openPath(String path, {required String name, required String mimeType}) async {
    await _library.invokeMethod<bool>('openPath', {
      'path': path,
      'name': name,
      'mimeType': mimeType,
    });
  }

  static Future<void> savePath(String path, {required String name, required String mimeType}) async {
    await _library.invokeMethod<bool>('savePath', {
      'path': path,
      'name': name,
      'mimeType': mimeType,
    });
  }

  static Future<void> play(MediaFileEntry entry, {List<MediaFileEntry> queue = const <MediaFileEntry>[]}) async {
    _attachPlayerEvents();
    final tracks = queue.isEmpty ? <MediaFileEntry>[entry] : queue;
    currentQueue = List<MediaFileEntry>.unmodifiable(tracks);
    miniPlayerVisible.value = true;
    for (final item in tracks) { _knownTracks[item.id] = item; }
    _knownTracks[entry.id] = entry;
    final response = await _player.invokeMapMethod<String, dynamic>('play', {
      'id': entry.id,
      'uri': entry.uri,
      'title': entry.title,
      'artist': entry.artist,
      'album': entry.album,
      'queue': tracks.map((item) => <String, String>{
        'id': item.id,
        'uri': item.uri,
        'title': item.title,
        'artist': item.artist,
        'album': item.album,
      }).toList(growable: false),
    });
    currentTrack.value = entry;
    recentTrackId.value = entry.id;
    isPlaying.value = response?['isPlaying'] == true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_recentTrackKey, entry.id);
    } catch (_) {}
  }

  static Future<void> restore(MediaFileEntry entry, {List<MediaFileEntry> queue = const <MediaFileEntry>[]}) async {
    _attachPlayerEvents();
    currentQueue = List<MediaFileEntry>.unmodifiable(queue.isEmpty ? <MediaFileEntry>[entry] : queue);
    miniPlayerVisible.value = true;
    for (final item in currentQueue) { _knownTracks[item.id] = item; }
    _knownTracks[entry.id] = entry;
    currentTrack.value = entry;
    recentTrackId.value = entry.id;
    isPlaying.value = false;
    try { await _player.invokeMethod<bool>('restore'); } catch (_) {}
  }

  static Future<void> next() async {
    await _player.invokeMethod<bool>('next');
  }

  static Future<void> previous() async {
    await _player.invokeMethod<bool>('previous');
  }

  static Future<void> pause() async {
    await _player.invokeMethod<bool>('pause');
    isPlaying.value = false;
  }

  static Future<void> resume() async {
    await _player.invokeMethod<bool>('resume');
    isPlaying.value = true;
  }

  static Future<void> seekTo(int positionMs) async {
    await _player.invokeMethod<bool>('seekTo', {'position': positionMs});
  }

  static Future<Map<String, int>> state() async {
    final map = await _player.invokeMapMethod<String, dynamic>('state') ?? const <String, dynamic>{};
    final playing = map['isPlaying'] == true;
    isPlaying.value = playing;
    final trackId = map['trackId']?.toString();
    if (trackId != null && trackId.isNotEmpty) {
      final track = _knownTracks[trackId];
      if (track != null) currentTrack.value = track;
    }
    return {
      'duration': (map['duration'] as num?)?.toInt() ?? 0,
      'position': (map['position'] as num?)?.toInt() ?? 0,
      'isPlaying': playing ? 1 : 0,
    };
  }

  static Future<void> stop() async {
    await _player.invokeMethod<bool>('stop');
    currentTrack.value = null;
    currentQueue = <MediaFileEntry>[];
    miniPlayerVisible.value = false;
    isPlaying.value = false;
  }
}
