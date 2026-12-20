import 'dart:convert';

import 'package:http/http.dart' as http;

class LyricsResult {
  const LyricsResult({
    required this.text,
    required this.source,
    this.synchronized = false,
  });

  final String text;
  final String source;
  final bool synchronized;
}

/// Multiple public sources for lyrics and YouTube captions.
/// YouTube support reads captions exposed by the video player; it does not
/// download or transcribe the audio track itself.
class LyricsService {
  LyricsService._();

  static const Duration _timeout = Duration(seconds: 14);
  static const Map<String, String> _lrclibHeaders = {
    'Accept': 'application/json',
    'User-Agent': 'BrowseIt/1.0 (https://github.com/alfredohub122/englishapp)',
  };

  static Future<LyricsResult?> findLyrics({
    required String title,
    required String artist,
    String album = '',
    int durationMs = 0,
  }) async {
    final cleanTitle = title.trim();
    final cleanArtist = artist.trim();
    if (cleanTitle.isEmpty) return null;

    final exact = await _findOnLrcLib(
      title: cleanTitle,
      artist: cleanArtist,
      album: album.trim(),
      durationMs: durationMs,
    );
    if (exact != null) return exact;

    final aggregate = await _findOnLyricsOvh(
      title: cleanTitle,
      artist: cleanArtist,
    );
    if (aggregate != null) return aggregate;
    return null;
  }

