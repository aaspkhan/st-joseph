import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/od_models.dart';
import '../models/srm_directory.dart';
import '../utils/image_compressor.dart';

class SupabaseConfig {
  static const String projectId = 'xjhlrnekqugnofvhuwkt';
  static const String supabaseUrl = 'https://xjhlrnekqugnofvhuwkt.supabase.co';
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhqaGxybmVrcXVnbm9mdmh1d2t0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTAzOTk0MjYsImV4cCI6MjEwNTk3NTQyNn0._LEvSalXOhgbEGhPi_-fUU7JnkMOUCyrRiWyouGqGIk';

  static const String authorizedDomain = 'srmist.edu.in';

  /// Validates whether the given email is accepted:
  /// - HOD: blackff131h@gmail.com, skanagasubaraja@gmail.com
  /// - Mentors: Any registered mentor in SrmDirectory or mentors table
  /// - Students:
  ///     1. Dedicated format: `ra<register_number>ist@gmail.com` (e.g., ra2511003050157ist@gmail.com)
  ///     2. Or official SRM university domain (@srmist.edu.in)
  /// All other personal/random @gmail.com addresses are strictly blocked.
  static bool isAuthorizedSrmDomain(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty || !trimmed.contains('@')) return false;
    final lower = trimmed.toLowerCase();

    // 1. HOD access
    if (lower == 'blackff131h@gmail.com' || lower == 'skanagasubaraja@gmail.com') {
      return true;
    }

    // 2. Mentors / Faculty counselors
    if (SrmDirectory.isMentorEmail(lower)) {
      return true;
    }

    // 3. Official SRM domain (@srmist.edu.in)
    if (lower.endsWith('@srmist.edu.in')) {
      return true;
    }

    // 4. Student dedicated format: ra<digits>ist@gmail.com
    // e.g. ra2511003050157ist@gmail.com
    final studentPattern = RegExp(r'^ra[0-9]+ist@gmail\.com$', caseSensitive: false);
    if (studentPattern.hasMatch(lower)) {
      return true;
    }

