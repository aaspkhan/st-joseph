import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/od_security_service.dart';
import '../services/supabase_service.dart';
import 'srm_directory.dart';

enum UserRole {
  student,
  mentor,
  hod,
}

enum OdCategory {
  hackathon,
  symposium,
  workshop,
  paperPresentation,
  sports,
  internship,
  cultural,
  specialAssignment,
  generalLeave,
  other,
}

extension OdCategoryExtension on OdCategory {
  String get label {
    switch (this) {
      case OdCategory.hackathon:
        return 'Technical Hackathon / Coding';
      case OdCategory.symposium:
        return 'Technical Symposium';
      case OdCategory.workshop:
        return 'Workshop / Bootcamp';
      case OdCategory.paperPresentation:
        return 'Paper Presentation / Conference';
      case OdCategory.sports:
        return 'Sports & Athletics';
      case OdCategory.internship:
        return 'Internship / Industrial Visit';
      case OdCategory.cultural:
        return 'Cultural & Fine Arts';
      case OdCategory.specialAssignment:
        return 'Department / College Duty';
      case OdCategory.generalLeave:
        return 'General Leave (Non-OD)';
      case OdCategory.other:
        return 'Other';
    }
  }

  String get shortLabel {
    switch (this) {
      case OdCategory.hackathon:
        return 'Hackathon';
      case OdCategory.symposium:
        return 'Symposium';
      case OdCategory.workshop:
        return 'Workshop';
      case OdCategory.paperPresentation:
        return 'Conference';
      case OdCategory.sports:
        return 'Sports';
      case OdCategory.internship:
        return 'Internship';
      case OdCategory.cultural:
        return 'Cultural';
      case OdCategory.specialAssignment:
        return 'Duty';
      case OdCategory.generalLeave:
        return 'General Leave';
      case OdCategory.other:
        return 'Other';
    }
  }

  IconData get icon {
    switch (this) {
      case OdCategory.hackathon:
        return Icons.terminal_rounded;
      case OdCategory.symposium:
        return Icons.lightbulb_rounded;
      case OdCategory.workshop:
        return Icons.build_circle_rounded;
      case OdCategory.paperPresentation:
        return Icons.article_rounded;
      case OdCategory.sports:
        return Icons.sports_basketball_rounded;
      case OdCategory.internship:
        return Icons.business_center_rounded;
      case OdCategory.cultural:
        return Icons.theater_comedy_rounded;
      case OdCategory.specialAssignment:
        return Icons.verified_user_rounded;
      case OdCategory.generalLeave:
        return Icons.event_busy_rounded;
      case OdCategory.other:
        return Icons.category_rounded;
    }
  }

  Color get color {
    switch (this) {
      case OdCategory.hackathon:
        return const Color(0xFF6366F1); // Indigo
      case OdCategory.symposium:
        return const Color(0xFF0EA5E9); // Sky
      case OdCategory.workshop:
        return const Color(0xFFF59E0B); // Amber
      case OdCategory.paperPresentation:
        return const Color(0xFF8B5CF6); // Purple
      case OdCategory.sports:
        return const Color(0xFF10B981); // Emerald
      case OdCategory.internship:
        return const Color(0xFF0284C7); // Blue
      case OdCategory.cultural:
        return const Color(0xFFEC4899); // Pink
      case OdCategory.specialAssignment:
        return const Color(0xFF64748B); // Slate
      case OdCategory.generalLeave:
        return const Color(0xFF2563EB); // Royal Blue
      case OdCategory.other:
        return const Color(0xFF0D9488); // Teal
    }
  }
}

enum OdSession {
  fullDay,
  forenoon,
  afternoon,
}

extension OdSessionExtension on OdSession {
  String get label {
    switch (this) {
      case OdSession.fullDay:
        return 'Full Day';
      case OdSession.forenoon:
        return 'Forenoon (FN)';
      case OdSession.afternoon:
        return 'Afternoon (AN)';
    }
  }
}

enum OdStatus {
  pendingMentor,
  rejectedMentor,
  pendingHod,
  rejectedHod,
  approved,
}

extension OdStatusExtension on OdStatus {
  String get label {
    switch (this) {
      case OdStatus.pendingMentor:
        return 'Pending Mentor Review';
      case OdStatus.rejectedMentor:
        return 'Rejected by Mentor';
      case OdStatus.pendingHod:
        return 'Pending HOD Approval';
      case OdStatus.rejectedHod:
        return 'Rejected by HOD';
      case OdStatus.approved:
        return 'OD Approved (Pass Issued)';
    }
  }

  String get shortLabel {
    switch (this) {
      case OdStatus.pendingMentor:
        return 'Pending Mentor';
      case OdStatus.rejectedMentor:
        return 'Declined';
      case OdStatus.pendingHod:
        return 'Pending HOD';
      case OdStatus.rejectedHod:
        return 'Declined';
      case OdStatus.approved:
        return 'Pass Issued';
    }
  }

  Color get color {
    switch (this) {
      case OdStatus.pendingMentor:
        return const Color(0xFFF59E0B); // Amber
      case OdStatus.rejectedMentor:
        return const Color(0xFFEF4444); // Red
      case OdStatus.pendingHod:
        return const Color(0xFF3B82F6); // Blue
      case OdStatus.rejectedHod:
        return const Color(0xFFDC2626); // Dark red
      case OdStatus.approved:
        return const Color(0xFF10B981); // Green
    }
  }

