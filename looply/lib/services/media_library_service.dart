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

class MediaLibraryService {
  MediaLibraryService._();

  static const MethodChannel _library = MethodChannel('looply/media_library');
  static const MethodChannel _player = MethodChannel('looply/media_player');
  static final ValueNotifier<MediaFileEntry?> currentTrack = ValueNotifier<MediaFileEntry?>(null);
  static final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> recentTrackId = ValueNotifier<String?>(null);
  static const String _recentTrackKey = 'browseit_recently_played_track_v1';

  static Future<void> restoreRecentTrackId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      recentTrackId.value = prefs.getString(_recentTrackKey);
    } catch (_) {
      recentTrackId.value = null;
    }
  }

  static Future<List<MediaFileEntry>> query(String kind) async {
    final rows = await _library.invokeListMethod<Object?>('query', {'kind': kind});
    return (rows ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(MediaFileEntry.fromMap)
        .toList(growable: false);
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

  static Future<void> play(MediaFileEntry entry) async {
    final response = await _player.invokeMapMethod<String, dynamic>('play', {'uri': entry.uri});
    currentTrack.value = entry;
    recentTrackId.value = entry.id;
    isPlaying.value = response?['isPlaying'] == true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_recentTrackKey, entry.id);
    } catch (_) {}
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
    return {
      'duration': (map['duration'] as num?)?.toInt() ?? 0,
      'position': (map['position'] as num?)?.toInt() ?? 0,
      'isPlaying': map['isPlaying'] == true ? 1 : 0,
    };
  }

  static Future<void> stop() async {
    await _player.invokeMethod<bool>('stop');
    currentTrack.value = null;
    isPlaying.value = false;
  }
}
