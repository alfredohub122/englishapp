import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync.dart';
import 'services/news_service.dart';

class LooplyUser {
  const LooplyUser({
    required this.email,
    this.displayName,
    this.photoUrl,
    required this.provider,
  });

  final String email;
  final String? displayName;
  final String? photoUrl;
  final String provider;
}

/// A seleção da conta é feita pelo Credential Manager nativo do Android.
/// Sem Worker configurado, o perfil fica disponível localmente; quando o
/// Worker existir, o ID token é validado remotamente e é criada uma sessão.
class AuthController extends ValueNotifier<LooplyUser?> {
  AuthController() : super(null);

  static const MethodChannel _googleAuth = MethodChannel('browseit/google_auth');
  static const _emailKey = 'looply_auth_email';
  static const _nameKey = 'looply_auth_name';
  static const _photoKey = 'looply_auth_photo';
  static const _providerKey = 'looply_auth_provider';

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString(_emailKey);
      if (email == null || email.trim().isEmpty) return;

      var displayName = prefs.getString(_nameKey);
      if (BrowseItCloudSync.isConfigured) {
        try {
          final remote = await BrowseItCloudSync.validateEditorialSession();
          if (remote == null) {
            await prefs.remove(_emailKey);
            await prefs.remove(_nameKey);
            await prefs.remove(_photoKey);
            await prefs.remove(_providerKey);
            await NewsService.clearPrivateCommunityCache();
            return;
          }
          displayName = remote['displayName']?.toString() ?? displayName;
        } catch (_) {
          // Keep the cached profile available during a temporary offline period.
        }
      }

      value = LooplyUser(
        email: email,
        displayName: displayName,
        photoUrl: prefs.getString(_photoKey),
        provider: prefs.getString(_providerKey) ?? 'google',
      );
    } catch (_) {}
  }

  Future<void> signInWithGoogle() async {
    final nonce = await BrowseItCloudSync.createAuthChallenge();
    final result = await _googleAuth.invokeMapMethod<String, dynamic>(
      'signInGoogle',
      <String, dynamic>{if (nonce != null) 'nonce': nonce},
    );
    if (result == null) throw StateError('O Google não devolveu os dados da conta.');

    final idToken = result['idToken']?.toString() ?? '';
    final email = result['email']?.toString() ?? '';
    final returnedNonce = result['nonce']?.toString() ?? nonce ?? '';
    if (idToken.isEmpty || email.isEmpty || returnedNonce.isEmpty) {
      throw StateError('A credencial Google recebida está incompleta.');
    }

    // A autenticação Cloudflare só é declarada concluída depois de o Worker
    // validar o ID token. Sem Worker, guardamos apenas o perfil local recebido
    // pelo Credential Manager e não persistimos o ID token.
    if (BrowseItCloudSync.isConfigured) {
      await BrowseItCloudSync.authenticateGoogleIdToken(
        idToken: idToken,
        nonce: returnedNonce,
      );
    }

    await _save(LooplyUser(
      email: email,
      displayName: result['displayName']?.toString(),
      photoUrl: result['photoUrl']?.toString(),
      provider: BrowseItCloudSync.isConfigured ? 'google' : 'google-local',
    ));

    if (BrowseItCloudSync.isConfigured) {
      try {
        await BrowseItCloudSync.syncAppBackup();
      } catch (_) {
        // O login não perde a sessão por uma falha temporária na cópia inicial.
      }
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw ArgumentError('Preenche o email e a palavra-passe.');
    }
    final response = await BrowseItCloudSync.signInWithEmail(
      email: email,
      password: password,
    );
    final user = _userFromResponse(response, fallbackEmail: email, provider: 'email');
    await _save(user);
    try {
      await BrowseItCloudSync.syncAppBackup();
    } catch (_) {}
  }

  Future<void> registerWithEmail({
    required String displayName,
    required String email,
    required String password,
    String? ownerSetupCode,
  }) async {
    if (displayName.trim().length < 2 || displayName.trim().length > 60) {
      throw ArgumentError('O nome deve ter entre 2 e 60 caracteres.');
    }
    if (email.trim().isEmpty || password.length < 10) {
      throw ArgumentError('Preenche um email válido e uma palavra-passe com pelo menos 10 caracteres.');
    }
    final response = await BrowseItCloudSync.registerWithEmail(
      displayName: displayName,
      email: email,
      password: password,
      ownerSetupCode: ownerSetupCode,
    );
    final user = _userFromResponse(response, fallbackEmail: email, provider: 'email');
    await _save(user);
    try {
      await BrowseItCloudSync.syncAppBackup();
    } catch (_) {}
  }

  LooplyUser _userFromResponse(
    Map<String, dynamic> response, {
    required String fallbackEmail,
    required String provider,
  }) {
    final rawUser = response['user'];
    final user = rawUser is Map ? Map<String, dynamic>.from(rawUser) : <String, dynamic>{};
    return LooplyUser(
      email: user['email']?.toString() ?? fallbackEmail.trim().toLowerCase(),
      displayName: user['displayName']?.toString() ?? user['display_name']?.toString(),
      photoUrl: user['photoUrl']?.toString() ?? user['picture_url']?.toString(),
      provider: provider,
    );
  }

  Future<void> _save(LooplyUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, user.email);
    await prefs.setString(_providerKey, user.provider);
    if (user.displayName != null) {
      await prefs.setString(_nameKey, user.displayName!);
    } else {
      await prefs.remove(_nameKey);
    }
    if (user.photoUrl != null) {
      await prefs.setString(_photoKey, user.photoUrl!);
    } else {
      await prefs.remove(_photoKey);
    }
    value = user;
  }

  Future<void> signOut() async {
    await BrowseItCloudSync.signOut();
    await NewsService.clearPrivateCommunityCache();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_emailKey);
    await prefs.remove(_nameKey);
    await prefs.remove(_photoKey);
    await prefs.remove(_providerKey);
    value = null;
  }
}

final AuthController authController = AuthController();
