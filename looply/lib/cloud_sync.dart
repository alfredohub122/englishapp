import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'data_transfer.dart';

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
      throw StateError('Inicia sessão no BrowseIt para publicar e interagir com artigos.');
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

  static Future<Map<String, String>> _optionalEditorialHeaders() async {
    final token = await _secureStorage.read(key: _editorialSessionKey);
    return <String, String>{'Accept': 'application/json', if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token'};
  }

  static Future<List<Map<String, dynamic>>> fetchCommunityFeed({int limit = 40}) async {
    if (!isConfigured) return const <Map<String, dynamic>>[];
    final response = await http.get(
      _uri('/api/v1/feed').replace(queryParameters: {'limit': '$limit'}),
      headers: await _optionalEditorialHeaders(),
    ).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar o feed da comunidade.');
    }
    final posts = body['posts'];
    if (posts is! List) return const <Map<String, dynamic>>[];
    return posts.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
  }

  /// Loads the authenticated author's own posts from D1.
  static Future<List<Map<String, dynamic>>> fetchMyCommunityPosts() async {
    if (!isConfigured || !await hasEditorialSession) {
      return const <Map<String, dynamic>>[];
    }
    try {
      final headers = await editorialAuthorizationHeaders();
      final response = await http.get(
        _uri('/api/v1/posts'),
        headers: {...headers, 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));
      final body = _decode(response);
      if (response.statusCode == 401) {
        await _clearExpiredSessions();
        return const <Map<String, dynamic>>[];
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <Map<String, dynamic>>[];
      }
      final posts = body['posts'];
      if (posts is! List) return const <Map<String, dynamic>>[];
      return posts
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    } catch (_) {
      // The public feed remains usable when this private endpoint is offline.
      return const <Map<String, dynamic>>[];
    }
  }

  static Future<Map<String, dynamic>> createCommunityPost({
    required String title,
    required String summary,
    required String content,
    required String visibility,
    String postType = 'article',
    String contentFormat = 'plain',
    String category = 'Geral',
    List<String> tags = const <String>[],
    Map<String, dynamic>? poll,
    List<String> audience = const <String>[],
    String? imageData,
    String? imageContentType,
  }) async {
    final headers = await editorialAuthorizationHeaders();
    final payload = <String, dynamic>{
      'title': title, 'summary': summary, 'content': content,
      'visibility': visibility, 'postType': postType,
      'contentFormat': contentFormat, 'category': category, 'status': 'published',
      'tags': tags, 'audience': audience, if (poll != null) 'poll': poll,
      if (imageData != null) 'imageData': imageData,
      if (imageContentType != null) 'imageContentType': imageContentType,
    };
    final response = await http.post(
      _uri('/api/v1/posts'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode(payload),
    ).timeout(const Duration(seconds: 35));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'O servidor não conseguiu publicar o artigo.');
    }
    final post = body['post'];
    if (post is! Map) throw StateError('O servidor não devolveu o artigo publicado.');
    return Map<String, dynamic>.from(post);
  }


  static Future<Map<String, dynamic>> updateCommunityPost({
    required String postId,
    required Map<String, dynamic> payload,
  }) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.put(
      _uri('/api/v1/posts/$postId'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode(payload),
    ).timeout(const Duration(seconds: 30));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível atualizar a publicação.');
    }
    final post = body['post'];
    if (post is! Map) throw StateError('O servidor não devolveu a publicação atualizada.');
    return Map<String, dynamic>.from(post);
  }

  static Future<Map<String, dynamic>> fetchPublicAuthorProfile(String userId) async {
    final headers = await _optionalEditorialHeaders();
    final response = await http.get(_uri('/api/v1/users/$userId/profile'), headers: headers)
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar este perfil.');
    }
    return <String, dynamic>{
      'profile': body['profile'] is Map ? Map<String, dynamic>.from(body['profile'] as Map) : <String, dynamic>{},
      'posts': body['posts'] is List ? (body['posts'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(growable: false) : <Map<String, dynamic>>[],
    };
  }

  static Future<bool> isRemoteAiAvailable() async {
    if (!isConfigured || !await hasEditorialSession) return false;
    try {
      final response = await http.get(_uri('/api/v1/ai/status'), headers: await editorialAuthorizationHeaders())
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return false;
      return _decode(response)['enabled'] == true;
    } catch (_) { return false; }
  }

  static Future<List<Map<String, dynamic>>> fetchRemoteAiConversations() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/ai/conversations'), headers: headers)
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar as conversas da conta.');
    }
    final rows = body['conversations'];
    return rows is List ? rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(growable: false) : const <Map<String, dynamic>>[];
  }

  static Future<List<Map<String, dynamic>>> fetchRemoteAiMessages(String conversationId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/ai/conversations/$conversationId/messages'), headers: headers)
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível carregar as mensagens.');
    }
    final rows = body['messages'];
    return rows is List ? rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(growable: false) : const <Map<String, dynamic>>[];
  }

  static Future<Map<String, dynamic>> sendRemoteAiMessage(String message, {String? conversationId}) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(
      _uri('/api/v1/ai/chat'),
      headers: {...headers, 'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'message': message, if (conversationId != null) 'conversationId': conversationId}),
    ).timeout(const Duration(seconds: 90));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'A IA não conseguiu responder.');
    }
    return Map<String, dynamic>.from(body);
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

  static Future<void> repostCommunityPost(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/posts/$postId/repost'), headers: headers)
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível republicar o artigo.');
    }
  }

  static Future<void> recordCommunityPostView(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/posts/$postId/view'), headers: headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) return;
  }

  static Future<bool> subscribeToAuthor(String authorId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/authors/$authorId/subscribe'), headers: headers)
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(body['error']?.toString() ?? 'Não foi possível seguir o autor.');
    }
    return body['following'] == true;
  }

  static Future<Map<String, dynamic>> fetchMyAnalytics() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/me/analytics'), headers: headers).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(body['error']?.toString() ?? 'Não foi possível carregar as estatísticas.');
    final data = body['analytics'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> fetchMyAccountProfile() async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.get(_uri('/api/v1/me/profile'), headers: headers).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(body['error']?.toString() ?? 'Não foi possível carregar a conta.');
    final data = body['profile'];
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  static Future<void> deleteCommunityPost(String postId) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.delete(_uri('/api/v1/posts/$postId'), headers: headers).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(body['error']?.toString() ?? 'Não foi possível eliminar a publicação.');
  }

  static Future<List<Map<String, dynamic>>> searchCommunity(String query, {String type = 'all'}) async {
    if (query.trim().isEmpty) return const <Map<String, dynamic>>[];
    final headers = await _optionalEditorialHeaders();
    final uri = _uri('/api/v1/search').replace(queryParameters: {'q': query.trim(), 'type': type, 'limit': '30'});
    final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(body['error']?.toString() ?? 'A pesquisa BrowseIt falhou.');
    final results = body['results'];
    return results is List ? results.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(growable: false) : const <Map<String, dynamic>>[];
  }

  static Future<Map<String, dynamic>> voteOnPoll(String postId, int optionIndex) async {
    final headers = await editorialAuthorizationHeaders();
    final response = await http.post(_uri('/api/v1/posts/$postId/vote'), headers: {...headers, 'Content-Type':'application/json'}, body: jsonEncode({'optionIndex': optionIndex})).timeout(const Duration(seconds: 15));
    final body = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(body['error']?.toString() ?? 'Não foi possível registar o voto.');
    final poll = body['poll'];
    return poll is Map ? Map<String, dynamic>.from(poll) : <String, dynamic>{};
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

    final exportBytes = await LooplyDataTransfer.buildExportBytes();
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
