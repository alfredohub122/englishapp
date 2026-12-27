import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../backup/data_transfer_service.dart';

/// Sessões e sincronização remotas do BrowseIt Community no Cloudflare Worker.
/// O URL de produção é o padrão; BROWSEIT_WORKER_URL permite substituí-lo em builds.
class BrowseItCloudSync {
  BrowseItCloudSync._();

  static const String _workerUrl = String.fromEnvironment(
    'BROWSEIT_WORKER_URL',
    defaultValue: 'https://browseit-community.browseit-community.workers.dev',
  );
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _sessionKey = 'browseit_cloud_session_v1';
  static const String _editorialSessionKey = 'browseit_editorial_session_v1';
  static Timer? _syncDebounce;
  static Future<void>? _syncInFlight;
  static bool _syncQueued = false;

  static bool get isConfigured =>
      _workerUrl.startsWith('https://') && !_workerUrl.contains('YOUR_SUBDOMAIN');

  static Uri _uri(String path) => Uri.parse('${_workerUrl.replaceFirst(RegExp(r'/+$'), '')}$path');

  /// Authorization header for personal data and app backup endpoints.
  static Future<Map<String, String>> aiAuthorizationHeaders() async {
    if (!isConfigured) {
      throw StateError('O serviço Cloudflare ainda não está configurado.');
    }
    final token = await _secureStorage.read(key: _sessionKey);
    if (token == null || token.isEmpty) {
      throw StateError('Inicia sessão com Google para utilizar a pesquisa com IA.');
    }
    return <String, String>{'Authorization': 'Bearer $token'};
  }

  static Future<Map<String, String>> editorialAuthorizationHeaders() async {
    if (!isConfigured) throw StateError('O serviço BrowseIt Community não está configurado.');
    final token = await _secureStorage.read(key: _editorialSessionKey);
    if (token == null || token.isEmpty) {
      throw StateError('Inicia sessão no BrowseIt para utilizar a IA e interagir com a comunidade.');
    }
    return <String, String>{'Authorization': 'Bearer $token'};
  }

  static Future<bool> get hasEditorialSession async {
    final token = await _secureStorage.read(key: _editorialSessionKey);
    return token != null && token.isNotEmpty;
  }

  static Future<Map<String, dynamic>?> validateEditorialSession() async {
    final token = await _secureStorage.read(key: _editorialSessionKey);
    if (token == null || token.isEmpty || !isConfigured) return null;
    final response = await http.get(
      _uri('/api/v1/editorial/me'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode == 401) { await _clearExpiredSessions(); return null; }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(_decode(response)['error']?.toString() ?? 'Não foi possível validar a sessão.');
    }
    final user = _decode(response)['user'];
    return user is Map ? Map<String, dynamic>.from(user) : null;
  }

