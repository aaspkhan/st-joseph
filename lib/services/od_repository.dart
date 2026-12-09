import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/od_models.dart';
import '../models/srm_directory.dart';
import 'od_security_service.dart';
import 'supabase_service.dart';

/// OdRepository manages the reactive state of the OD application.
/// Integrated with Supabase backend and enforces institutional academic hierarchy.
class OdRepository extends ChangeNotifier {
  static const String kPrefsUserProfile = 'cached_user_profile';
  static const String kPrefsLoggedIn = 'cached_is_logged_in';
  static const String kPrefsRole = 'cached_user_role';

  static String getStudentProfileKey(String email) =>
      '${kPrefsUserProfile}_${email.trim().toLowerCase()}';

  UserRole _currentRole = UserRole.student;
  UserRole get currentRole => _currentRole;

  bool _isLoggedIn;
  bool get isLoggedIn => _isLoggedIn;

  UserProfile? _customProfile;

  Future<void> _persistProfileLocally(UserProfile profile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(profile.toJson());
      await prefs.setString(kPrefsUserProfile, jsonStr);
      await prefs.setString(kPrefsRole, profile.role.name);
      await prefs.setBool(kPrefsLoggedIn, true);
      if (profile.role == UserRole.student && profile.rollNumber.isNotEmpty) {
        await prefs.setString(getStudentProfileKey(profile.email), jsonStr);
      }
    } catch (e) {
      debugPrint('Error saving profile to SharedPreferences: $e');
    }
  }

  Future<UserProfile?> _loadCachedStudentProfileForEmail(String email) async {
    final lower = email.trim().toLowerCase();
    // 1. Check in-memory custom profile
    if (_customProfile != null &&
        _customProfile!.email.trim().toLowerCase() == lower &&
        _customProfile!.rollNumber.isNotEmpty) {
      return _customProfile;
    }
    // 2. Check in-memory registered students cache
    for (final mentee in _registeredStudents.values) {
      if (mentee.email.trim().toLowerCase() == lower && mentee.rollNumber.isNotEmpty) {
        final yr = mentee.year > 0 ? mentee.year : 2;
        final sec = mentee.section.isNotEmpty ? mentee.section : 'A';
        final batch = mentee.batchNumber > 0 ? mentee.batchNumber : 1;
        final mentor = SrmDirectory.getMentorFor(year: yr, section: sec, batchNumber: batch);
        final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
        return UserProfile(
          id: mentee.id,
          name: mentee.name,
          email: mentee.email,
          role: UserRole.student,
          rollNumber: mentee.rollNumber,
          department: 'Computer Science & Engineering',
          year: yr,
          semester: yr == 2 ? 3 : (yr * 2) - 1,
          section: sec,
          batchNumber: batch,
          yearSection: '$yearRoman Year - CSE $sec',
          mentorName: mentor.name,
          mentorId: mentor.id,
          mentorEmail: mentor.email,
          attendancePercentage: mentee.attendance,
          avatarInitials: mentee.name.isNotEmpty ? mentee.name[0].toUpperCase() : 'ST',
        );
      }
    }
    // 3. Check SharedPreferences per-email key or generic cached user profile
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = getStudentProfileKey(lower);
      final raw = prefs.getString(key) ?? prefs.getString(kPrefsUserProfile);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final profile = UserProfile.fromJson(map);
        if (profile.email.trim().toLowerCase() == lower && profile.rollNumber.isNotEmpty) {
          return profile;
        }
      }
    } catch (e) {
      debugPrint('Error loading cached student profile: $e');
    }
    return null;
  }

  Future<void> _clearLocalCache() async {
    try {
      _odSubscription?.unsubscribe();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kPrefsUserProfile);
      await prefs.remove(kPrefsRole);
      await prefs.setBool(kPrefsLoggedIn, false);
      _requests.clear();
    } catch (e) {
      debugPrint('Error clearing cache on logout: $e');
    }
  }

  void login({UserRole role = UserRole.student, String? netId}) {
    _customProfile = null;
    _currentRole = role;
    _isLoggedIn = true;
    fetchOdRequestsFromSupabase();
    _setupRealtimeSubscription();
    notifyListeners();
  }

  bool _isProfileSyncing = false;
  bool get isProfileSyncing => _isProfileSyncing;

  Future<void> loginWithSupabase({
    required String email,
    required String fullName,
    UserRole? overrideRole,
  }) async {
    final cleanEmail = email.trim();
    final lowerEmail = cleanEmail.toLowerCase();
    final cleanName = fullName.trim();

    // Guard: If user's academic profile is already active/loaded with this email and has a confirmed rollNumber,
    // preserve it immediately and sync silently in the background — UNLESS they were promoted to mentor/HOD.
    if (_customProfile != null &&
        _customProfile!.email.toLowerCase() == lowerEmail &&
        _customProfile!.rollNumber.isNotEmpty) {
      await fetchMentorsFromSupabase();
      final isNowHod = lowerEmail == 'blackff131h@gmail.com' || lowerEmail == 'skanagasubaraja@gmail.com';
      final isNowMentor = SrmDirectory.isMentorEmail(lowerEmail);
      final roleChangedToStaff =
          (_customProfile!.role == UserRole.student && (isNowHod || isNowMentor)) ||
              (_customProfile!.role == UserRole.mentor && isNowHod);
      if (!roleChangedToStaff) {
        debugPrint('User $lowerEmail is already active with rollNumber ${_customProfile!.rollNumber}');
        _isLoggedIn = true;
        _currentRole = _customProfile!.role;
        _persistProfileLocally(_customProfile!);
        notifyListeners();
        unawaited(_backgroundSyncProfile(cleanEmail, cleanName, _currentRole));
        return;
      }
    }

    // Sync mentors table from Supabase so directory is dynamically updated
    await fetchMentorsFromSupabase();

    // Strict Role Enforcement:
    // 1. HOD: ONLY blackff131h@gmail.com
    // 2. Mentor: ONLY emails in the mentors table / SrmDirectory
    // 3. Student: All other emails
    UserRole role;
    if (lowerEmail == 'blackff131h@gmail.com' || lowerEmail == 'skanagasubaraja@gmail.com') {
      role = UserRole.hod;
    } else if (SrmDirectory.isMentorEmail(lowerEmail)) {
      role = UserRole.mentor;
    } else {
      role = UserRole.student;
    }
    _currentRole = role;

    final initials = cleanName.split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(2).join();

    if (role == UserRole.student) {
      _isProfileSyncing = true;

      // 1. Check if user is a dynamically registered mentor in Supabase mentors table
      final isDynamicMentor = await _checkDynamicMentorInSupabase(cleanEmail, cleanName);
      if (isDynamicMentor) {
        _isProfileSyncing = false;
        _isLoggedIn = true;
        if (_customProfile != null) {
          _persistProfileLocally(_customProfile!);
        }
        await fetchOdRequestsFromSupabase();
        _setupRealtimeSubscription();
        notifyListeners();
        return;
      }

      // Check if student already confirmed profile locally or in persistent device cache
      final localProfile = await _loadCachedStudentProfileForEmail(cleanEmail);

      // 2. Query Supabase for existing student profile BEFORE displaying StudentPanel
      final studentData = await _fetchStudentProfileFromSupabase(cleanEmail);

      if (studentData != null) {
        final reg = (studentData['register_number'] ??
                studentData['roll_number'] ??
                studentData['reg_number'] ??
                studentData['reg_no'])
            ?.toString()
            .trim()
            .toUpperCase() ?? '';

        if (reg.isNotEmpty) {
          final yr = (studentData['year'] as num?)?.toInt() ?? 2;
          final sem = (studentData['semester'] as num?)?.toInt() ?? (yr == 2 ? 3 : (yr * 2) - 1);
          final sec = studentData['section']?.toString().trim().toUpperCase() ?? 'A';
          final batch = (studentData['batch_number'] as num?)?.toInt() ??
              (studentData['batch'] as num?)?.toInt() ??
              1;
          final savedName = (studentData['full_name'] as String?)?.trim() ??
              (studentData['name'] as String?)?.trim() ??
              '';
          final effectiveName = savedName.isNotEmpty ? savedName : (cleanName.isNotEmpty ? cleanName : 'Student User');
          final effectiveInitials = effectiveName.split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(2).join();

          final mentor = SrmDirectory.getMentorFor(year: yr, section: sec, batchNumber: batch);
          final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
          final yearSec = '$yearRoman Year - CSE $sec';

          _customProfile = UserProfile(
            id: studentData['id']?.toString() ?? 'usr_${lowerEmail.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}',
            name: effectiveName,
            email: cleanEmail,
            role: UserRole.student,
            rollNumber: reg,
            department: studentData['department']?.toString() ?? 'Computer Science & Engineering',
            year: yr,
            semester: sem,
            section: sec,
            batchNumber: batch,
            yearSection: yearSec,
            mentorName: mentor.name,
            mentorId: mentor.id,
            mentorEmail: mentor.email,
            attendancePercentage: (studentData['attendance'] as num?)?.toDouble() ?? 100.0,
            avatarInitials: effectiveInitials.isNotEmpty ? effectiveInitials : (initials.isNotEmpty ? initials : 'ST'),
          );
          debugPrint('Restored existing student profile from Supabase for $cleanEmail: $reg ($sec Batch $batch)');
        } else if (localProfile != null && localProfile.rollNumber.isNotEmpty) {
          _customProfile = localProfile;
          debugPrint('Restored confirmed student profile from local storage for $cleanEmail: ${localProfile.rollNumber}');
          unawaited(_syncExistingLocalProfileToSupabase(localProfile));
        } else {
          _setBlankStudentProfile(cleanEmail, cleanName, initials);
        }
      } else if (localProfile != null && localProfile.rollNumber.isNotEmpty) {
        _customProfile = localProfile;
        debugPrint('Restored confirmed student profile from local cache for $cleanEmail: ${localProfile.rollNumber}');
        unawaited(_syncExistingLocalProfileToSupabase(localProfile));
      } else {
        _setBlankStudentProfile(cleanEmail, cleanName, initials);
      }

      _isProfileSyncing = false;
    } else if (role == UserRole.mentor) {
      final mentor = SrmDirectory.findMentorByEmail(cleanEmail) ??
          SrmDirectory.getMentorFor(year: 2, section: 'C', batchNumber: 1);

      String cabin = mentor.cabin;
      String mentorId = mentor.id;
      String mentorName = mentor.name.isNotEmpty ? mentor.name : (cleanName.isNotEmpty ? cleanName : 'Faculty Mentor');
      String section = mentor.section;
      int batchNumber = mentor.batchNumber;
      int year = mentor.year > 0 ? mentor.year : 2;
      int semester = (year * 2) - 1;
      String dept = mentor.department.isNotEmpty ? mentor.department : 'Computer Science & Engineering';

      try {
        final client = SupabaseService.client;
        if (client != null) {
          final res = await client
              .from('mentors')
              .select()
              .ilike('email', cleanEmail)
              .limit(1)
              .maybeSingle();
          if (res != null) {
            final dynamicCabin = (res['cabin'] ?? res['office_cabin'] ?? res['cabin_number'] ?? res['room'])?.toString().trim();
            if (dynamicCabin != null && dynamicCabin.isNotEmpty) {
              cabin = dynamicCabin;
            }

            if (res['id'] != null && res['id'].toString().trim().isNotEmpty) {
              mentorId = res['id'].toString().trim();
            }

            if (res['name'] != null && res['name'].toString().trim().isNotEmpty) {
              mentorName = res['name'].toString().trim();
            }

            if (res['section'] != null && res['section'].toString().trim().isNotEmpty) {
              section = res['section'].toString().trim().toUpperCase();
            }

            if (res['batch_number'] != null) {
              batchNumber = (res['batch_number'] as num).toInt();
            }

            if (res['year'] != null) {
              year = (res['year'] as num).toInt();
              semester = (res['semester'] as num?)?.toInt() ?? ((year * 2) - 1);
            } else if (res['semester'] != null) {
              semester = (res['semester'] as num).toInt();
            }

            if (res['department'] != null && res['department'].toString().trim().isNotEmpty) {
              dept = res['department'].toString().trim();
            }
          }
        }
      } catch (e) {
        debugPrint('Error fetching mentor details from Supabase: $e');
      }

      final yearRoman = year == 1 ? 'I' : year == 2 ? 'II' : year == 3 ? 'III' : 'IV';
      _customProfile = UserProfile(
        id: mentorId,
        name: mentorName,
        email: cleanEmail,
        role: role,
        rollNumber: mentorId,
        department: dept,
        year: year,
        semester: semester,
        section: section,
        batchNumber: batchNumber,
        yearSection: 'Batch Counselor ($yearRoman CSE-$section Batch $batchNumber)',
        mentorName: mentorName,
        mentorId: mentorId,
        mentorEmail: cleanEmail,
        cabin: cabin,
        attendancePercentage: 100.0,
        avatarInitials: initials.isNotEmpty ? initials : 'FM',
      );
    } else {
      // HOD Official Profile
      _customProfile = UserProfile(
        id: 'usr_hod_01',
        name: 'Dr.S.Kanaga Suba Raja',
        email: cleanEmail,
        role: role,
        rollNumber: 'FET47',
        department: 'Computer Science & Engineering',
        yearSection: 'Head of Department - CSE',
        mentorName: '',
        mentorId: '',
        cabin: 'IST322 (HOD Chamber)',
        attendancePercentage: 100.0,
        avatarInitials: 'SK',
      );
    }

    _isLoggedIn = true;
    if (_customProfile != null) {
      _persistProfileLocally(_customProfile!);
    }
    await fetchOdRequestsFromSupabase();
    _setupRealtimeSubscription();
    notifyListeners();
  }

  /// Silently background-syncs latest profile and mentors without disrupting user view
  Future<void> _backgroundSyncProfile(String cleanEmail, String cleanName, UserRole role) async {
    try {
      await fetchMentorsFromSupabase();
      await fetchOdRequestsFromSupabase();

      if (role == UserRole.student) {
        final studentData = await _fetchStudentProfileFromSupabase(cleanEmail);
        if (studentData != null) {
          final reg = (studentData['register_number'] ??
                  studentData['roll_number'] ??
                  studentData['reg_number'] ??
                  studentData['reg_no'])
              ?.toString()
              .trim()
              .toUpperCase() ?? '';

          if (reg.isNotEmpty) {
            final yr = (studentData['year'] as num?)?.toInt() ?? _customProfile?.year ?? 2;
            final sem = (studentData['semester'] as num?)?.toInt() ?? (yr == 2 ? 3 : (yr * 2) - 1);
            final sec = studentData['section']?.toString().trim().toUpperCase() ?? _customProfile?.section ?? 'A';
            final batch = (studentData['batch_number'] as num?)?.toInt() ??
                (studentData['batch'] as num?)?.toInt() ??
                _customProfile?.batchNumber ?? 1;
            final savedName = (studentData['full_name'] as String?)?.trim() ??
                (studentData['name'] as String?)?.trim() ?? '';
            final effectiveName = savedName.isNotEmpty ? savedName : (cleanName.isNotEmpty ? cleanName : 'Student User');
            final effectiveInitials = effectiveName.split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(2).join();
            final mentor = SrmDirectory.getMentorFor(year: yr, section: sec, batchNumber: batch);
            final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
            final yearSec = '$yearRoman Year - CSE $sec';

            _customProfile = (_customProfile ?? studentProfile).copyWith(
              name: effectiveName,
              rollNumber: reg,
              year: yr,
              semester: sem,
              section: sec,
              batchNumber: batch,
              yearSection: yearSec,
              mentorName: mentor.name,
              mentorId: mentor.id,
              mentorEmail: mentor.email,
              avatarInitials: effectiveInitials.isNotEmpty ? effectiveInitials : (_customProfile?.avatarInitials ?? 'ST'),
              attendancePercentage: (studentData['attendance'] as num?)?.toDouble() ?? _customProfile?.attendancePercentage ?? 100.0,
            );
            await _persistProfileLocally(_customProfile!);
            notifyListeners();
          }

        }
      } else if (role == UserRole.mentor) {
        await refreshMentorCabin(cleanEmail);
      }
    } catch (e) {
      debugPrint('Background sync profile error: $e');
    }
  }

  void _setBlankStudentProfile(String email, String fullName, String initials) {
    final autoRoll = SupabaseConfig.extractRegisterNumberFromEmail(email) ?? '';
    _customProfile = UserProfile(
      id: 'usr_${email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}',
      name: fullName.isNotEmpty ? fullName : 'Student User',
      email: email,
      role: UserRole.student,
      rollNumber: autoRoll, // Auto-filled from email if format is ra<reg>ist@gmail.com
      department: 'Computer Science & Engineering',
      year: 2,
      semester: 3,
      section: '', // Unset
      batchNumber: 0, // Unset
      yearSection: '',
      mentorName: '',
      mentorId: '',
      mentorEmail: '',
      attendancePercentage: 100.0,
      avatarInitials: initials.isNotEmpty ? initials : 'ST',
    );
  }

  /// Checks if user is registered in Supabase mentors table
  Future<bool> _checkDynamicMentorInSupabase(String email, String fullName) async {
    try {
      final client = SupabaseService.client;
      if (client == null) return false;
      final res = await client
          .from('mentors')
          .select()
          .ilike('email', email.trim().toLowerCase())
          .maybeSingle();
      if (res != null) {
        final id = (res['id'] as String?) ?? '';
        final name = (res['name'] as String?) ?? fullName;
        final dept = (res['department'] as String?) ?? 'Computer Science & Engineering';
        final sec = (res['section'] as String?)?.trim().toUpperCase() ?? 'C';
        final batch = (res['batch_number'] as num?)?.toInt() ?? 1;
        final yr = (res['year'] as num?)?.toInt() ?? 2;
        final sem = (res['semester'] as num?)?.toInt() ?? ((yr * 2) - 1);
        final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
        final dynamicCabin = (res['cabin'] ?? res['office_cabin'] ?? res['cabin_number'] ?? res['room'])?.toString().trim();
        final cabin = (dynamicCabin != null && dynamicCabin.isNotEmpty) ? dynamicCabin : 'IST';
        final effectiveMentorId = id.isNotEmpty ? id : 'mentor_${email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';
        final effectiveName = name.isNotEmpty ? name : (fullName.isNotEmpty ? fullName : 'Faculty Mentor');

        _currentRole = UserRole.mentor;
        _customProfile = UserProfile(
          id: effectiveMentorId,
          name: effectiveName,
          email: email,
          role: UserRole.mentor,
          rollNumber: effectiveMentorId,
          department: dept,
          year: yr,
          semester: sem,
          section: sec,
          batchNumber: batch,
          yearSection: 'Batch Counselor ($yearRoman CSE-$sec Batch $batch)',
          mentorName: effectiveName,
          mentorId: effectiveMentorId,
          mentorEmail: email,
          cabin: cabin,
          attendancePercentage: 100.0,
          avatarInitials: effectiveName.trim().split(' ').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase()).take(2).join(),
        );
        return true;
      }
    } catch (e) {
      debugPrint('Error verifying mentor in Supabase: $e');
    }
    return false;
  }

  /// Real-time refresh of mentor office cabin from Supabase
  Future<String> refreshMentorCabin(String email) async {
    try {
      final client = SupabaseService.client;
      if (client == null) return _customProfile?.cabin ?? 'IST';
      final res = await client
          .from('mentors')
          .select()
          .ilike('email', email.trim().toLowerCase())
          .maybeSingle();
      if (res != null) {
        final dynamicCabin = (res['cabin'] ?? res['office_cabin'] ?? res['cabin_number'] ?? res['room'])?.toString().trim();
        if (dynamicCabin != null && dynamicCabin.isNotEmpty) {
          if (_customProfile != null && _customProfile!.cabin != dynamicCabin) {
            _customProfile = _customProfile!.copyWith(cabin: dynamicCabin);
            _persistProfileLocally(_customProfile!);
            notifyListeners();
          }

          return dynamicCabin;
        }
      }
    } catch (e) {
      debugPrint('Error refreshing mentor cabin: $e');
    }
    return _customProfile?.cabin ?? 'IST';
  }

  /// Real-time sync of all faculty counselors from Supabase mentors table
  Future<void> fetchMentorsFromSupabase() async {
    try {
      final client = SupabaseService.client;
      if (client == null) return;
      final res = await client
          .from('mentors')
          .select()
          .order('section', ascending: true)
          .order('batch_number', ascending: true);
      if (res.isNotEmpty) {
        final rows = List<Map<String, dynamic>>.from(res);
        SrmDirectory.updateFromSupabase(rows);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error fetching mentors from Supabase: $e');
    }
  }

  /// Helper to fetch student profile from Supabase with case-insensitive search and fallbacks.
  /// Uses limit(1) instead of maybeSingle() to prevent PGRST116 errors if multiple records exist.
  Future<Map<String, dynamic>?> _fetchStudentProfileFromSupabase(String email) async {
    try {
      final client = SupabaseService.client;
      if (client == null) return null;

      final cleanEmail = email.trim();
      final lowerEmail = cleanEmail.toLowerCase();
      final authUid = client.auth.currentUser?.id;

      // 1. Try 'students' table with exact lowercase equality first (hits B-tree index instantly)
      try {
        final List<dynamic> res = await client
            .from('students')
            .select()
            .eq('email', lowerEmail)
            .limit(1)
            .timeout(const Duration(seconds: 4));
        if (res.isNotEmpty) {
          final row = Map<String, dynamic>.from(res.first as Map);
          _syncBlockFromStudentRow(row);
          return row;
        }
      } catch (_) {}

      // 2. Try 'students' table with case-insensitive ilike as fallback
      try {
        final List<dynamic> res = await client
            .from('students')
            .select()
            .ilike('email', cleanEmail)
            .limit(1)
            .timeout(const Duration(seconds: 4));
        if (res.isNotEmpty) {
          final row = Map<String, dynamic>.from(res.first as Map);
          _syncBlockFromStudentRow(row);
          return row;
        }
      } catch (e) {
        debugPrint('Notice querying students by ilike email: $e');
      }

      // 3. Try 'students' table by auth ID
      if (authUid != null && authUid.isNotEmpty) {
        try {
          final List<dynamic> res = await client
              .from('students')
              .select()
              .eq('id', authUid)
              .limit(1)
              .timeout(const Duration(seconds: 4));
          if (res.isNotEmpty) {
            final row = Map<String, dynamic>.from(res.first as Map);
            _syncBlockFromStudentRow(row);
            return row;
          }
        } catch (_) {}
      }

      // 4. Try fallback 'student' table (singular)
      try {
        final List<dynamic> res = await client
            .from('student')
            .select()
            .ilike('email', cleanEmail)
            .limit(1)
            .timeout(const Duration(seconds: 3));
        if (res.isNotEmpty) {
          final row = Map<String, dynamic>.from(res.first as Map);
          _syncBlockFromStudentRow(row);
          return row;
        }
      } catch (_) {}

      if (authUid != null && authUid.isNotEmpty) {
        try {
          final List<dynamic> res = await client
              .from('student')
              .select()
              .eq('id', authUid)
              .limit(1)
              .timeout(const Duration(seconds: 3));
          if (res.isNotEmpty) {
            final row = Map<String, dynamic>.from(res.first as Map);
            _syncBlockFromStudentRow(row);
            return row;
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error fetching student profile from Supabase: $e');
    }
    return null;
  }

  /// Syncs confirmed local profile to Supabase in the background
  Future<void> _syncExistingLocalProfileToSupabase(UserProfile profile) async {
    try {
      final client = SupabaseService.client;
      if (client == null || profile.rollNumber.isEmpty) return;

      final authUid = client.auth.currentUser?.id;
      final deptCode = SrmDirectory.getDepartmentCode(profile.department);
      final mentor = SrmDirectory.getMentorFor(
        year: profile.year,
        section: profile.section,
        batchNumber: profile.batchNumber,
        department: profile.department,
      );

      final record = {
        'id': authUid ?? profile.id,
        'email': profile.email.trim().toLowerCase(),
        'full_name': profile.name,
        'register_number': profile.rollNumber.trim().toUpperCase(),
        'department': deptCode,
        'year': profile.year,
        'semester': profile.semester,
        'section': profile.section,
        'batch_number': profile.batchNumber,
        'mentor_id': mentor.id,
        'mentor_email': mentor.email,
        'updated_at': DateTime.now().toIso8601String(),
      };

      try {
        await client.from('students').upsert(record, onConflict: 'email');
      } catch (_) {
        try {
          await client.from('students').upsert(record, onConflict: 'id');
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Notice in _syncExistingLocalProfileToSupabase: $e');
    }
  }

  /// Syncs existing student profile from Supabase table 'students' or 'student'
  Future<void> syncStudentProfileFromSupabase(String email) async {
    try {
      final data = await _fetchStudentProfileFromSupabase(email);
      if (data != null) {
        final reg = (data['register_number'] ??
                data['roll_number'] ??
                data['reg_number'] ??
                data['reg_no'])
            ?.toString()
            .trim()
            .toUpperCase() ?? '';

        if (reg.isNotEmpty) {
          final yr = (data['year'] as num?)?.toInt() ?? 2;
          final sem = (data['semester'] as num?)?.toInt() ?? (yr == 2 ? 3 : (yr * 2) - 1);
          final sec = data['section']?.toString().trim().toUpperCase() ?? 'A';
          final batch = (data['batch_number'] as num?)?.toInt() ??
              (data['batch'] as num?)?.toInt() ??
              1;
          final savedName = (data['full_name'] as String?)?.trim() ??
              (data['name'] as String?)?.trim() ??
              '';

          final rawDept = data['department']?.toString().trim();
          final effectiveDept = (rawDept != null && rawDept.isNotEmpty)
              ? rawDept
              : (_customProfile?.department.isNotEmpty == true
                  ? _customProfile!.department
                  : 'Computer Science & Engineering');
          final mentor = SrmDirectory.getMentorFor(
            year: yr,
            section: sec,
            batchNumber: batch,
            department: effectiveDept,
          );
          final deptCode = SrmDirectory.getDepartmentCode(effectiveDept);
          final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
          final yearSec = '$yearRoman Year - $deptCode $sec';

          if (data['is_blocked'] == true) {
            _applyMentorBlockState(
              email: email,
              rollNumber: reg,
              block: true,
              reason: data['block_reason']?.toString(),
              persistPrefs: true,
              notify: false,
            );
          } else if (data['is_blocked'] == false) {
            _applyMentorBlockState(
              email: email,
              rollNumber: reg,
              block: false,
              persistPrefs: true,
              notify: false,
            );
          }

          if (_customProfile != null && _customProfile!.role == UserRole.student) {
            _customProfile = _customProfile!.copyWith(
              name: savedName.isNotEmpty ? savedName : _customProfile!.name,
              rollNumber: reg,
              department: effectiveDept,
              year: yr,
              semester: sem,
              section: sec,
              batchNumber: batch,
              yearSection: yearSec,
              mentorId: mentor.id,
              mentorName: mentor.name,
              mentorEmail: mentor.email,
            );
            notifyListeners();
            debugPrint('Restored existing student profile from Supabase for $email: $reg ($effectiveDept $sec Batch $batch)');
          }

        }
      }
    } catch (e) {
      debugPrint('Sync student profile error: $e');
    }
  }

  /// Updates student's academic profile (Registration number, Department, Year, Section, and Batch)
  /// and automatically routes them to their corresponding Mentor, saving entire details in Supabase.
  Future<({bool success, String? error})> updateStudentAcademicProfile({
    required String fullName,
    required String email,
    required String registerNumber,
    String? department,
    required int year,
    required int semester,
    required String section,
    required int batchNumber,
  }) async {
    final effectiveDept = (department != null && department.trim().isNotEmpty)
        ? department.trim()
        : (_customProfile?.department.isNotEmpty == true
            ? _customProfile!.department
            : 'Computer Science & Engineering');

    final mentor = SrmDirectory.getMentorFor(
      year: year,
      section: section,
      batchNumber: batchNumber,
      department: effectiveDept,
    );

    final cleanReg = registerNumber.trim().toUpperCase();
    final cleanEmail = email.trim();
    final cleanName = fullName.trim();
    final yearRoman = year == 1 ? 'I' : year == 2 ? 'II' : year == 3 ? 'III' : 'IV';
    final deptCode = SrmDirectory.getDepartmentCode(effectiveDept);
    final yearSec = '$yearRoman Year - $deptCode $section';

    UserProfile updated;
    if (_customProfile != null) {
      updated = _customProfile!.copyWith(
        name: cleanName.isNotEmpty ? cleanName : _customProfile!.name,
        email: cleanEmail.isNotEmpty ? cleanEmail : _customProfile!.email,
        rollNumber: cleanReg,
        department: effectiveDept,
        year: year,
        semester: semester,
        section: section,
        batchNumber: batchNumber,
        yearSection: yearSec,
        mentorId: mentor.id,
        mentorName: mentor.name,
        mentorEmail: mentor.email,
      );
    } else {
      updated = studentProfile.copyWith(
        name: cleanName.isNotEmpty ? cleanName : 'Student User',
        email: cleanEmail.isNotEmpty ? cleanEmail : 'student@srmist.edu.in',
        rollNumber: cleanReg,
        department: effectiveDept,
        year: year,
        semester: semester,
        section: section,
        batchNumber: batchNumber,
        yearSection: yearSec,
        mentorId: mentor.id,
        mentorName: mentor.name,
        mentorEmail: mentor.email,
      );
    }
    _customProfile = updated;
    _persistProfileLocally(updated);

    final menteeRecord = MenteeRecord(
      id: updated.id,
      name: updated.name,
      rollNumber: updated.rollNumber,
      email: updated.email,
      year: year,
      section: updated.yearSection,
      batchNumber: batchNumber,
      mentorId: mentor.id,
      mentorName: mentor.name,
      mentorEmail: mentor.email,
      attendance: updated.attendancePercentage,
    );
    _registeredStudents[cleanReg.toUpperCase()] = menteeRecord;

    notifyListeners();

    // Persist full student details to Supabase in students table
    try {
      final client = SupabaseService.client;
      if (client != null) {
        final authUid = client.auth.currentUser?.id;
        final studentRecord = {
          'id': authUid ?? updated.id,
          'email': cleanEmail.toLowerCase(),
          'full_name': updated.name,
          'register_number': cleanReg,
          'department': deptCode,
          'year': year,
          'semester': semester,
          'section': section,
          'batch_number': batchNumber,
          'mentor_id': mentor.id,
          'mentor_email': mentor.email,
          'updated_at': DateTime.now().toIso8601String(),
        };

        try {
          await client.from('students').upsert(
            studentRecord,
            onConflict: 'email',
          );
          debugPrint('Successfully saved student record to Supabase (students)');
        } catch (e1) {
          debugPrint('Notice on students table (onConflict: email): $e1. Trying onConflict: id...');
          try {
            await client.from('students').upsert(
              studentRecord,
              onConflict: 'id',
            );
          } catch (e2) {
            debugPrint('Notice on students table (onConflict: id): $e2. Trying update/insert...');
            try {
              final updatedRows = await client
                  .from('students')
                  .update(studentRecord)
                  .ilike('email', cleanEmail.toLowerCase())
                  .select();
              if (updatedRows.isEmpty) {
                try {
                  await client.from('students').insert(studentRecord);
                } catch (eIns) {
                  // If foreign key failed on mentor_id or constraint failed
                  final fallbackRec = Map<String, dynamic>.from(studentRecord);
                  fallbackRec.remove('mentor_id');
                  fallbackRec['department'] = 'CSE';
                  await client.from('students').insert(fallbackRec);
                }
              }
            } catch (e3) {
              debugPrint('Failed to save to Supabase students table: $e3');
              try {
                await client.from('student').upsert(studentRecord);
              } catch (_) {}
            }
          }
        }

        // Also update Supabase auth metadata so student info is linked to current auth session
        try {
          if (client.auth.currentUser != null) {
            await client.auth.updateUser(
              UserAttributes(
                data: {
                  'full_name': updated.name,
                  'register_number': cleanReg,
                  'section': section,
                  'batch_number': batchNumber,
                  'year': year,
                  'department': deptCode,
                },
              ),
            );
          }

        } catch (eAuth) {
          debugPrint('Notice updating user metadata: $eAuth');
        }

        return (success: true, error: null);
      } else {
        debugPrint('Supabase client not initialized. Profile saved locally.');
        return (success: true, error: null);
      }
    } catch (e) {
      debugPrint('Supabase student save error: $e');
      // Even if network save fails, local profile is confirmed and saved!
      return (success: true, error: null);
    }
  }

  void logout({bool notifySupabase = true}) {
    _isLoggedIn = false;
    _customProfile = null;
    _clearLocalCache();
    if (notifySupabase) {
      SupabaseService.signOut();
    }
    notifyListeners();
  }

  // Active profiles for the three roles
  static const UserProfile studentProfile = UserProfile(
    id: 'usr_student_01',
    name: 'SRM Student',
    email: 'student@srmist.edu.in',
    role: UserRole.student,
    rollNumber: '22CS101',
    department: 'Computer Science & Engineering',
    yearSection: 'III Year - CSE A',
    mentorName: 'Faculty Mentor',
    mentorId: 'usr_mentor_01',
    attendancePercentage: 88.4,
    avatarInitials: 'ST',
  );

  static const UserProfile mentorProfile = UserProfile(
    id: 'usr_mentor_01',
    name: 'Faculty Mentor',
    email: 'mentor.cse@srmist.edu.in',
    role: UserRole.mentor,
    rollNumber: 'FAC-CSE-028',
    department: 'Computer Science & Engineering',
    yearSection: 'Batch Counselor (III CSE-A)',
    mentorName: '',
    mentorId: '',
    attendancePercentage: 100.0,
    avatarInitials: 'FM',
  );

  static const UserProfile hodProfile = UserProfile(
    id: 'usr_hod_01',
    name: 'Dr.S.Kanaga Suba Raja',
    email: 'hod.cse@srmist.edu.in',
    role: UserRole.hod,
    rollNumber: 'FET47',
    department: 'Computer Science & Engineering',
    yearSection: 'Head of Department - CSE',
    mentorName: '',
    mentorId: '',
    cabin: 'IST322 (HOD Chamber)',
    attendancePercentage: 100.0,
    avatarInitials: 'SK',
  );

  UserProfile get currentUser {
    if (_customProfile != null) return _customProfile!;
    switch (_currentRole) {
      case UserRole.student:
        return studentProfile;
      case UserRole.mentor:
        return mentorProfile;
      case UserRole.hod:
        return hodProfile;
    }
  }

  // In-memory cache of students registered in session
  final Map<String, MenteeRecord> _registeredStudents = {};

  // Direct mentor blocking: normalized email or 'reg:<ROLL>' -> reason
  final Map<String, String> _mentorBlockedStudents = {};
  bool _localBlocksLoaded = false;

  String _cleanBlockReg(String? rollNumber) {
    final r = (rollNumber ?? '').trim().toUpperCase();
    if (r.isEmpty || r == 'REG_PENDING') return '';
    return r;
  }

  Future<void> _ensureLocalBlocksLoaded([SharedPreferences? existingPrefs]) async {
    if (_localBlocksLoaded) return;
    _localBlocksLoaded = true;
    try {
      final prefs = existingPrefs ?? await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key.startsWith('mentor_block_')) {
          final idKey = key.substring('mentor_block_'.length).trim();
          if (idKey.isEmpty) continue;
          final reason = prefs.getString(key);
          _mentorBlockedStudents[idKey] =
              (reason != null && reason.trim().isNotEmpty)
                  ? reason.trim()
                  : 'Directly blocked by Mentor.';
        }
      }
    } catch (_) {}
  }

  void _applyMentorBlockState({
    String? email,
    String? rollNumber,
    required bool block,
    String? reason,
    SharedPreferences? prefs,
    bool persistPrefs = true,
    bool notify = false,
  }) {
    final lower = (email ?? '').trim().toLowerCase();
    final cleanReg = _cleanBlockReg(rollNumber);
    final blockReason = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : 'Directly blocked by Mentor.';

    if (block) {
      if (lower.isNotEmpty) _mentorBlockedStudents[lower] = blockReason;
      if (cleanReg.isNotEmpty) _mentorBlockedStudents['reg:$cleanReg'] = blockReason;
    } else {
      if (lower.isNotEmpty) _mentorBlockedStudents.remove(lower);
      if (cleanReg.isNotEmpty) _mentorBlockedStudents.remove('reg:$cleanReg');
    }

    if (cleanReg.isNotEmpty && _registeredStudents.containsKey(cleanReg)) {
      _registeredStudents[cleanReg] = _registeredStudents[cleanReg]!.copyWith(
        isBlocked: block,
        blockReason: block ? blockReason : null,
      );
    }

    if (persistPrefs) {
      Future<void> writePrefs(SharedPreferences p) async {
        if (block) {
          if (lower.isNotEmpty) await p.setString('mentor_block_$lower', blockReason);
          if (cleanReg.isNotEmpty) await p.setString('mentor_block_reg:$cleanReg', blockReason);
        } else {
          if (lower.isNotEmpty) await p.remove('mentor_block_$lower');
          if (cleanReg.isNotEmpty) await p.remove('mentor_block_reg:$cleanReg');
        }
      }

      if (prefs != null) {
        writePrefs(prefs);
      } else {
        SharedPreferences.getInstance().then(writePrefs).catchError((_) {});
      }
    }

    if (notify) {
      notifyListeners();
    }
  }

  void _syncBlockFromStudentRow(Map<String, dynamic> row, {SharedPreferences? prefs}) {
    if (!row.containsKey('is_blocked')) return;
    final rowEmail = (row['email'] ?? '').toString().trim().toLowerCase();
    final rowReg = (row['register_number'] ??
            row['roll_number'] ??
            row['reg_number'] ??
            row['reg_no'] ??
            '')
        .toString()
        .trim()
        .toUpperCase();
    if (row['is_blocked'] == true) {
      _applyMentorBlockState(
        email: rowEmail,
        rollNumber: rowReg,
        block: true,
        reason: row['block_reason']?.toString(),
        prefs: prefs,
        notify: false,
      );
    } else if (row['is_blocked'] == false) {
      _applyMentorBlockState(
        email: rowEmail,
        rollNumber: rowReg,
        block: false,
        prefs: prefs,
        notify: false,
      );
    }
  }

  bool isStudentDirectlyBlocked(String studentEmail, {String? rollNumber}) {
    final lower = studentEmail.trim().toLowerCase();
    if (lower.isNotEmpty && _mentorBlockedStudents.containsKey(lower)) {
      return true;
    }
    final cleanReg = _cleanBlockReg(rollNumber);
    if (cleanReg.isNotEmpty && _mentorBlockedStudents.containsKey('reg:$cleanReg')) {
      return true;
    }
    return false;
  }

  String? getStudentDirectBlockReason(String studentEmail, {String? rollNumber}) {
    final lower = studentEmail.trim().toLowerCase();
    if (lower.isNotEmpty && _mentorBlockedStudents.containsKey(lower)) {
      return _mentorBlockedStudents[lower];
    }
    final cleanReg = _cleanBlockReg(rollNumber);
    if (cleanReg.isNotEmpty && _mentorBlockedStudents.containsKey('reg:$cleanReg')) {
      return _mentorBlockedStudents['reg:$cleanReg'];
    }
    return null;
  }

  /// Syncs the current student's direct mentor block status live from Supabase
  /// from the `students.is_blocked` and `students.block_reason` columns.
  Future<void> refreshStudentBlockStatus({
    String? studentEmail,
    String? rollNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureLocalBlocksLoaded(prefs);

    final email = (studentEmail ?? currentUser.email).trim().toLowerCase();
    final reg = _cleanBlockReg(rollNumber ?? currentUser.rollNumber);
    if (email.isEmpty && reg.isEmpty) return;

    final client = SupabaseService.client;
    if (client == null) return;

    final wasBlocked = isStudentDirectlyBlocked(email, rollNumber: reg);
    final previousReason = getStudentDirectBlockReason(email, rollNumber: reg);

    bool? studentsColBlocked;
    String? studentsColReason;
    bool anyOnlineQuerySucceeded = false;

    try {
      // 1. Check `students` table if `is_blocked` exists
      try {
        List<dynamic> sRows = [];
        if (email.isNotEmpty) {
          sRows = await client
              .from('students')
              .select('id, is_blocked, block_reason')
              .ilike('email', email)
              .limit(1)
              .timeout(const Duration(seconds: 3));
        }
        if (sRows.isEmpty && reg.isNotEmpty) {
          sRows = await client
              .from('students')
              .select('id, is_blocked, block_reason')
              .eq('register_number', reg)
              .limit(1)
              .timeout(const Duration(seconds: 3));
        }
        anyOnlineQuerySucceeded = true;
        if (sRows.isNotEmpty && sRows.first is Map) {
          final row = Map<String, dynamic>.from(sRows.first as Map);
          if (row.containsKey('is_blocked')) {
            studentsColBlocked = row['is_blocked'] == true;
            studentsColReason = row['block_reason']?.toString();
          }
        }
      } catch (_) {}

      if (!anyOnlineQuerySucceeded) return;

      final bool effectiveBlocked = studentsColBlocked ?? false;
      final String? effectiveReason = studentsColReason;

      _applyMentorBlockState(
        email: email,
        rollNumber: reg,
        block: effectiveBlocked,
        reason: effectiveReason,
        prefs: prefs,
        persistPrefs: true,
        notify: false,
      );

      final nowBlocked = isStudentDirectlyBlocked(email, rollNumber: reg);
      final newReason = getStudentDirectBlockReason(email, rollNumber: reg);
      if (wasBlocked != nowBlocked || previousReason != newReason) {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Notice in refreshStudentBlockStatus: $e');
    }
  }

  /// Sets direct mentor block on student (persisted to local cache and Supabase).
  /// Updates `students.is_blocked` if columns exist and maintains a schema-safe
  /// `__MENTOR_BLOCK__` record in `od_requests` so cross-device blocking always works.
  Future<({bool success, String? error})> toggleMentorStudentBlock({
    required String studentEmail,
    String? rollNumber,
    String? studentName,
    String? mentorEmail,
    int? year,
    int? semester,
    String? section,
    int? batchNumber,
    required bool block,
    String? reason,
  }) async {
    final lower = studentEmail.trim().toLowerCase();
    final cleanReg = _cleanBlockReg(rollNumber);
    if (lower.isEmpty && cleanReg.isEmpty) {
      return (success: false, error: 'Student email and register number are both missing.');
    }

    final blockReason = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : 'Directly blocked by Mentor.';

    final prefs = await SharedPreferences.getInstance();
    _applyMentorBlockState(
      email: lower,
      rollNumber: cleanReg,
      block: block,
      reason: blockReason,
      prefs: prefs,
      persistPrefs: true,
      notify: false,
    );
    if (block) {
      if (lower.isNotEmpty) await prefs.setString('mentor_block_$lower', blockReason);
      if (cleanReg.isNotEmpty) await prefs.setString('mentor_block_reg:$cleanReg', blockReason);
    } else {
      if (lower.isNotEmpty) await prefs.remove('mentor_block_$lower');
      if (cleanReg.isNotEmpty) await prefs.remove('mentor_block_reg:$cleanReg');
    }

    final client = SupabaseService.client;
    if (client == null) {
      notifyListeners();
      return (success: true, error: null);
    }

    bool studentsUpdated = false;
    String? lastError;

    // 1. Try persisting to `students` table columns (`is_blocked`, `block_reason`) if available
    try {
      final updatePayload = {
        'is_blocked': block,
        'block_reason': block ? blockReason : null,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (lower.isNotEmpty) {
        final List<dynamic> res = await client
            .from('students')
            .update(updatePayload)
            .ilike('email', lower)
            .select('id')
            .timeout(const Duration(seconds: 5));
        if (res.isNotEmpty) studentsUpdated = true;
      }
      if (!studentsUpdated && cleanReg.isNotEmpty) {
        final List<dynamic> res = await client
            .from('students')
            .update(updatePayload)
            .eq('register_number', cleanReg)
            .select('id')
            .timeout(const Duration(seconds: 5));
        if (res.isNotEmpty) studentsUpdated = true;
      }
    } catch (e) {
      lastError = 'Failed to update student block in database: $e';
      debugPrint('students.is_blocked update error: $e');
    }

    notifyListeners();
    return (success: studentsUpdated, error: studentsUpdated ? null : (lastError ?? 'Could not update block status in students table.'));
  }

  /// Bulk block or unblock all mentees belonging to the mentor in a single operation
  Future<({bool success, int count, String? error})> toggleMentorBlockAllStudents({
    required List<MenteeRecord> mentees,
    required bool block,
    String? reason,
    String? mentorEmail,
  }) async {
    if (mentees.isEmpty) {
      return (success: true, count: 0, error: null);
    }

    final blockReason = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : 'Directly blocked by Mentor.';

    final prefs = await SharedPreferences.getInstance();

    // 1. Update in-memory state and SharedPreferences for all mentees
    final List<String> validEmails = [];
    final List<String> validRegs = [];

    for (final m in mentees) {
      final lower = m.email.trim().toLowerCase();
      final cleanReg = _cleanBlockReg(m.rollNumber);
      if (lower.isEmpty && cleanReg.isEmpty) continue;

      if (lower.isNotEmpty) validEmails.add(lower);
      if (cleanReg.isNotEmpty) validRegs.add(cleanReg);

      _applyMentorBlockState(
        email: lower,
        rollNumber: cleanReg,
        block: block,
        reason: blockReason,
        prefs: prefs,
        persistPrefs: true,
        notify: false,
      );

      if (block) {
        if (lower.isNotEmpty) await prefs.setString('mentor_block_$lower', blockReason);
        if (cleanReg.isNotEmpty) await prefs.setString('mentor_block_reg:$cleanReg', blockReason);
      } else {
        if (lower.isNotEmpty) await prefs.remove('mentor_block_$lower');
        if (cleanReg.isNotEmpty) await prefs.remove('mentor_block_reg:$cleanReg');
      }
    }

    final client = SupabaseService.client;
    if (client == null) {
      notifyListeners();
      return (success: true, count: mentees.length, error: null);
    }

    final nowIso = DateTime.now().toIso8601String();
    final effectiveMentorEmail = (mentorEmail != null && mentorEmail.trim().isNotEmpty)
        ? mentorEmail.trim().toLowerCase()
        : (currentUser.email.trim().isNotEmpty
            ? currentUser.email.trim().toLowerCase()
            : 'mentor@srmist.edu.in');

    bool studentsUpdated = false;
    String? lastError;

    // 2. Try updating `students` table if `is_blocked` columns exist
    try {
      final updatePayload = {
        'is_blocked': block,
        'block_reason': block ? blockReason : null,
        'updated_at': nowIso,
      };

      if (effectiveMentorEmail.isNotEmpty) {
        final List<dynamic> res = await client
            .from('students')
            .update(updatePayload)
            .ilike('mentor_email', effectiveMentorEmail)
            .select('id')
            .timeout(const Duration(seconds: 6));
        if (res.isNotEmpty) studentsUpdated = true;
      }

      if (validEmails.isNotEmpty) {
        try {
          await client
              .from('students')
              .update(updatePayload)
              .inFilter('email', validEmails)
              .timeout(const Duration(seconds: 6));
          studentsUpdated = true;
        } catch (_) {}
      }

      if (validRegs.isNotEmpty) {
        try {
          await client
              .from('students')
              .update(updatePayload)
              .inFilter('register_number', validRegs)
              .timeout(const Duration(seconds: 6));
          studentsUpdated = true;
        } catch (_) {}
      }
    } catch (e) {
      lastError = 'Failed to bulk update student blocks in database: $e';
      debugPrint('students.is_blocked bulk update error: $e');
    }

    notifyListeners();
    return (
      success: studentsUpdated,
      count: mentees.length,
      error: studentsUpdated ? null : (lastError ?? 'Could not persist bulk block status.'),
    );
  }

  // OD requests storage (Real dynamic store synced with Supabase od_requests)
  final List<OdRequest> _requests = [];
  List<OdRequest> get allRequests => List.unmodifiable(_requests);

  RealtimeChannel? _odSubscription;
  bool _isFetchingOd = false;
  bool get isFetchingOd => _isFetchingOd;

  OdRepository({
    bool initialLoggedIn = false,
    UserRole initialRole = UserRole.student,
    UserProfile? initialProfile,
  })  : _isLoggedIn = initialLoggedIn,
        _currentRole = initialRole,
        _customProfile = initialProfile {
    _seedInitialData();
    fetchMentorsFromSupabase();
    fetchOdRequestsFromSupabase();
    _setupRealtimeSubscription();
  }

  void _seedInitialData() {
    // Clean initial state: No dummy applied OD requests!
    _requests.clear();
  }

  void _setupRealtimeSubscription() {
    final client = SupabaseService.client;
    if (client == null) return;
    try {
      _odSubscription?.unsubscribe();
      final safeUser = currentUser.email.trim().toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final channelName = 'od_rt_${_currentRole.name}_${safeUser.isEmpty ? "guest" : safeUser}';

      // Listen to table changes with lightweight client-side routing
      _odSubscription = client.channel(channelName)
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'od_requests',
          callback: (payload) {
            _handleRealtimePayload(payload);
          }

          ,
        )
        ..subscribe((status, [error]) {
          if (error != null) {
            debugPrint('Realtime channel ($channelName) status: $status, error: $error');
          }

        });
    } catch (e) {
      debugPrint('Notice in _setupRealtimeSubscription: $e');
    }
  }

  /// Process individual change events directly from WebSocket payload.
  /// This completely ELIMINATES the 250,000 full-table SELECT stampede!
  Future<void> _handleRealtimePayload(PostgresChangePayload payload) async {
    try {
      final eventType = payload.eventType;
      final newRecord = payload.newRecord;
      final oldRecord = payload.oldRecord;

      debugPrint('Realtime PostgresChangeEvent: $eventType');

      // 1. Handle DELETE
      if (eventType == PostgresChangeEvent.delete) {
        final id = (oldRecord['id'] ?? newRecord['id'])?.toString();
        if (id != null && id.isNotEmpty) {
          _requests.removeWhere((r) => r.id == id);
          notifyListeners();
        }
        return;
      }

      if (newRecord.isEmpty) return;
      final id = (newRecord['id'] ?? '').toString();
      if (id.startsWith('test_') || id.contains('TEST')) return;

      // 2. High-performance Role Filter:
      // Discard payloads not meant for this user so other students' submissions
      // consume 0 memory and 0 queries on this phone!
      final user = currentUser;
      final studentEmail = (newRecord['student_email'] ?? '').toString().trim().toLowerCase();
      final regNo = (newRecord['register_number'] ?? '').toString().trim().toUpperCase();
      final mentorEmail = (newRecord['mentor_email'] ?? '').toString().trim().toLowerCase();

      bool isRelevant = false;
      if (_currentRole == UserRole.hod) {
        isRelevant = true; // HOD reviews institutional requests
      } else if (_currentRole == UserRole.mentor) {
        final myEmail = user.email.trim().toLowerCase();
        isRelevant = (mentorEmail.isNotEmpty && mentorEmail == myEmail);
      } else {
        // Student role
        final myEmail = user.email.trim().toLowerCase();
        final myReg = user.rollNumber.trim().toUpperCase();
        isRelevant = (studentEmail.isNotEmpty && studentEmail == myEmail) ||
            (myReg.isNotEmpty && regNo.isNotEmpty && regNo == myReg);
      }

      if (!isRelevant) {
        return; // Dropped instantly with zero processing or network calls
      }

      // 3. Directly update or append in local memory without running a DB query!
      var req = OdRequest.fromSupabase(newRecord);
      final prefs = await SharedPreferences.getInstance();
      req = _enrichRequestFromPrefs(req, prefs);

      final index = _requests.indexWhere((r) => r.id == req.id);
      if (index >= 0) {
        _requests[index] = req;
      } else {
        _requests.insert(0, req);
      }
      _requests.sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
      notifyListeners();
    } catch (e) {
      debugPrint('Notice handling realtime payload: $e');
    }
  }

  OdRequest _enrichRequestFromPrefs(OdRequest req, SharedPreferences prefs) {
    var enriched = req;
    final cached = prefs.getString('completion_proof_${req.id}');
    if (cached != null && cached.isNotEmpty) {
      try {
        final Map<String, dynamic> meta = jsonDecode(cached);
        enriched = enriched.copyWith(
          completionProofUrl: meta['url']?.toString() ?? enriched.completionProofUrl,
          completionProofType: meta['type']?.toString() ?? enriched.completionProofType,
          completionProofStatus: meta['status']?.toString() ?? enriched.completionProofStatus,
          completionProofSubmittedAt: DateTime.tryParse(meta['submittedAt']?.toString() ?? '') ?? enriched.completionProofSubmittedAt,
          completionMentorRemarks: meta['mentorRemarks']?.toString() ?? enriched.completionMentorRemarks,
          completionVerifiedAt: DateTime.tryParse(meta['verifiedAt']?.toString() ?? '') ?? enriched.completionVerifiedAt,
          completionAchievement: meta['achievement']?.toString() ?? enriched.completionAchievement,
          isMentorUnblocked: meta['isMentorUnblocked'] == true ? true : enriched.isMentorUnblocked,
          mentorUnblockReason: meta['mentorUnblockReason']?.toString() ?? enriched.mentorUnblockReason,
          mentorUnblockedAt: DateTime.tryParse(meta['mentorUnblockedAt']?.toString() ?? '') ?? enriched.mentorUnblockedAt,
        );
      } catch (_) {}
    }
    final explicitUnblock = prefs.getString('mentor_unblock_${req.id}');
    if (explicitUnblock != null && explicitUnblock.isNotEmpty) {
      try {
        final Map<String, dynamic> unblockMeta = jsonDecode(explicitUnblock);
        enriched = enriched.copyWith(
          isMentorUnblocked: true,
          mentorUnblockReason: unblockMeta['reason']?.toString(),
          mentorUnblockedAt: DateTime.tryParse(unblockMeta['at']?.toString() ?? ''),
        );
      } catch (_) {}
    }
    return enriched;
  }

  Future<void> fetchOdRequestsFromSupabase() async {
    final client = SupabaseService.client;
    if (client == null) return;
    _isFetchingOd = true;
    try {
      final user = currentUser;

      // Targeted Role-Based Query: Fetch ONLY what the user needs!
      var query = client.from('od_requests').select();

      if (_currentRole == UserRole.student) {
        final email = user.email.trim();
        final roll = user.rollNumber.trim();
        if (email.isNotEmpty && roll.isNotEmpty) {
          query = query.or('student_email.ilike.$email,register_number.eq.$roll');
        } else if (email.isNotEmpty) {
          query = query.ilike('student_email', email);
        } else if (roll.isNotEmpty) {
          query = query.eq('register_number', roll);
        } else {
          // No student logged in yet
          _isFetchingOd = false;
          return;
        }
      } else if (_currentRole == UserRole.mentor) {
        final email = user.email.trim();
        final sec = user.section.trim().toUpperCase();
        final batch = user.batchNumber;
        final yr = user.year;
        if (email.isNotEmpty && sec.isNotEmpty && batch > 0 && yr > 0) {
          query = query.or(
            'and(mentor_email.ilike.$email,year.eq.$yr),and(year.eq.$yr,section.eq.$sec,batch_number.eq.$batch)',
          );
        } else if (email.isNotEmpty && yr > 0) {
          query = query.ilike('mentor_email', email).eq('year', yr);
        } else if (email.isNotEmpty) {
          query = query.ilike('mentor_email', email);
        } else {
          _isFetchingOd = false;
          return;
        }
      }

      final data = await query
          .order('created_at', ascending: false)
          .limit(_currentRole == UserRole.hod ? 250 : 50)
          .timeout(const Duration(seconds: 15));

      final prefs = await SharedPreferences.getInstance();
      await _ensureLocalBlocksLoaded(prefs);
      final List<OdRequest> fetched = [];
      for (final row in data) {
        final id = (row['id'] ?? '').toString();
        if (id.startsWith('test_') || id.contains('TEST')) continue;
        if (id.startsWith('MENTOR_BLOCK_') || row['category'] == '__MENTOR_BLOCK__') {
          final bStatus = (row['status'] ?? '').toString().trim().toLowerCase();
          _applyMentorBlockState(
            email: row['student_email']?.toString(),
            rollNumber: row['register_number']?.toString(),
            block: bStatus == 'mentor_blocked',
            reason: row['reason']?.toString(),
            prefs: prefs,
            persistPrefs: true,
            notify: false,
          );
          continue;
        }
        try {
          var req = OdRequest.fromSupabase(row);
          req = _enrichRequestFromPrefs(req, prefs);
          fetched.add(req);
        } catch (e) {
          debugPrint('Error parsing row from od_requests: $e');
        }
      }

      _requests.clear();
      _requests.addAll(fetched);
      _isFetchingOd = false;
      notifyListeners();
    } catch (e) {
      _isFetchingOd = false;
      debugPrint('Notice in fetchOdRequestsFromSupabase: $e');
    }
  }

  // Role switching: Only permitted if authenticated user has authorization
  void switchRole(UserRole role) {
    if (_currentRole == role) return;

    final lowerEmail = currentUser.email.trim().toLowerCase();
    // Only allow if authorized for that role
    if (role == UserRole.hod && lowerEmail != 'blackff131h@gmail.com' && lowerEmail != 'skanagasubaraja@gmail.com') {
      return; // Disallow: HOD is only for blackff131h@gmail.com / skanagasubaraja@gmail.com
    }
    if (role == UserRole.mentor && !SrmDirectory.isMentorEmail(lowerEmail)) {
      return; // Disallow: Mentor is only for mentors table
    }

    _currentRole = role;
    fetchOdRequestsFromSupabase();
    notifyListeners();
  }

  // Filters for Student
  List<OdRequest> get studentRequests {
    final reg = currentUser.rollNumber.trim().toUpperCase();
    final email = currentUser.email.trim().toLowerCase();
    final uid = currentUser.id;

    return _requests.where((r) {
      if (email.isNotEmpty && r.studentEmail.toLowerCase() == email) return true;
      if (reg.isNotEmpty && r.rollNumber.trim().toUpperCase() == reg) return true;
      if (uid.isNotEmpty && r.studentId == uid) return true;
      return false;
    }).toList()
      ..sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
  }

  /// Returns the current active OD application that blocks the student from applying again.
  /// Once a student applies for an OD for a particular date, they can only apply for another OD
  /// after that date has concluded.
  OdRequest? get currentStudentActiveBlockingOd {
    for (final r in studentRequests) {
      // If rejected by mentor or HOD, the application was declined and does not block re-applying
      if (r.status == OdStatus.rejectedMentor || r.status == OdStatus.rejectedHod) {
        continue;
      }
      // If the scheduled date has not concluded yet, it blocks submitting another OD
      if (!r.isDateOver) {
        return r;
      }
    }
    return null;
  }

  /// Returns any approved OD where the event concluded and the student is BLOCKED
  /// from applying for the next OD (e.g. proof not uploaded, or uploaded and pending mentor verification,
  /// or rejected by mentor, and not unblocked by mentor).
  OdRequest? get currentStudentProofBlockingOd {
    for (final r in studentRequests) {
      if (r.status == OdStatus.approved && r.isBlockingNextOd) {
        return r;
      }
    }
    return null;
  }

  /// Returns true if student is blocked from applying for OD (either by direct mentor block or pending proof)
  bool get isCurrentStudentBlockedFromOd =>
      isStudentDirectlyBlocked(currentUser.email) || currentStudentProofBlockingOd != null;

  /// Returns any approved OD where the event concluded and the student has NOT uploaded proof yet
  OdRequest? get currentStudentOverdueCertificateOd {
    for (final r in studentRequests) {
      if (r.status == OdStatus.approved && r.isCertificateRequired && !r.isCertificateSubmitted && !r.isMentorUnblocked) {
        return r;
      }
    }
    return null;
  }

  /// Returns any approved OD where the event concluded and is currently waiting for proof upload
  OdRequest? get currentStudentUrgentCertificateOd {
    for (final r in studentRequests) {
      if (r.status == OdStatus.approved && r.isCertificateRequired && !r.isCertificateSubmitted && !r.isMentorUnblocked) {
        return r;
      }
    }
    return null;
  }

  /// Returns any approved OD that has submitted proof waiting for mentor verification
  OdRequest? get currentStudentPendingCertificateReviewOd {
    for (final r in studentRequests) {
      if (r.status == OdStatus.approved && r.isCertificatePendingReview && !r.isMentorUnblocked) {
        return r;
      }
    }
    return null;
  }

  /// Check if a specific mentee email is currently blocked from applying for OD
  bool isMenteeBlocked(String studentEmail) {
    final lower = studentEmail.trim().toLowerCase();
    return _requests.any((r) =>
        r.studentEmail.trim().toLowerCase() == lower &&
        r.status == OdStatus.approved &&
        r.isBlockingNextOd);
  }

  /// Returns the blocking OD for a specific mentee email
  OdRequest? getMenteeBlockingOd(String studentEmail) {
    final lower = studentEmail.trim().toLowerCase();
    for (final r in _requests) {
      if (r.studentEmail.trim().toLowerCase() == lower &&
          r.status == OdStatus.approved &&
          r.isBlockingNextOd) {
        return r;
      }
    }
    return null;
  }

  // Filters for Mentor (requests under their mentorship)
  List<OdRequest> get mentorRequests {
    final mEmail = currentUser.email.trim().toLowerCase();
    final mId = currentUser.mentorId.isNotEmpty ? currentUser.mentorId : currentUser.id;
    final mName = (currentUser.mentorName.isNotEmpty ? currentUser.mentorName : currentUser.name).trim().toLowerCase();

    return _requests.where((r) {
      if (currentUser.year > 0 && r.year > 0 && r.year != currentUser.year) {
        return false;
      }
      if (r.mentorId.isNotEmpty && mId.isNotEmpty && r.mentorId.toLowerCase() != mId.toLowerCase()) {
        return false;
      }
      if (r.mentorEmail.isNotEmpty && r.mentorEmail.toLowerCase() == mEmail) return true;
      if (r.mentorId == mId) return true;
      if (currentUser.mentorId.isNotEmpty && r.mentorId == currentUser.mentorId) return true;
      if (r.mentorName.isNotEmpty && r.mentorName.toLowerCase() == mName) return true;
      if (currentUser.section.isNotEmpty &&
          currentUser.batchNumber > 0 &&
          r.year == currentUser.year &&
          r.section.trim().toUpperCase() == currentUser.section.trim().toUpperCase() &&
          r.batchNumber == currentUser.batchNumber) {
        return true;
      }
      return false;
    }).toList()
      ..sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
  }

  List<OdRequest> get mentorPendingQueue {
    return mentorRequests
        .where((r) => r.status == OdStatus.pendingMentor)
        .toList();
  }

  /// List of OD requests under this mentor with participant/winner certificate submitted awaiting verification
  List<OdRequest> get mentorCertificateQueue {
    return mentorRequests
        .where((r) => r.completionProofStatus == 'submitted')
        .toList()
      ..sort((a, b) => (b.completionProofSubmittedAt ?? b.appliedAt)
          .compareTo(a.completionProofSubmittedAt ?? a.appliedAt));
  }

  /// Fetches real mentees assigned to this mentor from Supabase and active student registrations.
  /// Strictly includes only students who selected this mentor or belong to this mentor's section/batch.
  Future<List<MenteeRecord>> fetchMenteesForMentor(UserProfile mentor) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureLocalBlocksLoaded(prefs);

    final Map<String, MenteeRecord> results = {};
    final client = SupabaseService.client;

    final targetMentorId = mentor.mentorId.isNotEmpty ? mentor.mentorId : mentor.id;
    final targetMentorEmail = mentor.email.trim().toLowerCase();
    final targetSection = mentor.section.trim().toUpperCase();
    final targetBatch = mentor.batchNumber;
    final targetYear = mentor.year;

    // 1. Fetch real student records from Supabase
    if (client != null) {
      try {
        final List<dynamic> records = [];

        // Query by mentor email
        try {
          var q = client
              .from('students')
              .select()
              .ilike('mentor_email', targetMentorEmail);
          if (targetYear > 0) {
            q = q.eq('year', targetYear);
          }
          final resByEmail = await q.timeout(const Duration(seconds: 4));
          records.addAll(resByEmail);
        } catch (_) {}

        // Query by mentor_id
        try {
          var q = client
              .from('students')
              .select()
              .eq('mentor_id', targetMentorId);
          if (targetYear > 0) {
            q = q.eq('year', targetYear);
          }
          final resById = await q.timeout(const Duration(seconds: 4));
          records.addAll(resById);
        } catch (_) {}

        // Query by section & batch
        if (targetSection.isNotEmpty && targetBatch > 0) {
          try {
            var q = client
                .from('students')
                .select()
                .eq('section', targetSection)
                .eq('batch_number', targetBatch);
            if (targetYear > 0) {
              q = q.eq('year', targetYear);
            }
            final resBySection = await q.timeout(const Duration(seconds: 4));
            records.addAll(resBySection);
          } catch (_) {}
        }

        // Also check fallback 'student' table
        try {
          var q = client
              .from('student')
              .select()
              .ilike('mentor_email', targetMentorEmail);
          if (targetYear > 0) {
            q = q.eq('year', targetYear);
          }
          final fallbackRes = await q.timeout(const Duration(seconds: 3));
          records.addAll(fallbackRes);
        } catch (_) {}

        for (final row in records) {
          if (row is! Map<String, dynamic>) continue;
          final reg = (row['register_number'] ??
                  row['roll_number'] ??
                  row['reg_number'] ??
                  row['reg_no'])
              ?.toString()
              .trim() ??
              '';
          if (reg.isEmpty) continue;

          final name = (row['full_name'] as String?)?.trim() ??
              (row['name'] as String?)?.trim() ??
              'Student';
          final email = (row['email'] as String?)?.trim() ?? '';
          final yr = (row['year'] as num?)?.toInt() ?? targetYear;
          final sec = (row['section'] as String?)?.toUpperCase().trim() ?? targetSection;
          final batch = (row['batch_number'] as num?)?.toInt() ??
              (row['batch'] as num?)?.toInt() ??
              targetBatch;
          final mId = (row['mentor_id'] ?? '').toString().trim();
          final mEmail = (row['mentor_email'] ?? '').toString().trim().toLowerCase();

          // Strict Year Validation: 1st year students should NEVER show in 2nd year mentor panel
          if (targetYear > 0 && yr != targetYear) {
            continue;
          }
          // Strict Mentor ID Validation: If student is explicitly assigned to another mentor (e.g. mentor_cse_1_c_1 vs mentor_cse_2_c_1), exclude!
          if (mId.isNotEmpty && targetMentorId.isNotEmpty && mId.toLowerCase() != targetMentorId.toLowerCase()) {
            continue;
          }
          // Section & Batch Validation
          final bool idMatches = mId.isNotEmpty && mId.toLowerCase() == targetMentorId.toLowerCase();
          final bool emailMatches = mEmail.isNotEmpty && mEmail == targetMentorEmail;
          final bool sectionBatchMatches = (targetYear > 0 ? yr == targetYear : true) &&
              sec == targetSection &&
              batch == targetBatch;
          if (!idMatches && !emailMatches && !sectionBatchMatches) {
            continue;
          }

          final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
          final yearSec = '$yearRoman Year - CSE $sec';
          final attn = (row['attendance'] as num?)?.toDouble() ?? 100.0;

          _syncBlockFromStudentRow(row, prefs: prefs);
          final isRowBlocked = isStudentDirectlyBlocked(email, rollNumber: reg) ||
              row['is_blocked'] == true;
          final blockMsg = getStudentDirectBlockReason(email, rollNumber: reg) ??
              row['block_reason']?.toString();

          results[reg.toUpperCase()] = MenteeRecord(
            id: row['id']?.toString() ?? 'mentee_$reg',
            name: name,
            rollNumber: reg,
            email: email,
            year: yr,
            section: yearSec,
            batchNumber: batch,
            mentorId: mId.isNotEmpty ? mId : targetMentorId,
            mentorName: mentor.name,
            mentorEmail: mEmail.isNotEmpty ? mEmail : targetMentorEmail,
            attendance: attn,
            isBlocked: isRowBlocked,
            blockReason: blockMsg,
          );
        }
      } catch (e) {
        debugPrint('Notice in fetchMenteesForMentor: $e');
      }
    }

    // 2. Add from in-memory registered students matching this mentor
    for (final mentee in _registeredStudents.values) {
      if (targetYear > 0 && mentee.year > 0 && mentee.year != targetYear) {
        continue;
      }
      if (mentee.mentorId.isNotEmpty &&
          targetMentorId.isNotEmpty &&
          mentee.mentorId.toLowerCase() != targetMentorId.toLowerCase()) {
        continue;
      }
      final matchesMentor = mentee.mentorId.toLowerCase() == targetMentorId.toLowerCase() ||
          (mentee.mentorEmail.isNotEmpty && mentee.mentorEmail.toLowerCase() == targetMentorEmail) ||
          ((targetYear > 0 ? mentee.year == targetYear : true) &&
              mentee.section.toUpperCase().contains(targetSection) &&
              mentee.batchNumber == targetBatch);
      if (matchesMentor) {
        results[mentee.rollNumber.toUpperCase()] = mentee;
      }
    }

    // 3. Add active student profile if it matches this mentor
    if (_customProfile != null && _customProfile!.role == UserRole.student) {
      final s = _customProfile!;
      final bool yearMatches = targetYear > 0 ? (s.year == targetYear) : true;
      final bool idMismatch = s.mentorId.isNotEmpty &&
          targetMentorId.isNotEmpty &&
          s.mentorId.toLowerCase() != targetMentorId.toLowerCase();

      if (yearMatches && !idMismatch) {
        final matchesMentor = s.mentorId.toLowerCase() == targetMentorId.toLowerCase() ||
            (s.mentorEmail.isNotEmpty && s.mentorEmail.toLowerCase() == targetMentorEmail) ||
            (s.section.toUpperCase() == targetSection && s.batchNumber == targetBatch);
        if (matchesMentor && s.rollNumber.isNotEmpty) {
          results[s.rollNumber.toUpperCase()] = MenteeRecord(
            id: s.id,
            name: s.name,
            rollNumber: s.rollNumber,
            email: s.email,
            year: s.year,
            section: s.yearSection,
            batchNumber: s.batchNumber,
            mentorId: targetMentorId,
            mentorName: mentor.name,
            mentorEmail: targetMentorEmail,
            attendance: s.attendancePercentage,
          );
        }
      }
    }

    // 4. Calculate actual OD request statistics for each mentee
    final List<MenteeRecord> finalMentees = [];
    for (final mentee in results.values) {
      final studentReqs = _requests.where((r) =>
          r.rollNumber.trim().toUpperCase() == mentee.rollNumber.trim().toUpperCase());
      final applied = studentReqs.length;
      final approved = studentReqs.where((r) => r.status == OdStatus.approved).length;
      final isDirectBlocked = isStudentDirectlyBlocked(
        mentee.email,
        rollNumber: mentee.rollNumber,
      );
      final dReason = getStudentDirectBlockReason(
        mentee.email,
        rollNumber: mentee.rollNumber,
      );

      finalMentees.add(mentee.copyWith(
        appliedCount: applied,
        approvedCount: approved,
        isBlocked: isDirectBlocked,
        blockReason: isDirectBlocked ? dReason : null,
      ));
    }

    finalMentees.sort((a, b) => a.rollNumber.compareTo(b.rollNumber));
    return finalMentees;
  }

  // Filters for HOD (department wide)
  List<OdRequest> get hodRequests {
    return List.from(_requests)
      ..sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
  }

  List<OdRequest> get hodPendingQueue {
    return _requests.where((r) => r.status == OdStatus.pendingHod).toList()
      ..sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
  }

  // --- Student Action: Apply for OD ---
  Future<OdRequest> applyOd({
    required OdCategory category,
    String? customCategory,
    required String eventName,
    required String collegeOrVenue,
    required DateTime startDate,
    required DateTime endDate,
    required OdSession session,
    required String reason,
    String? proofFileName,
    String? mentorId,
    String? mentorName,
    String? mentorEmail,
    String? parentName,
    String? parentPhone,
  }) async {
    // 0. Direct Mentor Block Check (refresh live status from Supabase first)
    final studentEmail = currentUser.email.trim().toLowerCase();
    final studentRoll = currentUser.rollNumber.trim().toUpperCase();
    await refreshStudentBlockStatus(
      studentEmail: studentEmail,
      rollNumber: studentRoll,
    );
    if (isStudentDirectlyBlocked(studentEmail, rollNumber: studentRoll)) {
      final blockReason = getStudentDirectBlockReason(studentEmail, rollNumber: studentRoll) ??
          'Directly blocked by your mentor.';
      throw Exception('Application Blocked: You have been blocked from applying for OD by your faculty mentor. Reason: $blockReason');
    }

    // 1. Strict Institutional Check: Participant / Winner Proof Rule
    final proofBlocking = currentStudentProofBlockingOd;
    if (proofBlocking != null) {
      final endFormatted = DateFormat('dd MMM yyyy').format(proofBlocking.endDate);
      if (proofBlocking.completionProofStatus == 'submitted') {
        throw Exception(
          'Application Blocked: Your participant / winner proof for "${proofBlocking.eventName}" '
          '(which concluded on $endFormatted) is currently pending mentor verification. '
          'Once your mentor (${proofBlocking.mentorName.isNotEmpty ? proofBlocking.mentorName : "Assigned Mentor"}) reviews and verifies your proof, your OD access will be automatically unlocked.',
        );
      } else if (proofBlocking.completionProofStatus == 'rejected') {
        throw Exception(
          'Application Blocked: Your proof for "${proofBlocking.eventName}" was rejected by your mentor: '
          '"${proofBlocking.completionMentorRemarks ?? 'Proof invalid or unreadable'}". '
          'Please re-upload a valid participant / winner proof to unblock OD applications.',
        );
      } else {
        throw Exception(
          'Application Blocked: You have not submitted the participant / winner proof for "${proofBlocking.eventName}" '
          '(which concluded on $endFormatted). University regulations require proof upload once the event date concludes. '
          'Please submit your proof and obtain mentor verification to unblock OD applications.',
        );
      }
    }

    // 2. Active Scheduled OD Date Check
    final blocking = currentStudentActiveBlockingOd;
    if (blocking != null) {
      final endFormatted = DateFormat('dd MMM yyyy').format(blocking.endDate);
      throw Exception(
        'Cannot apply: You currently have an active OD application (${blocking.id} for "${blocking.eventName}") '
        'scheduled until $endFormatted. Per university policy, you can only apply for another OD once this date has passed.',
      );
    }

    final user = currentUser;
    final yr = user.year > 0 ? user.year : 2;
    final sem = user.semester > 0 ? user.semester : (yr == 2 ? 3 : (yr * 2) - 1);
    final sec = user.section.isNotEmpty ? user.section : 'A';
    final batch = user.batchNumber > 0 ? user.batchNumber : 1;
    final yearSec = user.yearSection.isNotEmpty ? user.yearSection : 'II Year - CSE $sec';
    final regNo = user.rollNumber.isNotEmpty ? user.rollNumber : 'REG_PENDING';

    MentorInfo? defaultMentor;
    if ((mentorEmail == null || mentorEmail.isEmpty) && user.mentorEmail.isEmpty) {
      defaultMentor = SrmDirectory.getMentorFor(year: yr, section: sec, batchNumber: batch);
    }

    final targetMentorEmail = (mentorEmail != null && mentorEmail.trim().isNotEmpty)
        ? mentorEmail.trim()
        : (user.mentorEmail.isNotEmpty ? user.mentorEmail : (defaultMentor?.email ?? ''));

    final targetMentorName = (mentorName != null && mentorName.trim().isNotEmpty)
        ? mentorName.trim()
        : (user.mentorName.isNotEmpty ? user.mentorName : (defaultMentor?.name ?? 'Faculty Mentor'));

    final targetMentorId = (mentorId != null && mentorId.trim().isNotEmpty)
        ? mentorId.trim()
        : (user.mentorId.isNotEmpty ? user.mentorId : (defaultMentor?.id ?? 'mentor_${sec.toLowerCase()}_$batch'));

    final newId = 'OD-CSE-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    final newRequest = OdRequest(
      id: newId,
      studentId: user.id,
      studentName: user.name,
      studentEmail: user.email,
      rollNumber: regNo,
      yearSection: yearSec,
      department: user.department,
      year: yr,
      semester: sem,
      section: sec,
      batchNumber: batch,
      studentAttendance: user.attendancePercentage,
      mentorId: targetMentorId,
      mentorName: targetMentorName,
      mentorEmail: targetMentorEmail,
      category: category,
      customCategory: customCategory,
      eventName: eventName,
      collegeOrVenue: collegeOrVenue,
      startDate: startDate,
      endDate: endDate,
      session: session,
      reason: reason,
      attachedProofName: proofFileName ?? 'Attached_Proof_$regNo.pdf',
      status: OdStatus.pendingMentor,
      appliedAt: DateTime.now(),
      approvalQrPayload: '',
      parentName: parentName,
      parentPhone: parentPhone,
    );

    // Save to Supabase od_requests table
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final venueTrimmed = collegeOrVenue.trim();
        String storedReason = reason;
        if (venueTrimmed.isNotEmpty && !storedReason.contains('[Venue:')) {
          storedReason = '$storedReason\n[Venue: $venueTrimmed]';
        }
        if (parentName != null && parentName.trim().isNotEmpty) {
          final pTrim = parentName.trim();
          final phoneTrim = (parentPhone != null && parentPhone.trim().isNotEmpty) ? parentPhone.trim() : '';
          final parentTag = phoneTrim.isNotEmpty ? '[Parent: $pTrim | Phone: $phoneTrim]' : '[Parent: $pTrim]';
          if (!storedReason.contains('[Parent:')) {
            storedReason = '$storedReason\n$parentTag';
          }

        }

        final catString = category == OdCategory.other && customCategory != null && customCategory.trim().isNotEmpty
            ? 'Other: ${customCategory.trim()}'
            : (customCategory != null && customCategory.trim().isNotEmpty)
                ? customCategory.trim()
                : categoryToSupabase(category);

        final deptCode = SrmDirectory.getDepartmentCode(user.department.isNotEmpty ? user.department : 'CSE');

        final payload = {
          'id': newId,
          'student_id': user.id,
          'student_name': user.name,
          'student_email': user.email,
          'register_number': regNo,
          'department': deptCode,
          'year': yr,
          'semester': sem,
          'section': sec,
          'batch_number': batch,
          'mentor_email': targetMentorEmail,
          'title': eventName,
          'reason': storedReason,
          'category': catString,
          'from_date': '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}',
          'to_date': '${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}',
          'total_days': newRequest.totalDays,
          'status': 'pending_mentor',
          'attachment_url': proofFileName ?? 'Attached_Proof_$regNo.pdf',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        };

        await client
            .from('od_requests')
            .insert(payload)
            .timeout(const Duration(seconds: 25));
        debugPrint('Inserted OD request $newId into Supabase od_requests for mentor $targetMentorEmail');
      } catch (e) {
        debugPrint('Error inserting OD request to Supabase: $e');
        throw Exception('Failed to record OD in database: $e. Please check your network connection.');
      }
    }

    _requests.insert(0, newRequest);
    notifyListeners();
    return newRequest;
  }

  // --- Mentor Action: Approve / Endorse ---
  Future<void> mentorApprove(String odId, String remarks) async {
    final effectiveRemarks = remarks.trim().isEmpty ? 'Endorsed and forwarded to HOD for final sign-off.' : remarks.trim();
    final actionTime = DateTime.now();

    final index = _requests.indexWhere((r) => r.id == odId);
    if (index != -1) {
      _requests[index] = _requests[index].copyWith(
        status: OdStatus.pendingHod,
        mentorReviewedAt: actionTime,
        mentorRemarks: effectiveRemarks,
      );
      notifyListeners();
    }

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('od_requests').update({
          'status': 'pending_hod',
          'mentor_remarks': effectiveRemarks,
          'mentor_action_at': actionTime.toIso8601String(),
          'updated_at': actionTime.toIso8601String(),
        }).eq('id', odId).timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('Error updating mentorApprove in Supabase: $e');
      }
    }
  }

  // --- Mentor Action: Reject ---
  Future<void> mentorReject(String odId, String remarks) async {
    final effectiveRemarks = remarks.trim().isEmpty ? 'Declined by mentor due to academic schedule / low attendance.' : remarks.trim();
    final actionTime = DateTime.now();

    final index = _requests.indexWhere((r) => r.id == odId);
    if (index != -1) {
      _requests[index] = _requests[index].copyWith(
        status: OdStatus.rejectedMentor,
        mentorReviewedAt: actionTime,
        mentorRemarks: effectiveRemarks,
      );
      notifyListeners();
    }

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('od_requests').update({
          'status': 'rejected_mentor',
          'mentor_remarks': effectiveRemarks,
          'mentor_action_at': actionTime.toIso8601String(),
          'updated_at': actionTime.toIso8601String(),
        }).eq('id', odId).timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('Error updating mentorReject in Supabase: $e');
      }
    }
  }

  // --- HOD Action: Final Approval ---
  Future<void> hodApprove(String odId, String remarks) async {
    final effectiveRemarks = remarks.trim().isEmpty ? 'Sanctioned. Official CSE Digital OD Pass generated.' : remarks.trim();
    final actionTime = DateTime.now();

    final index = _requests.indexWhere((r) => r.id == odId);
    if (index != -1) {
      final req = _requests[index];
      final qr = OdSecurityService.generateSignedQrPayload(
        passId: req.id,
        rollNumber: req.rollNumber,
        studentName: req.studentName,
        startDate: req.startDate,
        endDate: req.endDate,
        actionTime: actionTime,
      );
      _requests[index] = req.copyWith(
        status: OdStatus.approved,
        hodReviewedAt: actionTime,
        hodRemarks: effectiveRemarks,
        approvalQrPayload: qr,
      );
      notifyListeners();
    }

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('od_requests').update({
          'status': 'approved',
          'hod_remarks': effectiveRemarks,
          'hod_action_at': actionTime.toIso8601String(),
          'updated_at': actionTime.toIso8601String(),
        }).eq('id', odId).timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('Error updating hodApprove in Supabase: $e');
      }
    }
  }

  // --- HOD Action: Reject ---
  Future<void> hodReject(String odId, String remarks) async {
    final effectiveRemarks = remarks.trim().isEmpty ? 'Application not approved by Head of Department.' : remarks.trim();
    final actionTime = DateTime.now();

    final index = _requests.indexWhere((r) => r.id == odId);
    if (index != -1) {
      _requests[index] = _requests[index].copyWith(
        status: OdStatus.rejectedHod,
        hodReviewedAt: actionTime,
        hodRemarks: effectiveRemarks,
      );
      notifyListeners();
    }

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('od_requests').update({
          'status': 'rejected_hod',
          'hod_remarks': effectiveRemarks,
          'hod_action_at': actionTime.toIso8601String(),
          'updated_at': actionTime.toIso8601String(),
        }).eq('id', odId).timeout(const Duration(seconds: 15));
      } catch (e) {
        debugPrint('Error updating hodReject in Supabase: $e');
      }
    }
  }

  // --- Student Action: Submit Post-Event Certificate / Proof ---
  Future<void> submitCompletionProof({
    required String odId,
    required String proofUrl,
    required String proofType,
    String? achievement,
  }) async {
    final now = DateTime.now();
    final index = _requests.indexWhere((r) => r.id == odId);
    if (index == -1) return;

    final existing = _requests[index];
    final updated = existing.copyWith(
      completionProofUrl: proofUrl,
      completionProofType: proofType,
      completionProofStatus: 'submitted',
      completionProofSubmittedAt: now,
      completionAchievement: achievement,
    );

    _requests[index] = updated;
    notifyListeners();

    // 1. Local Cache in SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final meta = {
        'url': proofUrl,
        'type': proofType,
        'status': 'submitted',
        'submittedAt': now.toIso8601String(),
        'achievement': achievement,
      };
      await prefs.setString('completion_proof_$odId', jsonEncode(meta));
    } catch (e) {
      debugPrint('Error caching completion proof locally: $e');
    }

    // 2. Persist to Supabase
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final payload = {
          'completion_proof_url': proofUrl,
          'completion_proof_type': proofType,
          'completion_proof_status': 'submitted',
          'completion_proof_submitted_at': now.toIso8601String(),
          'completion_achievement': achievement,
          'updated_at': now.toIso8601String(),
        };

        String cleanReason = existing.reason;
        if (cleanReason.contains('[COMPLETION_PROOF:')) {
          final sIdx = cleanReason.indexOf('[COMPLETION_PROOF:');
          final eIdx = cleanReason.indexOf(']', sIdx);
          if (eIdx != -1) {
            cleanReason = (cleanReason.substring(0, sIdx) + cleanReason.substring(eIdx + 1)).trim();
          }

        }
        final metaJson = jsonEncode({
          'url': proofUrl,
          'type': proofType,
          'status': 'submitted',
          'submittedAt': now.toIso8601String(),
          'achievement': achievement,
        });
        cleanReason = '$cleanReason\n[COMPLETION_PROOF:$metaJson]';
        payload['reason'] = cleanReason;

        await client
            .from('od_requests')
            .update(payload)
            .eq('id', odId)
            .timeout(const Duration(seconds: 8));
        debugPrint('Successfully saved completion proof in Supabase for $odId');
      } catch (e) {
        debugPrint('Notice saving completion proof in Supabase: $e');
        try {
          String cleanReason = existing.reason;
          if (cleanReason.contains('[COMPLETION_PROOF:')) {
            final sIdx = cleanReason.indexOf('[COMPLETION_PROOF:');
            final eIdx = cleanReason.indexOf(']', sIdx);
            if (eIdx != -1) {
              cleanReason = (cleanReason.substring(0, sIdx) + cleanReason.substring(eIdx + 1)).trim();
            }

          }

          final metaJson = jsonEncode({
            'url': proofUrl,
            'type': proofType,
            'status': 'submitted',
            'submittedAt': now.toIso8601String(),
            'achievement': achievement,
          });
          cleanReason = '$cleanReason\n[COMPLETION_PROOF:$metaJson]';
          await client.from('od_requests').update({
            'reason': cleanReason,
            'updated_at': now.toIso8601String(),
          }).eq('id', odId);
        } catch (_) {}
      }
    }
  }

  // --- Mentor Action: Verify & Approve Certificate ---
  Future<void> mentorVerifyCompletionProof({
    required String odId,
    required bool approve,
    String? remarks,
  }) async {
    final now = DateTime.now();
    final index = _requests.indexWhere((r) => r.id == odId);
    if (index == -1) return;

    final existing = _requests[index];
    final effectiveStatus = approve ? 'verified' : 'rejected';
    final effectiveRemarks = (remarks != null && remarks.trim().isNotEmpty)
        ? remarks.trim()
        : (approve
            ? 'Certificate verified. Official participant / winner record confirmed.'
            : 'Rejected - Certificate proof is invalid, unreadable, or details mismatch.');

    final updated = existing.copyWith(
      completionProofStatus: effectiveStatus,
      completionVerifiedAt: now,
      completionMentorRemarks: effectiveRemarks,
    );

    _requests[index] = updated;
    notifyListeners();

    // 1. Local Cache in SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final meta = {
        'url': updated.completionProofUrl,
        'type': updated.completionProofType,
        'status': effectiveStatus,
        'submittedAt': updated.completionProofSubmittedAt?.toIso8601String(),
        'mentorRemarks': effectiveRemarks,
        'verifiedAt': now.toIso8601String(),
        'achievement': updated.completionAchievement,
      };
      await prefs.setString('completion_proof_$odId', jsonEncode(meta));
    } catch (e) {
      debugPrint('Error caching completion proof review locally: $e');
    }

    // 2. Persist to Supabase
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final payload = {
          'completion_proof_status': effectiveStatus,
          'completion_mentor_remarks': effectiveRemarks,
          'completion_verified_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        };

        String cleanReason = existing.reason;
        if (cleanReason.contains('[COMPLETION_PROOF:')) {
          final sIdx = cleanReason.indexOf('[COMPLETION_PROOF:');
          final eIdx = cleanReason.indexOf(']', sIdx);
          if (eIdx != -1) {
            cleanReason = (cleanReason.substring(0, sIdx) + cleanReason.substring(eIdx + 1)).trim();
          }

        }
        final metaJson = jsonEncode({
          'url': updated.completionProofUrl,
          'type': updated.completionProofType,
          'status': effectiveStatus,
          'submittedAt': updated.completionProofSubmittedAt?.toIso8601String(),
          'mentorRemarks': effectiveRemarks,
          'verifiedAt': now.toIso8601String(),
          'achievement': updated.completionAchievement,
        });
        cleanReason = '$cleanReason\n[COMPLETION_PROOF:$metaJson]';
        payload['reason'] = cleanReason;

        await client
            .from('od_requests')
            .update(payload)
            .eq('id', odId)
            .timeout(const Duration(seconds: 8));
        debugPrint('Successfully verified completion proof in Supabase for $odId: $effectiveStatus');
      } catch (e) {
        debugPrint('Notice in mentorVerifyCompletionProof Supabase: $e');
        try {
          String cleanReason = existing.reason;
          if (cleanReason.contains('[COMPLETION_PROOF:')) {
            final sIdx = cleanReason.indexOf('[COMPLETION_PROOF:');
            final eIdx = cleanReason.indexOf(']', sIdx);
            if (eIdx != -1) {
              cleanReason = (cleanReason.substring(0, sIdx) + cleanReason.substring(eIdx + 1)).trim();
            }

          }

          final metaJson = jsonEncode({
            'url': updated.completionProofUrl,
            'type': updated.completionProofType,
            'status': effectiveStatus,
            'submittedAt': updated.completionProofSubmittedAt?.toIso8601String(),
            'mentorRemarks': effectiveRemarks,
            'verifiedAt': now.toIso8601String(),
            'achievement': updated.completionAchievement,
          });
          cleanReason = '$cleanReason\n[COMPLETION_PROOF:$metaJson]';
          await client.from('od_requests').update({
            'reason': cleanReason,
            'updated_at': now.toIso8601String(),
          }).eq('id', odId);
        } catch (_) {}
      }
    }
  }

  // --- Mentor Action: Explicitly Unblock Student OD Access ---
  Future<void> mentorUnblockStudentAccess({
    required String odId,
    required String reason,
  }) async {
    final now = DateTime.now();
    final index = _requests.indexWhere((r) => r.id == odId);
    if (index == -1) return;

    final existing = _requests[index];
    final unblockReason = reason.trim().isNotEmpty
        ? reason.trim()
        : 'Granted OD application access exemption by mentor.';

    final updated = existing.copyWith(
      isMentorUnblocked: true,
      mentorUnblockReason: unblockReason,
      mentorUnblockedAt: now,
    );

    _requests[index] = updated;
    notifyListeners();

    // 1. Local Cache in SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      final meta = {
        'odId': odId,
        'studentEmail': updated.studentEmail,
        'isMentorUnblocked': true,
        'reason': unblockReason,
        'at': now.toIso8601String(),
      };
      await prefs.setString('mentor_unblock_$odId', jsonEncode(meta));
      final certCache = prefs.getString('completion_proof_$odId');
      if (certCache != null) {
        final Map<String, dynamic> cMeta = jsonDecode(certCache);
        cMeta['isMentorUnblocked'] = true;
        cMeta['mentorUnblockReason'] = unblockReason;
        cMeta['mentorUnblockedAt'] = now.toIso8601String();
        await prefs.setString('completion_proof_$odId', jsonEncode(cMeta));
      }
    } catch (e) {
      debugPrint('Error caching mentor unblock locally: $e');
    }

    // 2. Persist to Supabase
    final client = SupabaseService.client;
    if (client != null) {
      try {
        final payload = {
          'is_mentor_unblocked': true,
          'mentor_unblock_reason': unblockReason,
          'mentor_unblocked_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        };

        String cleanReason = existing.reason;
        if (cleanReason.contains('[COMPLETION_PROOF:')) {
          final sIdx = cleanReason.indexOf('[COMPLETION_PROOF:');
          final eIdx = cleanReason.indexOf(']', sIdx);
          if (eIdx != -1) {
            final jsonStr = cleanReason.substring(sIdx + 18, eIdx);
            try {
              final Map<String, dynamic> cMeta = jsonDecode(jsonStr);
              cMeta['isMentorUnblocked'] = true;
              cMeta['mentorUnblockReason'] = unblockReason;
              cleanReason =
                  '${cleanReason.substring(0, sIdx)}[COMPLETION_PROOF:${jsonEncode(cMeta)}]${cleanReason.substring(eIdx + 1)}';
            } catch (_) {}
          }
        } else {
          final metaJson = jsonEncode({
            'url': updated.completionProofUrl,
            'type': updated.completionProofType,
            'status': updated.completionProofStatus,
            'isMentorUnblocked': true,
            'mentorUnblockReason': unblockReason,
            'mentorUnblockedAt': now.toIso8601String(),
          });
          cleanReason = '$cleanReason\n[COMPLETION_PROOF:$metaJson]';
        }
        payload['reason'] = cleanReason;

        await client
            .from('od_requests')
            .update(payload)
            .eq('id', odId)
            .timeout(const Duration(seconds: 8));
        debugPrint('Successfully persisted mentor unblock in Supabase for $odId');
      } catch (e) {
        debugPrint('Notice in mentorUnblockStudentAccess Supabase: $e');
      }
    }
  }

  // --- Mentor Action: Unblock All Blocking ODs for a Mentee ---
  Future<void> mentorUnblockMenteeByEmail({
    required String studentEmail,
    required String reason,
  }) async {
    final lower = studentEmail.trim().toLowerCase();
    final blockingOds = _requests
        .where((r) =>
            r.studentEmail.trim().toLowerCase() == lower &&
            r.status == OdStatus.approved &&
            r.isBlockingNextOd)
        .toList();

    for (final od in blockingOds) {
      await mentorUnblockStudentAccess(odId: od.id, reason: reason);
    }
  }

  // --- Mentor Action: Block Student OD Access ---
  Future<void> mentorBlockStudentAccess({
    required String odId,
    required String reason,
  }) async {
    final now = DateTime.now();
    final index = _requests.indexWhere((r) => r.id == odId);
    if (index == -1) return;

    final existing = _requests[index];
    final blockReason = reason.trim().isNotEmpty ? reason.trim() : 'Blocked by mentor.';

    final updated = existing.copyWith(
      isMentorUnblocked: false,
      completionProofStatus: 'rejected',
      completionMentorRemarks: blockReason,
    );

    _requests[index] = updated;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mentor_unblock_$odId');
      final certCache = prefs.getString('completion_proof_$odId');
      if (certCache != null) {
        final Map<String, dynamic> cMeta = jsonDecode(certCache);
        cMeta['isMentorUnblocked'] = false;
        cMeta['status'] = 'rejected';
        cMeta['mentorRemarks'] = blockReason;
        await prefs.setString('completion_proof_$odId', jsonEncode(cMeta));
      }
    } catch (_) {}

    final client = SupabaseService.client;
    if (client != null) {
      try {
        await client.from('od_requests').update({
          'is_mentor_unblocked': false,
          'completion_proof_status': 'rejected',
          'completion_mentor_remarks': blockReason,
          'updated_at': now.toIso8601String(),
        }).eq('id', odId);
      } catch (_) {}
    }
  }

  // Single lookup
  OdRequest? getRequestById(String id) {
    try {
      return _requests.firstWhere((r) => r.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Evaluates an OdRequest against the scanned QR payload.
  OdVerificationResult _evaluateRequestAgainstQr(
    OdRequest matched,
    String rawPayload,
    List<String> parts,
    String expectedRoll,
    String expectedName,
  ) {
    if (matched.status != OdStatus.approved) {
      return OdVerificationResult(
        isValid: false,
        statusTitle: 'UNAUTHORIZED PASS STATUS',
        message: 'This application is currently "${matched.status.label}" and has not received final HOD sanction.',
        failureReason: 'OD pass has not been sanctioned by the Head of Department.',
        request: matched,
        rawPayload: rawPayload,
        passId: matched.id,
        studentName: matched.studentName,
        rollNumber: matched.rollNumber,
        eventName: matched.eventName,
        venue: matched.collegeOrVenue,
        dates: '${matched.startDate.day} ${_monthName(matched.startDate.month)} - ${matched.endDate.day} ${_monthName(matched.endDate.month)} (${matched.totalDays} Day${matched.totalDays > 1 ? "s" : ""})',
      );
    }

    if (matched.rollNumber.trim().toLowerCase() != expectedRoll.trim().toLowerCase()) {
      return OdVerificationResult(
        isValid: false,
        statusTitle: 'STUDENT IDENTITY MISMATCH',
        message: 'Student register number does not match official database record (${matched.rollNumber} vs $expectedRoll).',
        failureReason: 'Student identity spoofing or tampering detected.',
        request: matched,
        rawPayload: rawPayload,
        passId: matched.id,
        studentName: matched.studentName,
        rollNumber: matched.rollNumber,
        eventName: matched.eventName,
        venue: matched.collegeOrVenue,
        dates: '${matched.startDate.day} ${_monthName(matched.startDate.month)} - ${matched.endDate.day} ${_monthName(matched.endDate.month)} (${matched.totalDays} Day${matched.totalDays > 1 ? "s" : ""})',
      );
    }

    // Check if dates in QR match database dates (prevents date alteration)
    if (parts.first == 'SRMOD-V2' && parts.length >= 6) {
      final qrStart = parts[4].trim();
      final qrEnd = parts[5].trim();
      final dbStart = matched.startDate.toIso8601String().substring(0, 10);
      final dbEnd = matched.endDate.toIso8601String().substring(0, 10);
      if (qrStart != dbStart || qrEnd != dbEnd) {
        return OdVerificationResult(
          isValid: false,
          statusTitle: 'TAMPERED PASS DATES',
          message: 'The dates encoded in QR do not match the official HOD sanction dates.',
          failureReason: 'Date alteration detected.',
          request: matched,
          rawPayload: rawPayload,
          passId: matched.id,
          studentName: matched.studentName,
          rollNumber: matched.rollNumber,
          eventName: matched.eventName,
          venue: matched.collegeOrVenue,
          dates: '$dbStart to $dbEnd',
        );
      }
    }

    // Check if the pass validity period has concluded
    if (matched.isExpired) {
      final endFormatted = '${matched.endDate.day} ${_monthName(matched.endDate.month)} ${matched.endDate.year}';
      return OdVerificationResult(
        isValid: false,
        isExpired: true,
        statusTitle: 'OFFICIAL OD PASS EXPIRED',
        message: 'This official pass was authentic and sanctioned by HOD, but its validity concluded on $endFormatted. Expired passes cannot be used for attendance or gate exit.',
        failureReason: 'Pass validity period has concluded.',
        request: matched,
        rawPayload: rawPayload,
        passId: matched.id,
        studentName: matched.studentName,
        rollNumber: matched.rollNumber,
        eventName: matched.eventName,
        venue: matched.collegeOrVenue,
        dates: matched.dateDisplay,
      );
    }

    return OdVerificationResult(
      isValid: true,
      statusTitle: 'OFFICIAL OD PASS VERIFIED',
      message: 'Official CSE Department On-Duty Pass is genuine, cryptographically authenticated, and sanctioned by HOD Dr.S.Kanaga Suba Raja.',
      request: matched,
      rawPayload: rawPayload,
      passId: matched.id,
      studentName: matched.studentName,
      rollNumber: matched.rollNumber,
      eventName: matched.eventName,
      venue: matched.collegeOrVenue,
      dates: '${matched.startDate.day} ${_monthName(matched.startDate.month)} - ${matched.endDate.day} ${_monthName(matched.endDate.month)} (${matched.totalDays} Day${matched.totalDays > 1 ? "s" : ""})',
    );
  }

  /// Validates a scanned QR payload from an Official Digital OD Pass.
  /// Returns OdVerificationResult with complete authenticity analysis.
  OdVerificationResult verifyOdPassQr(String rawPayload) {
    final trimmed = rawPayload.trim();
    if (trimmed.isEmpty) {
      return const OdVerificationResult(
        isValid: false,
        statusTitle: 'EMPTY QR CODE',
        message: 'The scanned QR code is empty or unreadable.',
        failureReason: 'No data encoded in QR matrix.',
        rawPayload: '',
      );
    }

    final parts = trimmed.split('|');
    final hasSanctionMarker = trimmed.contains('SANCTIONED_BY_HOD_CSE');

    if (!hasSanctionMarker) {
      return OdVerificationResult(
        isValid: false,
        statusTitle: 'FAKE / FORGED QR CODE',
        message: 'The QR data lacks the official HOD cryptographic sanction seal (SANCTIONED_BY_HOD_CSE).',
        failureReason: 'Missing or tampered department digital signature.',
        rawPayload: trimmed,
      );
    }

    // Modern V2 Cryptographically Signed Payload
    if (parts.first == 'SRMOD-V2') {
      if (parts.length != 9) {
        return OdVerificationResult(
          isValid: false,
          statusTitle: 'CORRUPTED / TAMPERED PASS',
          message: 'The QR data structure has been altered or corrupted.',
          failureReason: 'Invalid payload structure.',
          rawPayload: trimmed,
        );
      }

      // 1. Cryptographic HMAC-SHA256 signature verification
      final isSigValid = OdSecurityService.verifySignature(parts);
      if (!isSigValid) {
        return OdVerificationResult(
          isValid: false,
          statusTitle: 'FORGED / AI-MODIFIED QR CODE',
          message: 'Cryptographic HMAC signature is invalid. This pass was edited or generated outside official SRM systems (e.g. via ChatGPT, Gemini, or image editors).',
          failureReason: 'Cryptographic signature mismatch - unauthorized modification detected.',
          rawPayload: trimmed,
        );
      }

      final passId = parts[1].trim();
      final rollNumber = parts[2].trim();
      final studentName = parts[3].trim();

      // 2. Database record check
      final matched = getRequestById(passId);
      if (matched != null) {
        return _evaluateRequestAgainstQr(matched, trimmed, parts, rollNumber, studentName);
      }

      return OdVerificationResult(
        isValid: false,
        statusTitle: 'UNREGISTERED PASS IDENTIFIER',
        message: 'Pass ID "$passId" does not exist in SRMIST CSE database.',
        failureReason: 'Unregistered or counterfeit pass identifier.',
        rawPayload: trimmed,
        passId: passId,
        studentName: studentName,
        rollNumber: rollNumber,
      );
    }

    // Legacy V1 Format compatibility
    if (parts.length >= 4) {
      final passId = parts[0].trim();
      final rollNumber = parts[1].trim();
      final studentName = parts[2].trim();

      final matched = getRequestById(passId);
      if (matched != null) {
        return _evaluateRequestAgainstQr(matched, trimmed, parts, rollNumber, studentName);
      }

      return OdVerificationResult(
        isValid: false,
        statusTitle: 'UNREGISTERED PASS IDENTIFIER',
        message: 'Pass ID "$passId" does not exist in SRMIST CSE database.',
        failureReason: 'Unregistered or counterfeit pass identifier.',
        rawPayload: trimmed,
        passId: passId,
        studentName: studentName,
        rollNumber: rollNumber,
      );
    }

    return OdVerificationResult(
      isValid: false,
      statusTitle: 'INVALID QR FORMAT',
      message: 'Scanned QR code does not conform to CSE OD Pass standards.',
      failureReason: 'Unrecognized format structure.',
      rawPayload: trimmed,
    );
  }

  /// Asynchronously verifies a scanned QR payload, querying Supabase backend if not cached locally.
  Future<OdVerificationResult> verifyOdPassQrAsync(String rawPayload) async {
    final localResult = verifyOdPassQr(rawPayload);
    if (localResult.isValid) return localResult;

    // If local verification failed due to unregistered ID in cache, check Supabase
    if (localResult.statusTitle == 'UNREGISTERED PASS IDENTIFIER') {
      final trimmed = rawPayload.trim();
      final parts = trimmed.split('|');
      String passId = '';
      String rollNumber = '';
      String studentName = '';

      if (parts.first == 'SRMOD-V2' && parts.length == 9) {
        passId = parts[1].trim();
        rollNumber = parts[2].trim();
        studentName = parts[3].trim();
      } else if (parts.length >= 4) {
        passId = parts[0].trim();
        rollNumber = parts[1].trim();
        studentName = parts[2].trim();
      }

      final client = SupabaseService.client;
      if (client != null && passId.isNotEmpty) {
        try {
          final res = await client.from('od_requests').select().eq('id', passId).maybeSingle();
          if (res != null) {
            final req = OdRequest.fromSupabase(res);
            return _evaluateRequestAgainstQr(req, trimmed, parts, rollNumber, studentName);
          }

        } catch (_) {}
      }
    }

    return localResult;
  }

  /// Sample genuine QR payload for instant mentor testing
  String getSampleValidQrPayload() {
    final approved = _requests.where((r) => r.status == OdStatus.approved).toList();
    if (approved.isNotEmpty) {
      final req = approved.first;
      return req.approvalQrPayload.isNotEmpty
          ? req.approvalQrPayload
          : OdSecurityService.generateSignedQrPayload(
              passId: req.id,
              rollNumber: req.rollNumber,
              studentName: req.studentName,
              startDate: req.startDate,
              endDate: req.endDate,
              actionTime: req.hodReviewedAt ?? req.appliedAt,
            );
    }
    return OdSecurityService.generateSignedQrPayload(
      passId: 'OD-CSE-2026-0042',
      rollNumber: 'RA2511003050157',
      studentName: 'Aasip Khan',
      startDate: DateTime(2026, 3, 20),
      endDate: DateTime(2026, 3, 22),
      actionTime: DateTime(2026, 3, 19, 14, 30),
    );
  }

  /// Sample fake/tampered QR payload for instant mentor testing
  String getSampleFakeQrPayload() {
    return 'SRMOD-V2|OD-CSE-2026-0042|RA2511003050157|AI_FORGED_STUDENT|2026-03-20|2026-03-22|SANCTIONED_BY_HOD_CSE|1743456000000|0000ffff0000ffff';
  }

  String _monthName(int month) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }
}

class OdVerificationResult {
  final bool isValid;
  final bool isExpired;
  final String statusTitle;
  final String message;
  final String? failureReason;
  final OdRequest? request;
  final String rawPayload;
  final String? passId;
  final String? studentName;
  final String? rollNumber;
  final String? eventName;
  final String? venue;
  final String? dates;

  const OdVerificationResult({
    required this.isValid,
    this.isExpired = false,
    required this.statusTitle,
    required this.message,
    this.failureReason,
    this.request,
    required this.rawPayload,
    this.passId,
    this.studentName,
    this.rollNumber,
    this.eventName,
    this.venue,
    this.dates,
  });
}