  IconData get icon {
    switch (this) {
      case OdStatus.pendingMentor:
        return Icons.hourglass_top_rounded;
      case OdStatus.rejectedMentor:
        return Icons.cancel_rounded;
      case OdStatus.pendingHod:
        return Icons.supervisor_account_rounded;
      case OdStatus.rejectedHod:
        return Icons.block_rounded;
      case OdStatus.approved:
        return Icons.check_circle_rounded;
    }
  }
}

class UserProfile {
  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String rollNumber; // SRM Register Number e.g. RA2511003050157
  final String department; // "Computer Science & Engineering"
  final String yearSection; // "II Year - CSE C"
  final int year; // 1, 2, 3, 4
  final int semester; // 1 to 8 (e.g. 3)
  final String section; // 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'
  final int batchNumber; // 1 or 2
  final String mentorName;
  final String mentorId;
  final String mentorEmail;
  final double attendancePercentage;
  final String avatarInitials;
  final String cabin;

  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.rollNumber = '',
    this.department = 'Computer Science & Engineering',
    this.yearSection = '',
    this.year = 2,
    this.semester = 3,
    this.section = 'C',
    this.batchNumber = 1,
    this.mentorName = '',
    this.mentorId = '',
    this.mentorEmail = '',
    this.attendancePercentage = 85.0,
    required this.avatarInitials,
    this.cabin = '',
  });

  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    UserRole? role,
    String? rollNumber,
    String? department,
    String? yearSection,
    int? year,
    int? semester,
    String? section,
    int? batchNumber,
    String? mentorName,
    String? mentorId,
    String? mentorEmail,
    double? attendancePercentage,
    String? avatarInitials,
    String? cabin,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      rollNumber: rollNumber ?? this.rollNumber,
      department: department ?? this.department,
      yearSection: yearSection ?? this.yearSection,
      year: year ?? this.year,
      semester: semester ?? this.semester,
      section: section ?? this.section,
      batchNumber: batchNumber ?? this.batchNumber,
      mentorName: mentorName ?? this.mentorName,
      mentorId: mentorId ?? this.mentorId,
      mentorEmail: mentorEmail ?? this.mentorEmail,
      attendancePercentage: attendancePercentage ?? this.attendancePercentage,
      avatarInitials: avatarInitials ?? this.avatarInitials,
      cabin: cabin ?? this.cabin,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role.name,
      'rollNumber': rollNumber,
      'department': department,
      'yearSection': yearSection,
      'year': year,
      'semester': semester,
      'section': section,
      'batchNumber': batchNumber,
      'mentorName': mentorName,
      'mentorId': mentorId,
      'mentorEmail': mentorEmail,
      'attendancePercentage': attendancePercentage,
      'avatarInitials': avatarInitials,
      'cabin': cabin,
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    UserRole parsedRole = UserRole.student;
    final roleStr = json['role']?.toString();
    if (roleStr == 'hod') {
      parsedRole = UserRole.hod;
    } else if (roleStr == 'mentor') {
      parsedRole = UserRole.mentor;
    }

    return UserProfile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: parsedRole,
      rollNumber: json['rollNumber']?.toString() ?? '',
      department: json['department']?.toString() ?? 'Computer Science & Engineering',
      yearSection: json['yearSection']?.toString() ?? '',
      year: (json['year'] as num?)?.toInt() ?? 2,
      semester: (json['semester'] as num?)?.toInt() ?? 3,
      section: json['section']?.toString() ?? 'C',
      batchNumber: (json['batchNumber'] as num?)?.toInt() ?? 1,
      mentorName: json['mentorName']?.toString() ?? '',
      mentorId: json['mentorId']?.toString() ?? '',
      mentorEmail: json['mentorEmail']?.toString() ?? '',
      attendancePercentage: (json['attendancePercentage'] as num?)?.toDouble() ?? 85.0,
      avatarInitials: json['avatarInitials']?.toString() ?? 'SR',
      cabin: json['cabin']?.toString() ?? '',
    );
  }
}

class OdRequest {
  final String id; // e.g. "OD-CSE-2026-0042"
  final String studentId;
  final String studentName;
  final String studentEmail;
  final String rollNumber;
  final String yearSection;
  final String department;
  final int year;
  final int semester;
  final String section;
  final int batchNumber;
  final double studentAttendance;

  final String mentorId;
  final String mentorName;
  final String mentorEmail;

  final OdCategory category;
  final String? customCategory;
  final String eventName;
  final String collegeOrVenue;
  final DateTime startDate;
  final DateTime endDate;
  final OdSession session;
  final String reason;
  final String attachedProofName;

  final OdStatus status;
  final DateTime appliedAt;

  final DateTime? mentorReviewedAt;
  final String? mentorRemarks;

  final DateTime? hodReviewedAt;
  final String? hodRemarks;

  final String approvalQrPayload;

