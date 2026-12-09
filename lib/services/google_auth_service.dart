 import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_service.dart';

class GoogleAuthResult {
  final bool success;
  final String? email;
  final String? displayName;
  final String? idToken;
  final String? errorMessage;
  final bool isDomainAuthorized;

  const GoogleAuthResult({
    required this.success,
    this.email,
    this.displayName,
    this.idToken,
    this.errorMessage,
    this.isDomainAuthorized = false,
  });

  factory GoogleAuthResult.cancelled() => const GoogleAuthResult(
        success: false,
        errorMessage: 'Sign in was cancelled',
      );

  factory GoogleAuthResult.failure(String message) => GoogleAuthResult(
        success: false,
        errorMessage: message,
      );

  factory GoogleAuthResult.success({
    required String email,
    required String displayName,
    String? idToken,
    required bool isAuthorized,
  }) =>
      GoogleAuthResult(
        success: true,
        email: email,
        displayName: displayName,
        idToken: idToken,
        isDomainAuthorized: isAuthorized,
      );
}

class GoogleAuthService {
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>[
      'email',
      'profile',
    ],
  );

  /// Performs Google Sign-In.
  /// On mobile, this invokes the native Android/iOS Google Account Chooser
  /// showing the actual Google accounts configured on the user's mobile device.
  /// If native sign in cannot proceed or fails, it falls back to Supabase OAuth web flow.
  static Future<GoogleAuthResult> signIn({Function(User user)? onUserAuthenticated}) async {
    try {
      // Sign out first to ensure the account chooser is always displayed
      try {
        await _googleSignIn.signOut();
      } catch (_) {}

      final GoogleSignInAccount? account = await _googleSignIn.signIn();

      if (account == null) {
        // User dismissed the account picker
        return GoogleAuthResult.cancelled();
      }

      final String email = account.email;
      final String displayName = account.displayName ?? email.split('@').first;
      final bool isAuthorized = await SupabaseConfig.isAuthorizedSrmDomainAsync(email);

      // Attempt to get authentication tokens
      String? idToken;
      try {
        final GoogleSignInAuthentication auth = await account.authentication;
        idToken = auth.idToken;

        // If authorized and we have Supabase client, attempt to sync session
        if (isAuthorized && idToken != null) {
          final client = SupabaseService.client;
          if (client != null) {
            try {
              await client.auth.signInWithIdToken(
                provider: OAuthProvider.google,
                idToken: idToken,
                accessToken: auth.accessToken,
              );
            } catch (supaErr) {
              debugPrint('Supabase ID Token sync note: $supaErr');
            }
          }
        }
      } catch (authErr) {
        debugPrint('Google authentication token fetch note: $authErr');
      }

      return GoogleAuthResult.success(
        email: email,
        displayName: displayName,
        idToken: idToken,
        isAuthorized: isAuthorized,
      );
    } catch (e) {
      debugPrint('Native Google Sign-In error: $e');

      // Fallback: If native account picker fails (e.g., missing SHA-1 on dev device),
      // launch the Supabase OAuth Google web flow with loopback listener on localhost:3000.
      try {
        final oauthSuccess = await SupabaseService.signInWithGoogle(
          onUserAuthenticated: onUserAuthenticated,
        );
        if (oauthSuccess) {
          return const GoogleAuthResult(
            success: true,
            isDomainAuthorized: true,
          );
        }
      } catch (fallbackErr) {
        debugPrint('Fallback OAuth error: $fallbackErr');
      }

      return GoogleAuthResult.failure(e.toString());
    }
  }

  static Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await SupabaseService.signOut();
  }
}
