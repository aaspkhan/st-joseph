  import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/od_models.dart';
import 'screens/hod_panel.dart';
import 'screens/mentor_panel.dart';
import 'screens/student_panel.dart';
import 'services/od_repository.dart';
import 'services/supabase_service.dart';
import 'theme/app_theme.dart';

import 'screens/srm_login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Flutter uncaught error: ${details.exception}');
  };
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  try {
    await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      publishableKey: SupabaseConfig.supabaseAnonKey,
    );
  } catch (e) {
    debugPrint('Supabase initialization note: $e');
  }

  // Restore saved session & user profile instantly from SharedPreferences
  bool initialLoggedIn = false;
  UserRole initialRole = UserRole.student;
  UserProfile? initialProfile;

  try {
    final prefs = await SharedPreferences.getInstance();
    final cachedLoggedIn = prefs.getBool(OdRepository.kPrefsLoggedIn) ?? false;
    final cachedProfileStr = prefs.getString(OdRepository.kPrefsUserProfile);
    final client = SupabaseService.client;
    final currentSession = client?.auth.currentSession;

    // Check if user has an active Supabase session or locally cached logged-in state
    if (cachedLoggedIn || (currentSession != null && currentSession.user.email != null)) {
      initialLoggedIn = true;
      if (cachedProfileStr != null && cachedProfileStr.isNotEmpty) {
        try {
          final map = jsonDecode(cachedProfileStr) as Map<String, dynamic>;
          initialProfile = UserProfile.fromJson(map);
          initialRole = initialProfile.role;
        } catch (e) {
          debugPrint('Error decoding cached profile in main: $e');
        }
      }

      if (initialProfile == null && currentSession?.user.email != null) {
        initialRole = SupabaseConfig.determineRoleFromEmail(currentSession!.user.email!);
      }
    }
  } catch (e) {
    debugPrint('Error restoring cached auth session: $e');
  }

  runApp(OdSyncApp(
    initialLoggedIn: initialLoggedIn,
    initialRole: initialRole,
    initialProfile: initialProfile,
  ));
}

class OdSyncApp extends StatefulWidget {
  final bool initialLoggedIn;
  final UserRole initialRole;
  final UserProfile? initialProfile;

  const OdSyncApp({
    super.key,
    this.initialLoggedIn = false,
    this.initialRole = UserRole.student,
    this.initialProfile,
  });

  @override
  State<OdSyncApp> createState() => _OdSyncAppState();
}

class _OdSyncAppState extends State<OdSyncApp> {
  late final OdRepository _repository;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _repository = OdRepository(
      initialLoggedIn: widget.initialLoggedIn,
      initialRole: widget.initialRole,
      initialProfile: widget.initialProfile,
    );
    _setupSupabaseAuthListener();
  }

  void _setupSupabaseAuthListener() {
    try {
      final client = SupabaseService.client;
      if (client != null) {
        final currentSession = client.auth.currentSession;
        if (currentSession != null && currentSession.user.email != null) {
          _handleSupabaseUser(currentSession.user);
        }

        _authSubscription = client.auth.onAuthStateChange.listen((data) {
          final session = data.session;
          if (session != null && session.user.email != null) {
            _handleSupabaseUser(session.user);
          } else if (data.event == AuthChangeEvent.signedOut) {
            _repository.logout(notifySupabase: false);
          }
        });
      }
    } catch (e) {
      debugPrint('Supabase auth state listener error: $e');
    }
  }

  String? _inFlightAuthEmail;

  void _handleSupabaseUser(User user) async {
    final email = (user.email ?? '').trim();
    if (email.isEmpty) return;
    if (_inFlightAuthEmail == email.toLowerCase()) return;
    _inFlightAuthEmail = email.toLowerCase();
    try {
      await _repository.fetchMentorsFromSupabase();
      final isAuthorized = await SupabaseConfig.isAuthorizedSrmDomainAsync(email);
      if (!isAuthorized) {
        debugPrint('Access denied: Non-SRM domain for $email');
        await SupabaseService.signOut();
        return;
      }
      final meta = user.userMetadata ?? {};
      final fullName = (meta['full_name'] as String?) ??
          (meta['name'] as String?) ??
          email.split('@').first;
      await _repository.loginWithSupabase(
        email: email,
        fullName: fullName,
      );
    } finally {
      _inFlightAuthEmail = null;
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CSE OD',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: ListenableBuilder(
        listenable: _repository,
        builder: (context, _) {
          if (!_repository.isLoggedIn) {
            return SrmLoginScreen(repository: _repository);
          }
          return OdRootScreen(repository: _repository);
        },
      ),
    );
  }
}

class OdRootScreen extends StatelessWidget {
  final OdRepository repository;

  const OdRootScreen({
    super.key,
    required this.repository,
  });

  @override
  Widget build(BuildContext context) {
    final activeRole = repository.currentRole;

    Widget bodyWidget;
    switch (activeRole) {
      case UserRole.student:
        bodyWidget = StudentPanel(repository: repository);
        break;
      case UserRole.mentor:
        bodyWidget = MentorPanel(repository: repository);
        break;
      case UserRole.hod:
        bodyWidget = HodPanel(repository: repository);
        break;
    }

    return Scaffold(
      body: SafeArea(
        child: bodyWidget,
      ),
    );
  }
}