  // Post-Event Completion Proof / Certificate fields
  final String? completionProofUrl;
  final String? completionProofType; // e.g., 'Participant Certificate', 'Winner / Prize Certificate'
  final String completionProofStatus; // 'none', 'submitted', 'verified', 'rejected'
  final DateTime? completionProofSubmittedAt;
  final String? completionMentorRemarks;
  final DateTime? completionVerifiedAt;
  final String? completionAchievement; // e.g., '1st Place Winner', 'Finalist'
  final bool isMentorUnblocked; // true if mentor granted explicit unblock override
  final String? mentorUnblockReason;
  final DateTime? mentorUnblockedAt;
  final String? parentName;
  final String? parentPhone;

  const OdRequest({
    required this.id,
    required this.studentId,
    required this.studentName,
    this.studentEmail = '',
    required this.rollNumber,
    required this.yearSection,
    this.department = 'Computer Science & Engineering',
    this.year = 2,
    this.semester = 3,
    this.section = 'A',
    this.batchNumber = 1,
    required this.studentAttendance,
    required this.mentorId,
    required this.mentorName,
    this.mentorEmail = '',
    required this.category,
    this.customCategory,
    required this.eventName,
    required this.collegeOrVenue,
    required this.startDate,
    required this.endDate,
    required this.session,
    required this.reason,
    this.attachedProofName = 'Invitation_Brochure.pdf',
    required this.status,
    required this.appliedAt,
    this.mentorReviewedAt,
    this.mentorRemarks,
    this.hodReviewedAt,
    this.hodRemarks,
    required this.approvalQrPayload,
    this.completionProofUrl,
    this.completionProofType,
    this.completionProofStatus = 'none',
    this.completionProofSubmittedAt,
    this.completionMentorRemarks,
    this.completionVerifiedAt,
    this.completionAchievement,
    this.isMentorUnblocked = false,
    this.mentorUnblockReason,
    this.mentorUnblockedAt,
    this.parentName,
    this.parentPhone,
  });

  int get totalDays {
    final diff = endDate.difference(startDate).inDays + 1;
    return diff > 0 ? diff : 1;
  }

  /// Category & Scope helpers
  bool get isHackathon => category == OdCategory.hackathon;
  bool get isSports => category == OdCategory.sports;
  bool get isSymposium => category == OdCategory.symposium;
  bool get isWorkshop => category == OdCategory.workshop;
  bool get isPaperPresentation => category == OdCategory.paperPresentation;
  bool get isGeneralLeave => category == OdCategory.generalLeave;

  bool get isInternal =>
      (customCategory?.toLowerCase().contains('internal') ?? false) ||
      (reason.toLowerCase().contains('internal event') || reason.toLowerCase().contains('[internal]'));

  bool get isExternal =>
      (customCategory?.toLowerCase().contains('external') ?? false) ||
      (reason.toLowerCase().contains('external event') || reason.toLowerCase().contains('[external]')) ||
      (!isInternal && (customCategory?.toLowerCase().contains('external') ?? false));

  String get eventScopeLabel => isInternal ? 'Internal' : (isExternal ? 'External' : '');

  bool get isInternalHackathon => isHackathon && isInternal;
  bool get isExternalHackathon => isHackathon && (isExternal || !isInternal);

  String get effectiveCategoryDisplay {
    if (customCategory != null && customCategory!.trim().isNotEmpty) {
      return customCategory!.trim();
    }
    return category.label;
  }

  String get yearRoman {
    final yr = year > 0 ? year : 2;
    return yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
  }

  String get formattedYearSection {
    final yr = year > 0 ? year : 2;
    final sec = section.isNotEmpty ? section.trim().toUpperCase() : 'A';
    final roman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
    return '$roman Year - CSE $sec';
  }

