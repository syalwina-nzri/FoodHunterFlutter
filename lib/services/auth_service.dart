import '../core/uitm_email.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'firestore_service.dart';

/// Google sign-in on top of Firebase Auth.
///
/// Requires (one-time, in the Firebase console):
///  * Authentication -> Sign-in method -> Google: enabled
///  * the app's SHA-1 / SHA-256 added under Project settings -> Android app
///  * a fresh android/app/google-services.json downloaded afterwards
/// The google-services plugin then generates `default_web_client_id`, which
/// google_sign_in picks up automatically. Alternatively pass the web client id
/// with `--dart-define=GOOGLE_SERVER_CLIENT_ID=...`.
class AuthService {
  AuthService._();
  static final instance = AuthService._();

  static const _serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  Future<void>? _init;

  Future<void> _ensureInitialized() => _init ??= GoogleSignIn.instance.initialize(
        serverClientId: _serverClientId.isEmpty ? null : _serverClientId,
      );

  /// Returns the signed-in user, or `null` if the user dismissed the chooser.
  /// Throws a readable [Exception] for any real failure.
  Future<User?> signInWithGoogle() async {
    try {
      await _ensureInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw Exception('Google did not return an ID token. Check the Firebase '
            'SHA-1 setup and re-download google-services.json.');
      }
      final cred = await FirebaseAuth.instance
          .signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      final user = cred.user;
      // A first-time Google sign-in creates an account: UiTM addresses only.
      if (user != null &&
          cred.additionalUserInfo?.isNewUser == true &&
          !isUitmEmail(user.email ?? '')) {
        await user.delete();
        await signOut();
        throw Exception(uitmEmailMessage);
      }
      if (user != null) await _ensureUserDoc(user);
      return user;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw Exception('Google sign-in failed (${e.code.name}). '
          '${e.description ?? 'Make sure Google sign-in is enabled in Firebase and the SHA-1 is registered.'}');
    } on FirebaseAuthException catch (e) {
      throw Exception(e.message ?? e.code);
    }
  }

  /// First Google login -> create the same `users/{uid}` profile that
  /// email registration creates, so Profile / Home work identically.
  Future<void> _ensureUserDoc(User user) async {
    try {
      final existing = await FirestoreService.instance.getUserDoc(user.uid);
      if (existing == null) {
        await FirestoreService.instance
            .createUserDoc(user, user.displayName ?? 'User', '');
      }
    } catch (_) {
      // Login still succeeds; profile screen falls back to Auth data.
    }
  }

  Future<void> signOut() async {
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await FirebaseAuth.instance.signOut();
  }
}