  static Future<Map<String, dynamic>> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return _authenticateEditorial('/api/v1/editorial/login', <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'password': password,
    });
  }

  static Future<Map<String, dynamic>> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
    String? ownerSetupCode,
  }) async {
    final payload = <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'password': password,
      'displayName': displayName.trim(),
      if (ownerSetupCode != null && ownerSetupCode.trim().isNotEmpty)
        'ownerSetupCode': ownerSetupCode.trim(),
    };
    return _authenticateEditorial('/api/v1/editorial/register', payload);
  }

  static Future<Map<String, dynamic>> _authenticateEditorial(
    String path,
    Map<String, dynamic> payload,
  ) async {
    if (!isConfigured) throw StateError('O servidor de autenticação não está configurado.');
    final response = await http.post(
      _uri(path),
      headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode(payload),
    ).timeout(const Duration(seconds: 25));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível autenticar a conta.');
    }
    await _storeAuthTokens(body);
    return body;
  }

  static Future<void> _storeAuthTokens(Map<String, dynamic> body) async {
    final userToken = body['sessionToken'];
    final editorialToken = body['editorialToken'];
    if (userToken is! String || userToken.length < 32 ||
        editorialToken is! String || editorialToken.length < 32) {
      throw StateError('O servidor não devolveu as duas sessões necessárias.');
    }
    await _secureStorage.write(key: _sessionKey, value: userToken);
    await _secureStorage.write(key: _editorialSessionKey, value: editorialToken);
  }

  static Future<void> _clearExpiredSessions() async {
    await _secureStorage.delete(key: _sessionKey);
    await _secureStorage.delete(key: _editorialSessionKey);
  }

  static Future<List<Map<String, dynamic>>> fetchCommunityFeed({
    int limit = 40,
    int? before,
    String? beforeId,
  }) async {
    if (!isConfigured) return const <Map<String, dynamic>>[];
    final headers = <String, String>{'Accept': 'application/json'};
    if (await hasEditorialSession) {
      headers.addAll(await editorialAuthorizationHeaders());
    }
    final query = <String, String>{'limit': '${limit.clamp(1, 50)}'};
    if (before != null && before > 0) query['before'] = '$before';
    final cursorId = beforeId?.trim() ?? '';
    if (cursorId.isNotEmpty) query['beforeId'] = cursorId;
    final response = await http.get(
      _uri('/api/v1/feed').replace(queryParameters: query),
      headers: headers,
    ).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar o feed da comunidade.');
    }
    final posts = body['posts'];
    if (posts is! List) return const <Map<String, dynamic>>[];
    return posts.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  static Future<List<Map<String, dynamic>>> fetchPostComments(String postId) async {
    final response = await http.get(_uri('/api/v1/posts/$postId/comments'), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar os comentários.');
    }
    final comments = body['comments'];
    if (comments is! List) return const <Map<String, dynamic>>[];
    return comments.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  static Future<void> addPostComment(String postId, String value) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(
      _uri('/api/v1/posts/$postId/comments'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'body': value}),
    ).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível enviar o comentário.');
    }
  }

  static Future<bool> togglePostLike(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/posts/$postId/like'), headers: headers)
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível atualizar o gosto.');
    }
    return body['liked'] == true;
  }

  static Future<bool> getPostLikeState(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/posts/$postId/like'), headers: headers)
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode == 401) { await _clearExpiredSessions(); return false; }
    if (response.statusCode < 200 || response.statusCode >= 300) return false;
    return body['liked'] == true;
  }

  static Future<void> recordCommunityPostView(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/posts/$postId/view'), headers: headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) return;
  }

  static Future<Map<String, dynamic>> searchAi(String query, {String? conversationId, bool searchWeb = true}) async {
    final value = query.trim();
    if (value.isEmpty) throw StateError('Escreve uma pergunta para pesquisar.');
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(
      _uri('/api/v1/ai/search'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'query': value, 'researchMode': 'auto', 'searchWeb': searchWeb, if (conversationId != null) 'conversationId': conversationId}),
    ).timeout(const Duration(seconds: 55));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível pesquisar na internet.');
    }
    return body;
  }

  /// Carrega imagens apenas quando o utilizador abre o separador Imagens.
  /// O Worker aplica cache por consulta e limita a resposta a 100 imagens.
  /// Converts a short WAV voice recording to text through the Cloudflare Worker.
  /// The OpenRouter secret never leaves the server and is never embedded in the APK.
  static Future<String> transcribeAiAudio({
    required String audioBase64,
    required String format,
  }) async {
    if (audioBase64.isEmpty) throw StateError('A gravação está vazia.');
    if (audioBase64.length > 4.6 * 1024 * 1024) {
      throw StateError('A gravação excede o limite permitido.');
    }
    const supported = <String>{'wav', 'mp3', 'm4a', 'ogg', 'webm', 'flac', 'aac'};
    if (!supported.contains(format.toLowerCase())) {
      throw StateError('Formato de áudio não suportado.');
    }
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(
      _uri('/api/v1/ai/transcribe'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'audio': audioBase64, 'format': format.toLowerCase()}),
    ).timeout(const Duration(seconds: 60));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível transcrever o áudio.');
    }
    final text = body['text']?.toString().trim() ?? '';
    if (text.isEmpty) throw StateError('O modelo não reconheceu palavras nesta gravação.');
    return text;
  }

  static Future<List<Map<String, dynamic>>> searchAiImages(
    String query, {
    String? conversationId,
  }) async {
    final value = query.trim();
    if (value.isEmpty) throw StateError('Não existe uma pesquisa para procurar imagens.');
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(
      _uri('/api/v1/ai/images'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'query': value, if (conversationId != null) 'conversationId': conversationId}),
    ).timeout(const Duration(seconds: 45));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar as imagens.');
    }
    final rows = body['images'];
    if (rows is! List) return <Map<String, dynamic>>[];
    return rows
        .whereType<Map>()
        .take(100)
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  static Future<Map<String, dynamic>> myAccountProfile() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/me/profile'), headers: headers)
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar a conta.');
    }
    final profile = body['profile'] is Map ? Map<String, dynamic>.from(body['profile'] as Map) : <String, dynamic>{};
    final saved = await readUserData('account-profile');
    if (saved == null) return profile;
    return <String, dynamic>{...saved, ...profile};
  }

  static Future<Map<String, dynamic>> updateAccountProfile({
    required String legalName,
    required String dateOfBirth,
    String bio = '',
  }) async {
    final complete = legalName.trim().length >= 4 && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateOfBirth.trim());
    final values = <String, dynamic>{
      'legalName': legalName.trim(),
      'dateOfBirth': dateOfBirth.trim(),
      'bio': bio.trim(),
      'verificationStatus': complete ? 'submitted' : 'incomplete',
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      final headers = await editorialAuthorizationHeaders();
      final response = await http.put(
        _uri('/api/v1/me/profile'),
        headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: jsonEncode(values),
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = _decode(response);
        final profile = body['profile'];
        if (profile is Map) return Map<String, dynamic>.from(profile);
        return values;
      }
      if (response.statusCode != 404 && response.statusCode != 405) {
        throw StateError(_decode(response)['error']?.toString() ?? 'Não foi possível guardar os dados da conta.');
      }
    } catch (error) {
      if (error is StateError) rethrow;
      // Older production Workers do not yet expose PUT /me/profile.
    }
    final saved = await writeUserData('account-profile', values);
    if (!saved) throw StateError('Não foi possível sincronizar os dados da conta.');
    return values;
  }

  static Future<Map<String, dynamic>> myMonetization() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/me/monetization'), headers: headers)
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 404) return <String, dynamic>{'enabled': false, 'ledger': <dynamic>[]};
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar a monetização.');
    }
    return body;
  }


  static Future<List<Map<String, dynamic>>> fetchNotifications() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/notifications'), headers: headers)
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível abrir as notificações.');
    }
    final rows = body['notifications'];
    final list = rows is List ? rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
    final local = await readUserData('notifications-read-state') ?? <String, dynamic>{};
    final readIds = (local['ids'] as List? ?? const []).map((e) => e.toString()).toSet();
    for (final item in list) {
      final id = item['id']?.toString() ?? '';
      if (readIds.contains(id) && item['read_at'] == null) item['read_at'] = -1;
    }
    return list;
  }

  static Future<void> markNotificationRead(String notificationId) async {
    try {
      final headers = await editorialAuthorizationHeaders();
      final response = await http.patch(
        _uri('/api/v1/notifications/$notificationId/read'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode >= 200 && response.statusCode < 300) return;
    } catch (_) {
      // Fall back to per-account synced read state on older Workers.
    }
    final local = await readUserData('notifications-read-state') ?? <String, dynamic>{};
    final ids = (local['ids'] as List? ?? const []).map((e) => e.toString()).toSet()..add(notificationId);
    final saved = await writeUserData('notifications-read-state', {'ids': ids.toList(growable: false)});
    if (!saved) throw StateError('Não foi possível guardar o estado de leitura.');
  }

  static Future<void> markAllNotificationsRead() async {
    try {
      final headers = await editorialAuthorizationHeaders();
      final response = await http.post(_uri('/api/v1/notifications/read-all'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 200 && response.statusCode < 300) return;
    } catch (_) {
      // Fall back to per-account synced read state on older Workers.
    }
    final rows = await fetchNotifications();
    final ids = rows.map((e) => e['id']?.toString() ?? '').where((e) => e.isNotEmpty).toSet();
    final saved = await writeUserData('notifications-read-state', {'ids': ids.toList(growable: false)});
    if (!saved) throw StateError('Não foi possível guardar o estado de leitura.');
  }

  /// Dados por utilizador para sincronizar comentários/reação entre os
  /// dispositivos da mesma conta. Sem sessão/Worker, o app permanece local.
  static Future<Map<String, dynamic>?> readUserData(String namespace) async {
    if (!isConfigured || !_validNamespace(namespace)) return null;
    final token = await _secureStorage.read(key: _sessionKey);
    if (token == null || token.isEmpty) return null;
    final response = await http.get(
      _uri('/api/v1/me/data/$namespace'),
      headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 10));
    if (response.statusCode == 401) {
      await _clearExpiredSessions();
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final data = _decode(response)['data'];
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  static Future<bool> writeUserData(String namespace, Map<String, dynamic> data) async {
    if (!isConfigured || !_validNamespace(namespace)) return false;
    final token = await _secureStorage.read(key: _sessionKey);
    if (token == null || token.isEmpty) return false;
    final response = await http.put(
      _uri('/api/v1/me/data/$namespace'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'data': data}),
    ).timeout(const Duration(seconds: 10));
    if (response.statusCode == 401) {
      await _clearExpiredSessions();
      return false;
    }
    return response.statusCode >= 200 && response.statusCode < 300;
  }

  static bool _validNamespace(String value) =>
      RegExp(r'^[A-Za-z0-9._-]{1,64}$').hasMatch(value);

  static Future<String?> createAuthChallenge() async {
    if (!isConfigured) return null;
    final response = await http
        .post(_uri('/api/v1/auth/challenge'), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    final nonce = body['nonce'];
    if (response.statusCode != 200 || nonce is! String || nonce.isEmpty) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível iniciar a autenticação segura.');
    }
    return nonce;
  }

  static Future<void> authenticateGoogleIdToken({
    required String idToken,
    required String nonce,
  }) async {
    if (!isConfigured) return;
    final response = await http
        .post(
          _uri('/api/v1/auth/google'),
          headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode({'idToken': idToken, 'nonce': nonce}),
        )
        .timeout(const Duration(seconds: 20));
    final body = _decode(response);
    if (response.statusCode != 200) {
      throw StateError(body['error']?.toString() ?? 'O servidor não aceitou a conta Google.');
    }
    await _storeAuthTokens(body);
  }

  /// Agenda a cópia completa do JSON depois de alterações locais, agrupando
  /// mudanças rápidas para não enviar um pedido por cada atualização da UI.
  static void scheduleAppBackup({Duration debounce = const Duration(seconds: 2)}) {
    if (!isConfigured) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(debounce, () {
      _syncDebounce = null;
      unawaited(syncAppBackup().catchError((_) {}));
    });
  }

  static Future<void> syncAppBackup() {
    if (!isConfigured) return Future<void>.value();
    final active = _syncInFlight;
    if (active != null) {
      _syncQueued = true;
      return active;
    }
    final operation = _syncLoop();
    _syncInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_syncInFlight, operation)) _syncInFlight = null;
    });
  }

  static Future<void> _syncLoop() async {
    do {
      _syncQueued = false;
      await _uploadAppBackup();
    } while (_syncQueued);
  }

  static Future<void> _uploadAppBackup() async {
    final token = await _secureStorage.read(key: _sessionKey);
    if (token == null || token.isEmpty) return;

    final exportBytes = await LooplyDataTransfer.buildExportBytes(includeDownloadContents: false, forCloudSync: true);
    final decoded = jsonDecode(utf8.decode(exportBytes));
    final response = await http
        .put(
          _uri('/api/v1/me/data/app-backup'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'data': decoded}),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode == 401) {
      await _clearExpiredSessions();
      return;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(_decode(response)['error']?.toString() ?? 'Não foi possível sincronizar o backup.');
    }
  }

  static Future<void> signOut() async {
    _syncDebounce?.cancel();
    _syncDebounce = null;
    _syncQueued = false;
    final userToken = await _secureStorage.read(key: _sessionKey);
    final editorialToken = await _secureStorage.read(key: _editorialSessionKey);
    if (isConfigured) {
      if (userToken != null && userToken.isNotEmpty) {
        try {
          await http.post(
            _uri('/api/v1/auth/logout'),
            headers: {'Authorization': 'Bearer $userToken'},
          ).timeout(const Duration(seconds: 8));
        } catch (_) {}
      }
      if (editorialToken != null && editorialToken.isNotEmpty) {
        try {
          await http.post(
            _uri('/api/v1/editorial/logout'),
            headers: {'Authorization': 'Bearer $editorialToken'},
          ).timeout(const Duration(seconds: 8));
        } catch (_) {}
      }
    }
    await _clearExpiredSessions();
  }

  static Map<String, dynamic> _decode(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