    // Block all other personal emails
    return false;
  }

  /// Async domain/access check that also verifies live against the Supabase `mentors`
  /// table so faculty mentors using any email (e.g. Gmail) are always recognized.
  static Future<bool> isAuthorizedSrmDomainAsync(String email) async {
    if (isAuthorizedSrmDomain(email)) return true;

    final lower = email.trim().toLowerCase();
    if (lower.isEmpty || !lower.contains('@')) return false;

    final client = SupabaseService.client;
    if (client == null) return false;

    try {
      final List<dynamic> rows = await client
          .from('mentors')
          .select('id')
          .ilike('email', lower)
          .limit(1)
          .timeout(const Duration(seconds: 4));
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Extracts the SRM Register Number if the email is in `ra<reg_number>ist@gmail.com` format
  static String? extractRegisterNumberFromEmail(String email) {
    final lower = email.trim().toLowerCase();
    final match = RegExp(r'^ra([0-9]+)ist@gmail\.com$').firstMatch(lower);
    if (match != null && match.groupCount >= 1) {
      return 'RA${match.group(1)}';
    }
    final matchSrm = RegExp(r'^ra([0-9]+)@srmist\.edu\.in$').firstMatch(lower);
    if (matchSrm != null && matchSrm.groupCount >= 1) {
      return 'RA${matchSrm.group(1)}';
    }
    return null;
  }

  /// Determines user role strictly based on authorized email:
  /// - HOD Access: ONLY blackff131h@gmail.com
  /// - Mentor Access: ONLY emails in the Supabase mentors table / directory
  /// - Student Access: All other emails
  static UserRole determineRoleFromEmail(String email) {
    final lower = email.trim().toLowerCase();
    if (lower == 'blackff131h@gmail.com' || lower == 'skanagasubaraja@gmail.com') {
      return UserRole.hod;
    } else if (SrmDirectory.isMentorEmail(lower)) {
      return UserRole.mentor;
    }
    return UserRole.student;
  }
}

class SupabaseService {
  static SupabaseClient? get client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static bool get isInitialized {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  static HttpServer? _loopbackServer;

  /// Starts a temporary local loopback server on localhost:3000 to catch
  /// Supabase OAuth redirects when Supabase defaults to http://localhost:3000
  static Future<void> startLoopbackListener(Function(User user) onUserAuthenticated) async {
    if (kIsWeb) return;
    try {
      await stopLoopbackListener();
      _loopbackServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 3000);
      debugPrint('Supabase loopback server listening on http://localhost:3000');

      _loopbackServer?.listen((HttpRequest request) async {
        final uri = request.uri;
        final code = uri.queryParameters['code'];

        if (code != null && code.isNotEmpty) {
          try {
            final client = SupabaseService.client;
            if (client != null) {
              final authResponse = await client.auth.exchangeCodeForSession(code);
              final user = authResponse.session.user;
              onUserAuthenticated(user);
            }
          } catch (e) {
            debugPrint('Error exchanging auth code: $e');
          }
        }

        // Return clean success HTML so Chrome shows success and returns to app
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.html
          ..write('''<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>Login Success</title>
  <meta http-equiv="refresh" content="0; url=io.supabase.od://login-callback/">
</head>
<body style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; text-align: center; padding: 40px; background-color: #F8FAFC;">
  <div style="max-width: 360px; margin: 0 auto; background: white; padding: 24px; border-radius: 16px; box-shadow: 0 4px 12px rgba(0,0,0,0.08);">
    <h2 style="color: #1565C0; margin-bottom: 8px;">✓ Signed in successfully!</h2>
    <p style="color: #475569; font-size: 14px;">Returning to CSE OD-Sync...</p>
    <a href="io.supabase.od://login-callback/" style="display: inline-block; margin-top: 16px; padding: 12px 24px; background-color: #1565C0; color: white; text-decoration: none; border-radius: 8px; font-weight: bold; font-size: 15px;">Open OD-Sync App</a>
  </div>
  <script>
    setTimeout(function() {
      window.location.href = "io.supabase.od://login-callback/";
    }, 150);
  </script>
</body>
</html>''');
        await request.response.close();

        Future.delayed(const Duration(seconds: 3), () {
          stopLoopbackListener();
        });
      });
    } catch (e) {
      debugPrint('Could not bind loopback server on localhost:3000: $e');
    }
  }

  static Future<void> stopLoopbackListener() async {
    try {
      await _loopbackServer?.close(force: true);
      _loopbackServer = null;
    } catch (_) {}
  }

  /// Signs in using Supabase Google OAuth provider (for web / native).
  /// Forces Google Account Chooser ('prompt': 'select_account') so students can
  /// see and select all Google accounts registered on their phone or browser.
  static Future<bool> signInWithGoogle({Function(User user)? onUserAuthenticated}) async {
    final client = SupabaseService.client;
    if (client == null) return false;
    try {
      if (onUserAuthenticated != null) {
        await startLoopbackListener(onUserAuthenticated);
      }
      return await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : 'io.supabase.od://login-callback/',
        authScreenLaunchMode: LaunchMode.externalApplication,
        queryParams: {
          'prompt': 'select_account',
        },
      );
    } catch (e) {
      debugPrint('Supabase Google OAuth error: $e');
      return false;
    }
  }

  /// Signs out current session
  static Future<void> signOut() async {
    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (e) {
        debugPrint('Supabase signOut error: $e');
      }
    }
  }

  /// Uploads supporting proof document bytes directly to Supabase Storage bucket 'od-proofs'
  /// and returns the public download/view URL.
  static Future<String?> uploadProofDocument({
    required String fileName,
    required Uint8List bytes,
    required String rollNumber,
  }) async {
    final client = SupabaseService.client;
    if (client == null) {
      debugPrint('Supabase client not initialized for storage upload');
      return null;
    }

    try {
      var uploadBytes = bytes;
      var uploadName = fileName;

      // Aggressively compress images client-side before uploading (typically 80-95% space reduction)
      if (ImageCompressor.isImageFile(uploadName)) {
        uploadBytes = await ImageCompressor.compressImageBytes(
          uploadBytes,
          maxWidth: 1080,
          quality: 75,
        );
        uploadName = ImageCompressor.ensureJpegExtension(uploadName);
      }

      final ext = uploadName.contains('.') ? uploadName.split('.').last.toLowerCase() : 'pdf';
      final mimeType = switch (ext) {
        'pdf' => 'application/pdf',
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => 'application/octet-stream',
      };

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final sanitizedBase = uploadName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath = 'proofs/${rollNumber}_${timestamp}_$sanitizedBase';

      // Upload binary to Supabase Storage bucket 'od-proofs' with timeout (increased to 30s for concurrent traffic)
      await client.storage
          .from('od-proofs')
          .uploadBinary(
            storagePath,
            uploadBytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              upsert: true,
            ),
          )
          .timeout(const Duration(seconds: 30));

      final publicUrl = client.storage.from('od-proofs').getPublicUrl(storagePath);
      debugPrint('Proof successfully uploaded to Supabase Storage: $publicUrl');
      return publicUrl;
    } catch (e) {
      debugPrint('Supabase Storage upload warning/error: $e');
      return null;
    }
  }
}