  DateTime get endOfDay {
    return DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999);
  }

  /// Returns true if the scheduled date for this OD has concluded.
  bool get isDateOver {
    return DateTime.now().isAfter(endOfDay);
  }

  /// An issued pass is expired when approved and its scheduled date is over.
  bool get isExpired {
    return status == OdStatus.approved && isDateOver;
  }

  /// Post-event certificate is required for approved ODs once the scheduled date is over
  bool get isCertificateRequired {
    return category != OdCategory.generalLeave && status == OdStatus.approved && isDateOver;
  }

  /// True if the student has submitted proof of participation or winner certificate
  bool get isCertificateSubmitted {
    return completionProofStatus == 'submitted' || completionProofStatus == 'verified';
  }

  /// True if faculty mentor has verified and approved the certificate
  bool get isCertificateVerified {
    return completionProofStatus == 'verified';
  }

  /// True if certificate is submitted and awaiting mentor verification
  bool get isCertificatePendingReview {
    return completionProofStatus == 'submitted';
  }

  /// True if mentor rejected the certificate requiring re-upload
  bool get isCertificateRejected {
    return completionProofStatus == 'rejected';
  }

  /// Strict Institutional Rule:
  /// Once an approved OD's date concludes, the student must upload their participant or winner proof.
  /// The student is BLOCKED from applying for the next OD until their mentor verifies the proof,
  /// or unless the mentor has explicitly granted an unblock override!
  bool get isBlockingNextOd {
    if (!isCertificateRequired) return false;
    if (isMentorUnblocked) return false;
    return !isCertificateVerified;
  }

  /// Strict 24-hour deadline from OD event conclusion to upload certificate
  DateTime get certificateDeadline {
    return endOfDay.add(const Duration(hours: 24));
  }

  /// True if 24 hours have elapsed without uploading participant/winner proof
  bool get isCertificateOverdue {
    return isCertificateRequired && !isCertificateSubmitted && !isMentorUnblocked && DateTime.now().isAfter(certificateDeadline);
  }

  /// Time remaining until 24-hour post-event deadline
  Duration get certificateRemainingTime {
    return certificateDeadline.difference(DateTime.now());
  }

  /// Human-friendly display of certificate time remaining or overdue duration
  String get certificateRemainingTimeDisplay {
    if (isCertificateOverdue) {
      final diff = DateTime.now().difference(certificateDeadline);
      final hours = diff.inHours;
      final days = diff.inDays;
      if (days > 0) {
        return 'Overdue by ${days}d ${hours % 24}h';
      }
      return 'Overdue by ${hours > 0 ? '$hours' : '1'}h';
    }
    final rem = certificateRemainingTime;
    if (rem.isNegative) return 'Deadline expired';
    final hours = rem.inHours;
    final mins = rem.inMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${mins}m remaining';
    }
    return '${mins}m remaining';
  }

  /// Public URL for the completion certificate
  String? get resolvedCompletionProofUrl {
    if (completionProofUrl == null || completionProofUrl!.trim().isEmpty) return null;
    return resolveSingleProofUrl(completionProofUrl!) ?? (completionProofUrl!.startsWith('http') ? completionProofUrl : null);
  }

  /// Whether the completion certificate is an image format
  bool get isCompletionProofImage {
    if (completionProofUrl == null || completionProofUrl!.isEmpty) return false;
    return isItemImage(completionProofUrl!);
  }

  /// Clean display label for completion certificate
  String get completionProofDisplayTitle {
    if (completionProofType != null && completionProofType!.trim().isNotEmpty) {
      return completionProofType!.trim();
    }
    return 'Participation Certificate';
  }

  /// Formatted date display for notifications and summaries
  String get dateDisplay {
    final startStr = '${startDate.day.toString().padLeft(2, '0')}/${startDate.month.toString().padLeft(2, '0')}/${startDate.year}';
    final endStr = '${endDate.day.toString().padLeft(2, '0')}/${endDate.month.toString().padLeft(2, '0')}/${endDate.year}';
    return (startDate.year == endDate.year && startDate.month == endDate.month && startDate.day == endDate.day)
        ? startStr
        : '$startStr - $endStr';
  }

  /// List of raw proof items (splits by '||' for multiple attached proofs)
  List<String> get proofItems {
    final trimmed = attachedProofName.trim();
    if (trimmed.isEmpty) return const [];
    if (trimmed.contains('||')) {
      return trimmed.split('||').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    return [trimmed];
  }

  /// Total count of attached proofs
  int get proofCount => proofItems.length;

  /// Helper to resolve a single proof item to a public Supabase or HTTP URL
  static String? resolveSingleProofUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.contains('proofs/')) {
      final client = SupabaseService.client;
      if (client != null) {
        final cleanPath = trimmed.startsWith('od-proofs/')
            ? trimmed.replaceFirst('od-proofs/', '')
            : trimmed;
        return client.storage.from('od-proofs').getPublicUrl(cleanPath);
      }
    }
    return null;
  }

  /// List of all resolved public URLs for attached proofs
  List<String> get resolvedProofUrls {
    final urls = <String>[];
    for (final item in proofItems) {
      final url = resolveSingleProofUrl(item);
      if (url != null && url.isNotEmpty) {
        urls.add(url);
      }
    }
    return urls;
  }

  /// Public URL for the primary attached proof (for backwards compatibility)
  String? get resolvedProofUrl => resolvedProofUrls.isNotEmpty ? resolvedProofUrls.first : null;

  /// Whether at least one valid online proof URL exists
  bool get hasValidProofUrl => resolvedProofUrls.isNotEmpty;

  /// Whether a specific proof item or URL is an image format (PNG, JPG, JPEG, WEBP)
  static bool isItemImage(String pathOrUrl) {
    final lower = pathOrUrl.toLowerCase();
    return lower.contains('.png') ||
        lower.contains('.jpg') ||
        lower.contains('.jpeg') ||
        lower.contains('.webp');
  }

  /// Whether the attached proof is an image format (PNG, JPG, JPEG, WEBP)
  bool get isProofImage {
    if (proofItems.isEmpty) return false;
    return isItemImage(proofItems.first);
  }

  /// Clean display filename for any individual proof item
  static String formatProofTitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Proof Document';
    final url = resolveSingleProofUrl(trimmed) ?? (trimmed.startsWith('http') ? trimmed : null);
    if (url != null) {
      final uri = Uri.tryParse(url);
      if (uri != null && uri.pathSegments.isNotEmpty) {
        final lastSeg = Uri.decodeComponent(uri.pathSegments.last);
        final clean = lastSeg.replaceFirst(RegExp(r'^[A-Za-z0-9]+_\d+_'), '');
        return clean.isNotEmpty ? clean : lastSeg;
      }
    }
    return trimmed;
  }

  /// Human-friendly display filename extracted from URL or local name
  String get proofDisplayTitle {
    final items = proofItems;
    if (items.isEmpty) return 'No proof attached';
    if (items.length > 1) {
      return '${items.length} Supporting Proofs Attached';
    }
    return formatProofTitle(items.first);
  }

  OdRequest copyWith({
    String? id,
    String? studentId,
    String? studentName,
    String? studentEmail,
    String? rollNumber,
    String? yearSection,
    String? department,
    int? year,
    int? semester,
    String? section,
    int? batchNumber,
    double? studentAttendance,
    String? mentorId,
    String? mentorName,
    String? mentorEmail,
    OdCategory? category,
    String? customCategory,
    String? eventName,
    String? collegeOrVenue,
    DateTime? startDate,
    DateTime? endDate,
    OdSession? session,
    String? reason,
    String? attachedProofName,
    OdStatus? status,
    DateTime? appliedAt,
    DateTime? mentorReviewedAt,
    String? mentorRemarks,
    DateTime? hodReviewedAt,
    String? hodRemarks,
    String? approvalQrPayload,
    String? completionProofUrl,
    String? completionProofType,
    String? completionProofStatus,
    DateTime? completionProofSubmittedAt,
    String? completionMentorRemarks,
    DateTime? completionVerifiedAt,
    String? completionAchievement,
    bool? isMentorUnblocked,
    String? mentorUnblockReason,
    DateTime? mentorUnblockedAt,
    String? parentName,
    String? parentPhone,
  }) {
    return OdRequest(
      id: id ?? this.id,
      studentId: studentId ?? this.studentId,
      studentName: studentName ?? this.studentName,
      studentEmail: studentEmail ?? this.studentEmail,
      rollNumber: rollNumber ?? this.rollNumber,
      yearSection: yearSection ?? this.yearSection,
      department: department ?? this.department,
      year: year ?? this.year,
      semester: semester ?? this.semester,
      section: section ?? this.section,
      batchNumber: batchNumber ?? this.batchNumber,
      studentAttendance: studentAttendance ?? this.studentAttendance,
      mentorId: mentorId ?? this.mentorId,
      mentorName: mentorName ?? this.mentorName,
      mentorEmail: mentorEmail ?? this.mentorEmail,
      category: category ?? this.category,
      customCategory: customCategory ?? this.customCategory,
      eventName: eventName ?? this.eventName,
      collegeOrVenue: collegeOrVenue ?? this.collegeOrVenue,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      session: session ?? this.session,
      reason: reason ?? this.reason,
      attachedProofName: attachedProofName ?? this.attachedProofName,
      status: status ?? this.status,
      appliedAt: appliedAt ?? this.appliedAt,
      mentorReviewedAt: mentorReviewedAt ?? this.mentorReviewedAt,
      mentorRemarks: mentorRemarks ?? this.mentorRemarks,
      hodReviewedAt: hodReviewedAt ?? this.hodReviewedAt,
      hodRemarks: hodRemarks ?? this.hodRemarks,
      approvalQrPayload: approvalQrPayload ?? this.approvalQrPayload,
      completionProofUrl: completionProofUrl ?? this.completionProofUrl,
      completionProofType: completionProofType ?? this.completionProofType,
      completionProofStatus: completionProofStatus ?? this.completionProofStatus,
      completionProofSubmittedAt: completionProofSubmittedAt ?? this.completionProofSubmittedAt,
      completionMentorRemarks: completionMentorRemarks ?? this.completionMentorRemarks,
      completionVerifiedAt: completionVerifiedAt ?? this.completionVerifiedAt,
      completionAchievement: completionAchievement ?? this.completionAchievement,
      isMentorUnblocked: isMentorUnblocked ?? this.isMentorUnblocked,
      mentorUnblockReason: mentorUnblockReason ?? this.mentorUnblockReason,
      mentorUnblockedAt: mentorUnblockedAt ?? this.mentorUnblockedAt,
      parentName: parentName ?? this.parentName,
      parentPhone: parentPhone ?? this.parentPhone,
    );
  }

  factory OdRequest.fromSupabase(Map<String, dynamic> row) {
    final id = row['id']?.toString() ?? '';
    final studentId = row['student_id']?.toString() ?? '';
    final studentName = row['student_name']?.toString() ?? 'Student';
    final studentEmail = row['student_email']?.toString() ?? '';
    final regNo = (row['register_number'] ?? row['roll_number'])?.toString() ?? '';
    final dept = row['department']?.toString() ?? 'Computer Science & Engineering';
    final yr = (row['year'] as num?)?.toInt() ?? 2;
    final sem = (row['semester'] as num?)?.toInt() ?? (yr == 2 ? 3 : (yr * 2) - 1);
    final sec = (row['section'] ?? 'A').toString().toUpperCase().trim();
    final batch = (row['batch_number'] as num?)?.toInt() ?? 1;
    final yearRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
    final yearSec = '$yearRoman Year - CSE $sec';

    final mentorEmail = (row['mentor_email'] ?? '').toString().trim();
    final matchedMentor = SrmDirectory.allMentors.firstWhere(
      (m) => mentorEmail.isNotEmpty && m.email.toLowerCase() == mentorEmail.toLowerCase(),
      orElse: () => SrmDirectory.getMentorFor(year: yr, section: sec, batchNumber: batch),
    );

    final catStr = row['category']?.toString();
    final cat = parseOdCategory(catStr);
    String? customCategory;
    if (catStr != null && catStr.toLowerCase().startsWith('other:')) {
      customCategory = catStr.substring(6).trim();
    } else if (catStr != null &&
        (catStr.toLowerCase().contains('internal') ||
            catStr.toLowerCase().contains('external'))) {
      customCategory = catStr.trim();
    } else if (cat == OdCategory.other && catStr != null && catStr.trim().isNotEmpty && catStr.trim().toLowerCase() != 'other') {
      customCategory = catStr.trim();
    }

    final startDate = DateTime.tryParse(row['from_date']?.toString() ?? '') ?? DateTime.now();
    final endDate = DateTime.tryParse(row['to_date']?.toString() ?? '') ?? startDate;
    final appliedAt = DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now();

    final statusStr = row['status']?.toString();
    final status = parseOdStatus(statusStr);

    final mentorReviewedAt = DateTime.tryParse(row['mentor_action_at']?.toString() ?? '');
    final mentorRemarks = row['mentor_remarks']?.toString();

    final hodReviewedAt = DateTime.tryParse(row['hod_action_at']?.toString() ?? '');
    final hodRemarks = row['hod_remarks']?.toString();

    final rawReason = row['reason']?.toString() ?? '';
    String reasonText = rawReason;
    String venueText = '';

    // Extract completion proof from direct columns or fallback [COMPLETION_PROOF:{...}] tag in reason
    String? compProofUrl = row['completion_proof_url']?.toString();
    String? compProofType = row['completion_proof_type']?.toString();
    String compProofStatus = row['completion_proof_status']?.toString() ?? 'none';
    DateTime? compProofSubmittedAt = DateTime.tryParse(row['completion_proof_submitted_at']?.toString() ?? '');
    String? compMentorRemarks = row['completion_mentor_remarks']?.toString();
    DateTime? compVerifiedAt = DateTime.tryParse(row['completion_verified_at']?.toString() ?? '');
    String? compAchievement = row['completion_achievement']?.toString();
    bool isMentorUnblocked = row['is_mentor_unblocked'] == true;
    String? mentorUnblockReason = row['mentor_unblock_reason']?.toString();
    DateTime? mentorUnblockedAt = DateTime.tryParse(row['mentor_unblocked_at']?.toString() ?? '');

    if (reasonText.contains('[COMPLETION_PROOF:')) {
      final startIdx = reasonText.indexOf('[COMPLETION_PROOF:') + 18;
      final endIdx = reasonText.indexOf(']', startIdx);
      if (endIdx != -1) {
        final jsonStr = reasonText.substring(startIdx, endIdx);
        try {
          final Map<String, dynamic> meta = jsonDecode(jsonStr);
          compProofUrl ??= meta['url']?.toString();
          compProofType ??= meta['type']?.toString();
          if (compProofStatus == 'none' && meta['status'] != null) {
            compProofStatus = meta['status'].toString();
          }
          compProofSubmittedAt ??= DateTime.tryParse(meta['submittedAt']?.toString() ?? '');
          compMentorRemarks ??= meta['mentorRemarks']?.toString();
          compVerifiedAt ??= DateTime.tryParse(meta['verifiedAt']?.toString() ?? '');
          compAchievement ??= meta['achievement']?.toString();
          if (meta['isMentorUnblocked'] == true) {
            isMentorUnblocked = true;
          }
          mentorUnblockReason ??= meta['mentorUnblockReason']?.toString() ?? meta['unblockReason']?.toString();
          mentorUnblockedAt ??= DateTime.tryParse(meta['mentorUnblockedAt']?.toString() ?? '');
        } catch (_) {}
        reasonText = (reasonText.substring(0, startIdx - 18) + reasonText.substring(endIdx + 1)).trim();
      }
    }

    if (row['venue'] != null && row['venue'].toString().trim().isNotEmpty) {
      venueText = row['venue'].toString().trim();
    } else if (row['college_or_venue'] != null && row['college_or_venue'].toString().trim().isNotEmpty) {
      venueText = row['college_or_venue'].toString().trim();
    } else if (reasonText.contains('[Venue: ')) {
      final startIndex = reasonText.indexOf('[Venue: ') + 8;
      final endIndex = reasonText.indexOf(']', startIndex);
      if (endIndex != -1) {
        venueText = reasonText.substring(startIndex, endIndex).trim();
        reasonText = (reasonText.substring(0, startIndex - 8) + reasonText.substring(endIndex + 1)).trim();
      }
    } else if (reasonText.contains(' • Venue: ')) {
      final parts = reasonText.split(' • Venue: ');
      reasonText = parts[0].trim();
      venueText = parts.length > 1 ? parts[1].trim() : '';
    }

    if (venueText.isEmpty) {
      switch (cat) {
        case OdCategory.hackathon:
          venueText = 'SRM Tech Park, Main Campus';
          break;
        case OdCategory.symposium:
        case OdCategory.workshop:
          venueText = 'TP Ganesan Auditorium, SRMIST';
          break;
        case OdCategory.sports:
          venueText = 'SRM University Sports Complex';
          break;
        case OdCategory.generalLeave:
          venueText = 'Personal / Non-OD Leave';
          break;
        default:
          venueText = 'SRMIST Tiruchirappalli Campus';
          break;
      }
    }

    final qr = status == OdStatus.approved
        ? OdSecurityService.generateSignedQrPayload(
            passId: id,
            rollNumber: regNo,
            studentName: studentName,
            startDate: startDate,
            endDate: endDate,
            actionTime: hodReviewedAt ?? appliedAt,
          )
        : '';

    String? pName = row['parent_name']?.toString();
    String? pPhone = (row['parent_phone'] ?? row['parent_number'])?.toString();

    // Fallback: extract from [Parent: Name | Phone: Number] if embedded in reasonText
    if (reasonText.contains('[Parent: ')) {
      final pStart = reasonText.indexOf('[Parent: ') + 9;
      final pEnd = reasonText.indexOf(']', pStart);
      if (pEnd != -1) {
        final pSegment = reasonText.substring(pStart, pEnd);
        if (pSegment.contains(' | Phone: ')) {
          final pParts = pSegment.split(' | Phone: ');
          pName ??= pParts[0].trim();
          pPhone ??= pParts[1].trim();
        } else {
          pName ??= pSegment.trim();
        }
        reasonText = (reasonText.substring(0, pStart - 9) + reasonText.substring(pEnd + 1)).trim();
      }
    }

    return OdRequest(
      id: id,
      studentId: studentId,
      studentName: studentName,
      studentEmail: studentEmail,
      rollNumber: regNo,
      yearSection: yearSec,
      department: dept,
      year: yr,
      semester: sem,
      section: sec,
      batchNumber: batch,
      studentAttendance: 88.0,
      mentorId: matchedMentor.id,
      mentorName: matchedMentor.name,
      mentorEmail: mentorEmail.isNotEmpty ? mentorEmail : matchedMentor.email,
      category: cat,
      customCategory: customCategory,
      eventName: row['title']?.toString() ?? 'On Duty Event',
      collegeOrVenue: venueText,
      startDate: startDate,
      endDate: endDate,
      session: OdSession.fullDay,
      reason: reasonText,
      attachedProofName: row['attachment_url']?.toString() ?? 'Proof_Document.pdf',
      status: status,
      appliedAt: appliedAt,
      mentorReviewedAt: mentorReviewedAt,
      mentorRemarks: mentorRemarks,
      hodReviewedAt: hodReviewedAt,
      hodRemarks: hodRemarks,
      approvalQrPayload: qr,
      completionProofUrl: compProofUrl,
      completionProofType: compProofType,
      completionProofStatus: compProofStatus,
      completionProofSubmittedAt: compProofSubmittedAt,
      completionMentorRemarks: compMentorRemarks,
      completionVerifiedAt: compVerifiedAt,
      completionAchievement: compAchievement,
      isMentorUnblocked: isMentorUnblocked,
      mentorUnblockReason: mentorUnblockReason,
      mentorUnblockedAt: mentorUnblockedAt,
      parentName: pName,
      parentPhone: pPhone,
    );
  }

  Map<String, dynamic> toSupabase() {
    final catToSave = category == OdCategory.other && customCategory != null && customCategory!.trim().isNotEmpty
        ? 'Other: ${customCategory!.trim()}'
        : (customCategory != null && customCategory!.trim().isNotEmpty)
            ? customCategory!.trim()
            : categoryToSupabase(category);

    String finalReason = reason;
    if (collegeOrVenue.isNotEmpty && !finalReason.contains('[Venue:')) {
      finalReason = '$finalReason\n[Venue: $collegeOrVenue]';
    }

    if (completionProofUrl != null && completionProofUrl!.isNotEmpty) {
      final meta = {
        'url': completionProofUrl,
        'type': completionProofType,
        'status': completionProofStatus,
        'submittedAt': completionProofSubmittedAt?.toIso8601String(),
        'mentorRemarks': completionMentorRemarks,
        'verifiedAt': completionVerifiedAt?.toIso8601String(),
        'achievement': completionAchievement,
        'isMentorUnblocked': isMentorUnblocked,
        'mentorUnblockReason': mentorUnblockReason,
        'mentorUnblockedAt': mentorUnblockedAt?.toIso8601String(),
      };
      if (!finalReason.contains('[COMPLETION_PROOF:')) {
        finalReason = '$finalReason\n[COMPLETION_PROOF:${jsonEncode(meta)}]';
      }
    }

    return {
      'id': id,
      'student_id': studentId,
      'student_name': studentName,
      'student_email': studentEmail,
      'register_number': rollNumber,
      'department': department.contains('CSE') ? 'CSE' : department,
      'year': year,
      'semester': semester,
      'section': section,
      'batch_number': batchNumber,
      'mentor_email': mentorEmail,
      'title': eventName,
      'reason': finalReason,
      'category': catToSave,
      'from_date': '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}',
      'to_date': '${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}',
      'total_days': totalDays,
      'status': statusToSupabase(status),
      'mentor_remarks': mentorRemarks,
      'mentor_action_at': mentorReviewedAt?.toIso8601String(),
      'hod_remarks': hodRemarks,
      'hod_action_at': hodReviewedAt?.toIso8601String(),
      'attachment_url': attachedProofName,
      'completion_proof_url': completionProofUrl,
      'completion_proof_type': completionProofType,
      'completion_proof_status': completionProofStatus,
      'completion_proof_submitted_at': completionProofSubmittedAt?.toIso8601String(),
      'completion_mentor_remarks': completionMentorRemarks,
      'completion_verified_at': completionVerifiedAt?.toIso8601String(),
      'completion_achievement': completionAchievement,
      'is_mentor_unblocked': isMentorUnblocked,
      'mentor_unblock_reason': mentorUnblockReason,
      'mentor_unblocked_at': mentorUnblockedAt?.toIso8601String(),
      'created_at': appliedAt.toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    };
  }
}

