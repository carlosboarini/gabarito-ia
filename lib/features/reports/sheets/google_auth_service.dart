import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'google_sheets_api_client.dart';
import 'google_sheets_exporter.dart';

class GoogleAuthSession {
  const GoogleAuthSession({
    required this.email,
    required this.accessToken,
    this.displayName,
  });

  final String email;
  final String? displayName;
  final String accessToken;

  bool get hasValidToken => accessToken.isNotEmpty;
}

class GoogleAuthConfigException implements Exception {
  const GoogleAuthConfigException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Contrato de autenticação OAuth 2.0 progressiva do Gabarito IA.
abstract class GoogleAuthService {
  List<String> get scopes;

  Future<GoogleAuthSession?> signIn();
  Future<GoogleAuthSession?> signInSilently();
  Future<void> signOut();
}

/// Implementação real via `google_sign_in` com escopos mínimos
/// (`drive.file` + `spreadsheets`).
class GoogleSignInAuthService implements GoogleAuthService {
  GoogleSignInAuthService({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn ??
            GoogleSignIn(scopes: GoogleSheetsExporter.oauthScopes);

  final GoogleSignIn _googleSignIn;

  @override
  List<String> get scopes => GoogleSheetsExporter.oauthScopes;

  @override
  Future<GoogleAuthSession?> signIn() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) return null;
      final auth = await account.authentication;
      final token = auth.accessToken;
      if (token == null || token.isEmpty) {
        throw const GoogleAuthConfigException(
          'Não foi possível obter o token OAuth. Confira as credenciais em docs/07-guia-camera-oauth-e-sqlite.md.',
        );
      }
      return GoogleAuthSession(
        email: account.email,
        displayName: account.displayName,
        accessToken: token,
      );
    } on PlatformException catch (e) {
      throw GoogleAuthConfigException(
        'OAuth Google ainda não configurado neste build (${e.code}). '
        'Siga docs/07-guia-camera-oauth-e-sqlite.md.',
      );
    } catch (e) {
      if (e is GoogleAuthConfigException) rethrow;
      throw GoogleAuthConfigException(
        'Falha ao autenticar no Google ($e). '
        'Verifique Client ID / SHA-1 em docs/07-guia-camera-oauth-e-sqlite.md.',
      );
    }
  }

  @override
  Future<GoogleAuthSession?> signInSilently() async {
    try {
      final account = await _googleSignIn.signInSilently();
      if (account == null) return null;
      final auth = await account.authentication;
      final token = auth.accessToken;
      if (token == null || token.isEmpty) return null;
      return GoogleAuthSession(
        email: account.email,
        displayName: account.displayName,
        accessToken: token,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignora erro caso já desconectado.
    }
  }
}

final googleAuthServiceProvider = Provider<GoogleAuthService>(
  (ref) => GoogleSignInAuthService(),
);

final googleAuthSessionProvider = StateProvider<GoogleAuthSession?>(
  (ref) => null,
);

final googleSheetsApiClientProvider = Provider<GoogleSheetsApiClient>(
  (ref) => GoogleSheetsApiClient(),
);
