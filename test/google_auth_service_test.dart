import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/features/reports/sheets/google_auth_service.dart';
import 'package:gabarito_ia/features/reports/sheets/google_sheets_exporter.dart';
import 'package:google_sign_in/google_sign_in.dart';

class _FakeGoogleSignIn extends Fake implements GoogleSignIn {
  _FakeGoogleSignIn({this.shouldThrow = false});

  final bool shouldThrow;

  @override
  Future<GoogleSignInAccount?> signIn() async {
    if (shouldThrow) {
      throw PlatformException(code: 'sign_in_failed', message: 'SHA-1 missing');
    }
    return null;
  }

  @override
  Future<GoogleSignInAccount?> signInSilently({
    bool suppressErrors = true,
    bool reAuthenticate = false,
  }) async =>
      null;

  @override
  Future<GoogleSignInAccount?> signOut() async => null;
}

void main() {
  test('GoogleSignInAuthService usa apenas escopos mínimos drive.file e spreadsheets', () {
    final service = GoogleSignInAuthService(googleSignIn: _FakeGoogleSignIn());
    expect(service.scopes, GoogleSheetsExporter.oauthScopes);
    expect(service.scopes.length, 2);
    expect(service.scopes, contains('https://www.googleapis.com/auth/drive.file'));
    expect(service.scopes, contains('https://www.googleapis.com/auth/spreadsheets'));
  });

  test('signIn cancelado retorna null e PlatformException vira GoogleAuthConfigException', () async {
    final cancelled = GoogleSignInAuthService(googleSignIn: _FakeGoogleSignIn());
    expect(await cancelled.signIn(), isNull);

    final misconfigured = GoogleSignInAuthService(
      googleSignIn: _FakeGoogleSignIn(shouldThrow: true),
    );
    await expectLater(
      misconfigured.signIn,
      throwsA(isA<GoogleAuthConfigException>()),
    );
  });
}