OdStatus parseOdStatus(String? statusStr) {
  if (statusStr == null) return OdStatus.pendingMentor;
  switch (statusStr.toLowerCase().trim()) {
    case 'pending_mentor':
      return OdStatus.pendingMentor;
    case 'pending_hod':
      return OdStatus.pendingHod;
    case 'approved':
      return OdStatus.approved;
    case 'rejected_mentor':
    case 'rejected_by_mentor':
      return OdStatus.rejectedMentor;
    case 'rejected_hod':
    case 'rejected_by_hod':
    case 'rejected':
      return OdStatus.rejectedHod;
    default:
      return OdStatus.pendingMentor;
  }
}

String statusToSupabase(OdStatus status) {
  switch (status) {
    case OdStatus.pendingMentor:
      return 'pending_mentor';
    case OdStatus.pendingHod:
      return 'pending_hod';
    case OdStatus.approved:
      return 'approved';
    case OdStatus.rejectedMentor:
      return 'rejected_mentor';
    case OdStatus.rejectedHod:
      return 'rejected_hod';
  }
}

OdCategory parseOdCategory(String? catStr) {
  if (catStr == null) return OdCategory.hackathon;
  final lower = catStr.toLowerCase();
  if (lower.contains('general') || lower.contains('leave')) return OdCategory.generalLeave;
  if (lower.contains('hackathon') || lower.contains('coding')) return OdCategory.hackathon;
  if (lower.contains('symposium')) return OdCategory.symposium;
  if (lower.contains('workshop') || lower.contains('bootcamp')) return OdCategory.workshop;
  if (lower.contains('paper') || lower.contains('conference') || lower.contains('presentation')) return OdCategory.paperPresentation;
  if (lower.contains('sport')) return OdCategory.sports;
  if (lower.contains('intern')) return OdCategory.internship;
  if (lower.contains('cultur') || lower.contains('arts')) return OdCategory.cultural;
  if (lower.contains('special') || lower.contains('duty') || lower.contains('assignment')) return OdCategory.specialAssignment;
  if (lower.contains('other')) return OdCategory.other;
  return OdCategory.other;
}