  static Future<LyricsResult?> _findOnLrcLib({
    required String title,
    required String artist,
    required String album,
    required int durationMs,
  }) async {
    if (artist.isEmpty || artist.toLowerCase() == 'artista desconhecido') {
      return _searchLrcLib(title: title, artist: '');
    }

    try {
      final query = <String, String>{
        'track_name': title,
        'artist_name': artist,
      };
      if (album.isNotEmpty && album.toLowerCase() != 'álbum desconhecido') {
        query['album_name'] = album;
      }
      final durationSeconds = durationMs ~/ 1000;
      if (durationSeconds >= 1 && durationSeconds <= 3600) {
        query['duration'] = durationSeconds.toString();
      }

      final uri = Uri.https('lrclib.net', '/api/get', query);
      final response = await http.get(uri, headers: _lrclibHeaders).timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final result = _fromLrcLibRecord(decoded);
          if (result != null) return result;
        }
      }
    } catch (_) {
      // A indisponibilidade de uma fonte não deve impedir as restantes.
    }

    return _searchLrcLib(title: title, artist: artist);
  }

  static Future<LyricsResult?> _searchLrcLib({
    required String title,
    required String artist,
  }) async {
    try {
      final queryText = [title, if (artist.isNotEmpty) artist].join(' ');
      final uri = Uri.https('lrclib.net', '/api/search', {'q': queryText});
      final response = await http.get(uri, headers: _lrclibHeaders).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return null;

      final records = decoded.whereType<Map>().toList(growable: false);
      if (records.isEmpty) return null;
      records.sort((a, b) => _matchScore(b, title, artist).compareTo(_matchScore(a, title, artist)));

      for (final record in records.take(8)) {
        if (_matchScore(record, title, artist) < 2) continue;
        final result = _fromLrcLibRecord(record);
        if (result != null) return result;
      }
    } catch (_) {
      // Continue with Lyrics.ovh.
    }
    return null;
  }

  static int _matchScore(Map record, String wantedTitle, String wantedArtist) {
    final title = _normalise(record['trackName']?.toString() ?? record['name']?.toString() ?? '');
    final artist = _normalise(record['artistName']?.toString() ?? '');
    final targetTitle = _normalise(wantedTitle);
    final targetArtist = _normalise(wantedArtist);
    var score = 0;

    if (title == targetTitle) {
      score += 5;
    } else if (title.isNotEmpty && targetTitle.isNotEmpty &&
        (title.contains(targetTitle) || targetTitle.contains(title))) {
      score += 3;
    }
    if (targetArtist.isNotEmpty) {
      if (artist == targetArtist) {
        score += 5;
      } else if (artist.isNotEmpty &&
          (artist.contains(targetArtist) || targetArtist.contains(artist))) {
        score += 3;
      }
    }
    return score;
  }

  static LyricsResult? _fromLrcLibRecord(Map record) {
    if (record['instrumental'] == true) return null;
    final synced = record['syncedLyrics']?.toString().trim() ?? '';
    final plain = record['plainLyrics']?.toString().trim() ?? '';
    if (synced.isNotEmpty) {
      return LyricsResult(text: synced, source: 'LRCLIB', synchronized: true);
    }
    if (plain.isNotEmpty) {
      return LyricsResult(text: plain, source: 'LRCLIB');
    }
    return null;
  }

  static Future<LyricsResult?> _findOnLyricsOvh({
    required String title,
    required String artist,
  }) async {
    if (artist.isEmpty || artist.toLowerCase() == 'artista desconhecido') return null;
    try {
      final uri = Uri.https('api.lyrics.ovh', '/v1/$artist/$title');
      final response = await http.get(
        uri,
        headers: const {'Accept': 'application/json'},
      ).timeout(_timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final lyrics = decoded['lyrics']?.toString().trim() ?? '';
      if (lyrics.isEmpty) return null;
      return LyricsResult(text: lyrics, source: 'Lyrics.ovh');
    } catch (_) {
      return null;
    }
  }

  static Future<LyricsResult> captionsFromYoutube(String input) async {
    final videoId = _youtubeVideoId(input);
    if (videoId == null) {
      throw StateError('O link do YouTube não é válido.');
    }

    final watchUri = Uri.https('www.youtube.com', '/watch', {'v': videoId});
    final watchResponse = await http.get(watchUri, headers: const {
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'pt-PT,pt;q=0.9,en;q=0.8',
      'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Mobile Safari/537.36',
    }).timeout(_timeout);

    if (watchResponse.statusCode != 200) {
      throw StateError('O YouTube não permitiu obter os dados deste vídeo.');
    }

    var playerResponse = _extractPlayerResponse(watchResponse.body);
    var rawTracks = _captionTracks(playerResponse);

    // Fallback through YouTube's player endpoint when the watch page omits
    // the embedded player response.
    if ((rawTracks == null || rawTracks.isEmpty)) {
      final apiKey = _extractConfigValue(watchResponse.body, 'INNERTUBE_API_KEY');
      if (apiKey != null) {
        try {
          final playerUri = Uri.https('www.youtube.com', '/youtubei/v1/player', {
            'key': apiKey,
            'prettyPrint': 'false',
          });
          final playerRequest = await http.post(
            playerUri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Origin': 'https://www.youtube.com',
              'Referer': 'https://www.youtube.com/',
              'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/125.0 Mobile Safari/537.36',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'WEB',
                  'clientVersion': _extractConfigValue(watchResponse.body, 'INNERTUBE_CLIENT_VERSION') ?? '2.20261218.01.00',
                  'hl': 'pt',
                },
              },
              'videoId': videoId,
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          ).timeout(_timeout);
          if (playerRequest.statusCode == 200) {
            final decoded = jsonDecode(playerRequest.body);
            if (decoded is Map) {
              playerResponse = Map<String, dynamic>.from(decoded);
              rawTracks = _captionTracks(playerResponse);
            }
          }
        } catch (_) {
          // The embedded player response remains the primary path.
        }
      }
    }

    if (rawTracks is! List || rawTracks.isEmpty) {
      throw StateError('Este vídeo não disponibiliza legendas acessíveis no YouTube.');
    }

    final tracks = rawTracks.whereType<Map>().where((track) =>
      (track['baseUrl']?.toString() ?? '').startsWith('http')
    ).toList(growable: false);
    if (tracks.isEmpty) {
      throw StateError('Não foram encontradas faixas de legendas acessíveis.');
    }

    tracks.sort((a, b) => _captionPreference(a).compareTo(_captionPreference(b)));
    String? transcript;
    String language = '';

    for (final track in tracks) {
      final baseUrl = track['baseUrl']?.toString();
      if (baseUrl == null || baseUrl.isEmpty) continue;
      final languageCode = track['languageCode']?.toString() ?? '';
      language = languageCode.isEmpty ? 'original' : languageCode;

      try {
        final captionUri = Uri.parse(baseUrl);
        final jsonUri = captionUri.replace(queryParameters: {
          ...captionUri.queryParameters,
          'fmt': 'json3',
        });
        final captionResponse = await http.get(jsonUri, headers: const {
          'Accept': 'application/json,*/*',
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/125.0 Mobile Safari/537.36',
        }).timeout(_timeout);

        if (captionResponse.statusCode == 200 && captionResponse.body.trim().isNotEmpty) {
          transcript = _parseJson3Captions(captionResponse.body);
        }
        if (transcript == null || transcript!.trim().isEmpty) {
          final vttUri = captionUri.replace(queryParameters: {
            ...captionUri.queryParameters,
            'fmt': 'vtt',
          });
          final vttResponse = await http.get(vttUri).timeout(_timeout);
          if (vttResponse.statusCode == 200) transcript = _parseVtt(vttResponse.body);
        }
        if (transcript != null && transcript!.trim().isNotEmpty) break;
      } catch (_) {
        transcript = null;
      }
    }

    if (transcript == null || transcript!.trim().isEmpty) {
      throw StateError('O YouTube encontrou a faixa de legendas, mas não conseguiu entregar o texto.');
    }

    return LyricsResult(
      text: transcript!.trim(),
      source: 'Legendas do YouTube${language.isEmpty ? '' : ' · $language'}',
      synchronized: true,
    );
  }

  static int _captionPreference(Map track) {
    final language = (track['languageCode']?.toString() ?? '').toLowerCase();
    final kind = track['kind']?.toString() ?? '';
    var score = 0;
    if (language.startsWith('pt')) {
      score += 0;
    } else if (language.startsWith('en')) {
      score += 10;
    } else {
      score += 20;
    }
    if (kind == 'asr') score += 3;
    return score;
  }

  static dynamic _captionTracks(Map<String, dynamic>? playerResponse) {
    if (playerResponse == null) return null;
    final captions = playerResponse['captions'];
    final renderer = captions is Map ? captions['playerCaptionsTracklistRenderer'] : null;
    return renderer is Map ? renderer['captionTracks'] : null;
  }

  static String? _extractConfigValue(String html, String key) {
    final marker = html.indexOf(key);
    if (marker < 0) return null;
    final colon = html.indexOf(':', marker + key.length);
    if (colon < 0) return null;
    var quoteIndex = -1;
    var quote = '';
    for (var i = colon + 1; i < html.length; i++) {
      final char = html[i];
      if (char == '"' || char == "'") {
        quoteIndex = i;
        quote = char;
        break;
      }
      if (char == ',' || char == '}' || char == '\n') return null;
    }
    if (quoteIndex < 0) return null;
    final end = html.indexOf(quote, quoteIndex + 1);
    if (end <= quoteIndex + 1) return null;
    return html.substring(quoteIndex + 1, end);
  }

  static Map<String, dynamic>? _extractPlayerResponse(String html) {
    const marker = 'ytInitialPlayerResponse';
    var searchFrom = 0;
    while (true) {
      final markerIndex = html.indexOf(marker, searchFrom);
      if (markerIndex < 0) return null;
      final equals = html.indexOf('=', markerIndex + marker.length);
      if (equals < 0) return null;
      final start = html.indexOf('{', equals + 1);
      if (start < 0) return null;

      var depth = 0;
      var inString = false;
      var escaped = false;
      for (var i = start; i < html.length; i++) {
        final char = html[i];
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (char == '\\') {
            escaped = true;
          } else if (char == '"') {
            inString = false;
          }
          continue;
        }
        if (char == '"') {
          inString = true;
        } else if (char == '{') {
          depth++;
        } else if (char == '}') {
          depth--;
          if (depth == 0) {
            try {
              final decoded = jsonDecode(html.substring(start, i + 1));
              if (decoded is Map) return Map<String, dynamic>.from(decoded);
            } catch (_) {
              break;
            }
          }
        }
      }
      searchFrom = markerIndex + marker.length;
    }
  }

  static String? _parseJson3Captions(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final events = decoded['events'];
      if (events is! List) return null;
      final lines = <String>[];
      for (final event in events.whereType<Map>()) {
        final segments = event['segs'];
        if (segments is! List) continue;
        final line = segments.whereType<Map>()
            .map((segment) => segment['utf8']?.toString() ?? '')
            .join()
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (line.isEmpty || _isMusicLabel(line)) continue;
        if (lines.isEmpty || lines.last != line) lines.add(line);
      }
      return lines.join('\n');
    } catch (_) {
      return null;
    }
  }

  static String _parseVtt(String body) {
    final lines = <String>[];
    for (final raw in body.replaceAll('\r', '').split('\n')) {
      final line = raw.trim();
      if (line.isEmpty ||
          line == 'WEBVTT' ||
          line.startsWith('NOTE') ||
          line.contains('-->') ||
          RegExp(r'^\d+$').hasMatch(line)) {
        continue;
      }
      final cleaned = line
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .trim();
      if (cleaned.isNotEmpty && !_isMusicLabel(cleaned) && (lines.isEmpty || lines.last != cleaned)) {
        lines.add(cleaned);
      }
    }
    return lines.join('\n');
  }

  static bool _isMusicLabel(String value) {
    final normal = value.toLowerCase().trim();
    return normal == '[music]' || normal == '(music)' || normal == '[música]' || normal == '(música)';
  }

  static String? _youtubeVideoId(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    if (host == 'youtu.be') {
      return uri.pathSegments.isEmpty ? null : _validVideoId(uri.pathSegments.first);
    }
    if (!host.endsWith('youtube.com') && !host.endsWith('youtube-nocookie.com')) return null;
    final queryId = uri.queryParameters['v'];
    if (queryId != null) return _validVideoId(queryId);
    final segments = uri.pathSegments;
    for (final marker in ['shorts', 'embed', 'live']) {
      final index = segments.indexOf(marker);
      if (index >= 0 && index + 1 < segments.length) return _validVideoId(segments[index + 1]);
    }
    return null;
  }

  static String? _validVideoId(String input) {
    final id = input.trim();
    return RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
  }

  static String _normalise(String value) {
    final ascii = value.toLowerCase()
        .replaceAll('á', 'a').replaceAll('à', 'a').replaceAll('â', 'a').replaceAll('ã', 'a')
        .replaceAll('é', 'e').replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o').replaceAll('ô', 'o').replaceAll('õ', 'o')
        .replaceAll('ú', 'u').replaceAll('ü', 'u')
        .replaceAll('ç', 'c');
    return ascii
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }
}