String categoryToSupabase(OdCategory cat) {
  switch (cat) {
    case OdCategory.hackathon:
      return 'Hackathon';
    case OdCategory.symposium:
      return 'Symposium';
    case OdCategory.workshop:
      return 'Workshop';
    case OdCategory.paperPresentation:
      return 'Paper Presentation';
    case OdCategory.sports:
      return 'Sports';
    case OdCategory.internship:
      return 'Internship';
    case OdCategory.cultural:
      return 'Cultural';
    case OdCategory.specialAssignment:
      return 'Special Assignment';
    case OdCategory.generalLeave:
      return 'General Leave';
    case OdCategory.other:
      return 'Other';
  }
}

class MenteeRecord {
  final String id;
  final String name;
  final String rollNumber;
  final String email;
  final int year;
  final String section;
  final int batchNumber;
  final String mentorId;
  final String mentorName;
  final String mentorEmail;
  final double attendance;
  final int appliedCount;
  final int approvedCount;
  final bool isBlocked;
  final String? blockReason;

  const MenteeRecord({
    required this.id,
    required this.name,
    required this.rollNumber,
    required this.email,
    required this.year,
    required this.section,
    required this.batchNumber,
    required this.mentorId,
    required this.mentorName,
    required this.mentorEmail,
    required this.attendance,
    this.appliedCount = 0,
    this.approvedCount = 0,
    this.isBlocked = false,
    this.blockReason,
  });

  MenteeRecord copyWith({
    String? id,
    String? name,
    String? rollNumber,
    String? email,
    int? year,
    String? section,
    int? batchNumber,
    String? mentorId,
    String? mentorName,
    String? mentorEmail,
    double? attendance,
    int? appliedCount,
    int? approvedCount,
    bool? isBlocked,
    String? blockReason,
  }) {
    return MenteeRecord(
      id: id ?? this.id,
      name: name ?? this.name,
      rollNumber: rollNumber ?? this.rollNumber,
      email: email ?? this.email,
      year: year ?? this.year,
      section: section ?? this.section,
      batchNumber: batchNumber ?? this.batchNumber,
      mentorId: mentorId ?? this.mentorId,
      mentorName: mentorName ?? this.mentorName,
      mentorEmail: mentorEmail ?? this.mentorEmail,
      attendance: attendance ?? this.attendance,
      appliedCount: appliedCount ?? this.appliedCount,
      approvedCount: approvedCount ?? this.approvedCount,
      isBlocked: isBlocked ?? this.isBlocked,
      blockReason: blockReason ?? this.blockReason,
    );
  }
}

