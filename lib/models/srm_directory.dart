import 'package:flutter/material.dart';

class DepartmentInfo {
  final String code; // 'CSE'
  final String name; // 'Computer Science & Engineering'
  final String shortName; // 'CSE'
  final IconData icon;

  const DepartmentInfo({
    required this.code,
    required this.name,
    required this.shortName,
    required this.icon,
  });
}

class MentorInfo {
  final String id;
  final String name;
  final String email;
  final int year;
  final String section;
  final int batchNumber; // 1 or 2
  final String rollRange; // "Roll 01 - 45" or "Roll 46 - 90"
  final String cabin;
  final String department;

  const MentorInfo({
    required this.id,
    required this.name,
    required this.email,
    required this.year,
    required this.section,
    required this.batchNumber,
    required this.rollRange,
    this.cabin = 'IST',
    this.department = 'Computer Science & Engineering',
  });

  String get batchLabel => 'Batch $batchNumber ($rollRange)';
  String get fullTitle => '$name • $batchLabel';

  factory MentorInfo.fromMap(Map<String, dynamic> map) {
    final batchNum = (map['batch_number'] ?? map['batch']) is int
        ? (map['batch_number'] ?? map['batch']) as int
        : int.tryParse((map['batch_number'] ?? map['batch'])?.toString() ?? '1') ?? 1;
    final year = map['year'] is int ? map['year'] as int : int.tryParse(map['year']?.toString() ?? '2') ?? 2;
    final sec = (map['section'] ?? 'A').toString().trim().toUpperCase();
    final rawRoll = map['roll_range']?.toString() ?? '';
    final rollRange = rawRoll.isNotEmpty ? rawRoll : (batchNum == 1 ? 'Roll 01 - 45' : 'Roll 46 - 90');
    final rawCabin = (map['cabin'] ?? map['office_cabin'] ?? map['cabin_number'] ?? 'IST').toString().trim();
    final cabin = rawCabin.isNotEmpty ? rawCabin : 'IST';
    final rawDept = (map['department'] ?? 'Computer Science & Engineering').toString().trim();
    final dept = rawDept.isNotEmpty ? rawDept : 'Computer Science & Engineering';

    return MentorInfo(
      id: (map['id'] ?? 'mentor_cse_${year}_${sec.toLowerCase()}_$batchNum').toString(),
      name: (map['name'] ?? 'Faculty Mentor').toString().trim(),
      email: (map['email'] ?? '').toString().trim(),
      year: year,
      section: sec,
      batchNumber: batchNum,
      rollRange: rollRange,
      cabin: cabin,
      department: dept,
    );
  }
}

class SrmDirectory {
  static const List<String> defaultSections = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
  static const List<String> standardSections = ['A', 'B', 'C', 'D', 'E', 'F'];
  static const List<String> secondYearSections = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
  static const List<int> availableYears = [1, 2, 3, 4];

  /// Returns sections for a selected academic year:
  /// Year 2 -> Sections A to H (8 sections)
  /// Year 1, 3, 4 -> Sections A to F (6 sections)
  static List<String> getSectionsForYear(int year) {
    if (year == 2) {
      return secondYearSections;
    }
    return standardSections;
  }

  /// Institutional department (CSE only)
  static const List<DepartmentInfo> departments = [
    DepartmentInfo(
      code: 'CSE',
      name: 'Computer Science & Engineering',
      shortName: 'CSE',
      icon: Icons.computer_rounded,
    ),
  ];

  /// Resolves any department query to the CSE DepartmentInfo
  static DepartmentInfo findDepartment(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return departments.first;
    for (final dept in departments) {
      if (dept.name.toLowerCase() == q ||
          dept.code.toLowerCase() == q ||
          dept.shortName.toLowerCase() == q) {
        return dept;
      }
    }
    return departments.first; // Default CSE
  }

  static String getDepartmentCode(String dept) {
    return findDepartment(dept).code;
  }

  static String getDepartmentShortName(String dept) {
    return findDepartment(dept).shortName;
  }

  static String getDepartmentName(String dept) {
    return findDepartment(dept).name;
  }

  /// Initial baseline matching Supabase public.mentors table
  static final List<MentorInfo> _defaultMentors = [
    // ==========================================
    // 1ST YEAR CSE MENTORS (6 SECTIONS: A to F)
    // ==========================================
    // 1st Year - Section A
    const MentorInfo(
      id: 'mentor_cse_1_a_1',
      name: 'Dr. K. Senthil Kumar',
      email: 'senthil.k@srmist.edu.in',
      year: 1,
      section: 'A',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP501',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_a_2',
      name: 'Dr. M. Sangeetha',
      email: 'sangeetha.m@srmist.edu.in',
      year: 1,
      section: 'A',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP502',
    ),

    // 1st Year - Section B
    const MentorInfo(
      id: 'mentor_cse_1_b_1',
      name: 'Dr. V. Kavitha',
      email: 'kavitha.v@srmist.edu.in',
      year: 1,
      section: 'B',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP503',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_b_2',
      name: 'Dr. J. Suresh',
      email: 'suresh.j@srmist.edu.in',
      year: 1,
      section: 'B',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP504',
    ),

    // 1st Year - Section C
    const MentorInfo(
      id: 'mentor_cse_1_c_1',
      name: 'Dr. R. Rajkumar',
      email: 'rajkumar.r@srmist.edu.in',
      year: 1,
      section: 'C',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP505',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_c_2',
      name: 'Dr. P. Uma Maheswari',
      email: 'umamaheswari.p@srmist.edu.in',
      year: 1,
      section: 'C',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP506',
    ),

    // 1st Year - Section D
    const MentorInfo(
      id: 'mentor_cse_1_d_1',
      name: 'Dr. S. Manikandan',
      email: 'manikandan.s@srmist.edu.in',
      year: 1,
      section: 'D',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP507',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_d_2',
      name: 'Dr. A. Sudha',
      email: 'sudha.a@srmist.edu.in',
      year: 1,
      section: 'D',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP508',
    ),

    // 1st Year - Section E
    const MentorInfo(
      id: 'mentor_cse_1_e_1',
      name: 'Dr. N. Parthiban',
      email: 'parthiban.n@srmist.edu.in',
      year: 1,
      section: 'E',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP509',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_e_2',
      name: 'Dr. K. Anitha',
      email: 'anitha.k@srmist.edu.in',
      year: 1,
      section: 'E',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP510',
    ),

    // 1st Year - Section F
    const MentorInfo(
      id: 'mentor_cse_1_f_1',
      name: 'Dr. M. Prakash',
      email: 'prakash.m@srmist.edu.in',
      year: 1,
      section: 'F',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP511',
    ),
    const MentorInfo(
      id: 'mentor_cse_1_f_2',
      name: 'Dr. S. Geetha',
      email: 'geetha.s@srmist.edu.in',
      year: 1,
      section: 'F',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP512',
    ),

    // ==========================================
    // 2ND YEAR CSE MENTORS (8 SECTIONS: A to H)
    // ==========================================
    // Section A
    const MentorInfo(
      id: 'mentor_cse_2_a_1',
      name: 'Dr.S.Kanaga Suba Raja',
      email: 'blackff131h@gmail.com',
      year: 2,
      section: 'A',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'IST322',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_a_2',
      name: 'Dr.L.Josephine Usha',
      email: 'priya.s@srmist.edu.in',
      year: 2,
      section: 'A',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'IST308',
    ),

    // Section B
    const MentorInfo(
      id: 'mentor_cse_2_b_1',
      name: 'Dr. M. Aalan Babu',
      email: 'anand.m@srmist.edu.in',
      year: 2,
      section: 'B',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'IST110',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_b_2',
      name: 'Dr. R. Vimal Kumar',
      email: 'deepa.r@srmist.edu.in',
      year: 2,
      section: 'B',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'IST220',
    ),

    // Section C
    const MentorInfo(
      id: 'mentor_cse_2_c_1',
      name: 'Dr.N.Saranya',
      email: 'Saranya.nagaraj@gmail.com',
      year: 2,
      section: 'C',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'IST308',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_c_2',
      name: 'Dr. N. Harsavathini',
      email: 'funnyshorts786h@gmail.com',
      year: 2,
      section: 'C',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'IST302',
    ),

    // Section D
    const MentorInfo(
      id: 'mentor_cse_2_d_1',
      name: 'Dr. P. Balaji',
      email: 'balaji.p@srmist.edu.in',
      year: 2,
      section: 'D',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP407',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_d_2',
      name: 'Dr. T. Meena',
      email: 'meena.t@srmist.edu.in',
      year: 2,
      section: 'D',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP408',
    ),

    // Section E
    const MentorInfo(
      id: 'mentor_cse_2_e_1',
      name: 'Dr. A. Karthik',
      email: 'karthik.a@srmist.edu.in',
      year: 2,
      section: 'E',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP409',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_e_2',
      name: 'Dr. G. Lakshmi',
      email: 'lakshmi.g@srmist.edu.in',
      year: 2,
      section: 'E',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP410',
    ),

    // Section F
    const MentorInfo(
      id: 'mentor_cse_2_f_1',
      name: 'Dr. D. Dhanasekaran',
      email: 'joetech.aj@gmail.com',
      year: 2,
      section: 'F',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'IST216',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_f_2',
      name: 'Dr. B. Shanthi',
      email: 'shanthi.b@srmist.edu.in',
      year: 2,
      section: 'F',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP412',
    ),

    // Section G
    const MentorInfo(
      id: 'mentor_cse_2_g_1',
      name: 'Dr.S.Sivakumar',
      email: 'vijay.j@srmist.edu.in',
      year: 2,
      section: 'G',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'IST324',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_g_2',
      name: 'Dr. C. Revathi',
      email: 'revathi.c@srmist.edu.in',
      year: 2,
      section: 'G',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'IST110',
    ),

    // Section H
    const MentorInfo(
      id: 'mentor_cse_2_h_1',
      name: 'Dr. E. Saravanan',
      email: 'saravanan.e@srmist.edu.in',
      year: 2,
      section: 'H',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP415',
    ),
    const MentorInfo(
      id: 'mentor_cse_2_h_2',
      name: 'Dr. L. Divya',
      email: 'divya.l@srmist.edu.in',
      year: 2,
      section: 'H',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP416',
      department: 'Computer Science & Engineering',
    ),

    // ==========================================
    // 3RD YEAR CSE MENTORS (6 SECTIONS: A to F)
    // ==========================================
    // 3rd Year - Section A
    const MentorInfo(
      id: 'mentor_cse_3_a_1',
      name: 'Dr. C. Malathy',
      email: 'malathy.c@srmist.edu.in',
      year: 3,
      section: 'A',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP601',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_a_2',
      name: 'Dr. B. Muruganantham',
      email: 'muruganantham.b@srmist.edu.in',
      year: 3,
      section: 'A',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP602',
    ),

    // 3rd Year - Section B
    const MentorInfo(
      id: 'mentor_cse_3_b_1',
      name: 'Dr. S. Babu',
      email: 'babu.s@srmist.edu.in',
      year: 3,
      section: 'B',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP603',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_b_2',
      name: 'Dr. R. Anita',
      email: 'anita.r@srmist.edu.in',
      year: 3,
      section: 'B',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP604',
    ),

    // 3rd Year - Section C
    const MentorInfo(
      id: 'mentor_cse_3_c_1',
      name: 'Dr. T. S. Shiny Angel',
      email: 'shinyangel.t@srmist.edu.in',
      year: 3,
      section: 'C',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP605',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_c_2',
      name: 'Dr. G. Niranjana',
      email: 'niranjana.g@srmist.edu.in',
      year: 3,
      section: 'C',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP606',
    ),

    // 3rd Year - Section D
    const MentorInfo(
      id: 'mentor_cse_3_d_1',
      name: 'Dr. M. Ferni Ukrit',
      email: 'ferniukrit.m@srmist.edu.in',
      year: 3,
      section: 'D',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP607',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_d_2',
      name: 'Dr. K. Vijaya',
      email: 'vijaya.k@srmist.edu.in',
      year: 3,
      section: 'D',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP608',
    ),

    // 3rd Year - Section E
    const MentorInfo(
      id: 'mentor_cse_3_e_1',
      name: 'Dr. D. Malathi',
      email: 'malathi.d@srmist.edu.in',
      year: 3,
      section: 'E',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP609',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_e_2',
      name: 'Dr. S. Poornima',
      email: 'poornima.s@srmist.edu.in',
      year: 3,
      section: 'E',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP610',
    ),

    // 3rd Year - Section F
    const MentorInfo(
      id: 'mentor_cse_3_f_1',
      name: 'Dr. K. Deeba',
      email: 'deeba.k@srmist.edu.in',
      year: 3,
      section: 'F',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP611',
    ),
    const MentorInfo(
      id: 'mentor_cse_3_f_2',
      name: 'Dr. V. Sellam',
      email: 'sellam.v@srmist.edu.in',
      year: 3,
      section: 'F',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP612',
    ),

    // ==========================================
    // 4TH YEAR CSE MENTORS (6 SECTIONS: A to F)
    // ==========================================
    // 4th Year - Section A
    const MentorInfo(
      id: 'mentor_cse_4_a_1',
      name: 'Dr. M. Murali',
      email: 'murali.m@srmist.edu.in',
      year: 4,
      section: 'A',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP701',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_a_2',
      name: 'Dr. J. Dhyaneswaran',
      email: 'dhyaneswaran.j@srmist.edu.in',
      year: 4,
      section: 'A',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP702',
    ),

    // 4th Year - Section B
    const MentorInfo(
      id: 'mentor_cse_4_b_1',
      name: 'Dr. E. Poovammal',
      email: 'poovammal.e@srmist.edu.in',
      year: 4,
      section: 'B',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP703',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_b_2',
      name: 'Dr. C. N. Subalalitha',
      email: 'subalalitha.c@srmist.edu.in',
      year: 4,
      section: 'B',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP704',
    ),

    // 4th Year - Section C
    const MentorInfo(
      id: 'mentor_cse_4_c_1',
      name: 'Dr. S. Ganesh Kumar',
      email: 'ganeshkumar.s@srmist.edu.in',
      year: 4,
      section: 'C',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP705',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_c_2',
      name: 'Dr. T. R. Saravanan',
      email: 'saravanan.tr@srmist.edu.in',
      year: 4,
      section: 'C',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP706',
    ),

    // 4th Year - Section D
    const MentorInfo(
      id: 'mentor_cse_4_d_1',
      name: 'Dr. G. Vadivu',
      email: 'vadivu.g@srmist.edu.in',
      year: 4,
      section: 'D',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP707',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_d_2',
      name: 'Dr. Kayalvizhi S.',
      email: 'kayalvizhi.s@srmist.edu.in',
      year: 4,
      section: 'D',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP708',
    ),

    // 4th Year - Section E
    const MentorInfo(
      id: 'mentor_cse_4_e_1',
      name: 'Dr. R. Annie Uthra',
      email: 'annieuthra.r@srmist.edu.in',
      year: 4,
      section: 'E',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP709',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_e_2',
      name: 'Dr. B. Jothi',
      email: 'jothi.b@srmist.edu.in',
      year: 4,
      section: 'E',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP710',
    ),

    // 4th Year - Section F
    const MentorInfo(
      id: 'mentor_cse_4_f_1',
      name: 'Dr. K. R. Jothi',
      email: 'jothi.kr@srmist.edu.in',
      year: 4,
      section: 'F',
      batchNumber: 1,
      rollRange: 'Roll 01 - 45',
      cabin: 'TP711',
    ),
    const MentorInfo(
      id: 'mentor_cse_4_f_2',
      name: 'Dr. M. B. Mukesh Krishnan',
      email: 'mukeshkrishnan.mb@srmist.edu.in',
      year: 4,
      section: 'F',
      batchNumber: 2,
      rollRange: 'Roll 46 - 90',
      cabin: 'TP712',
    ),
  ];

  static List<MentorInfo> _cachedMentors = List.from(_defaultMentors);

  /// Dynamic list of second year mentors (synced from Supabase)
  static List<MentorInfo> get secondYearMentors =>
      _cachedMentors.where((m) => m.year == 2).toList();
  static List<MentorInfo> get allMentors => _cachedMentors;

  /// Update directory from Supabase rows by merging with ID
  static void updateFromSupabase(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return;
    final Map<String, MentorInfo> mentorMap = {
      for (final m in _defaultMentors) m.id: m,
    };
    for (final row in rows) {
      try {
        final mentor = MentorInfo.fromMap(row);
        mentorMap[mentor.id] = mentor;
      } catch (_) {}
    }
    _cachedMentors = mentorMap.values.toList();
  }

  /// Available sections based on registered mentors
  static List<String> get availableSections {
    final secs = _cachedMentors.map((m) => m.section).toSet().toList();
    if (secs.isNotEmpty) {
      secs.sort();
      return secs;
    }
    return defaultSections;
  }

  /// Find mentor by Section, Batch Number, Year, and optional Department
  static MentorInfo getMentorFor({
    int year = 2,
    required String section,
    required int batchNumber,
    String? department,
  }) {
    final cleanSec = section.trim().toUpperCase();
    final sectionMentors = getMentorsForSection(
      cleanSec,
      year: year,
      department: department,
    );
    return sectionMentors.firstWhere(
      (m) => m.batchNumber == batchNumber,
      orElse: () => sectionMentors.first,
    );
  }

  /// Get mentors for a specific section and optional department
  static List<MentorInfo> getMentorsForSection(
    String section, {
    int year = 2,
    String? department,
  }) {
    final cleanSec = section.trim().toUpperCase();
    final matches = _cachedMentors
        .where((m) => m.year == year && m.section == cleanSec)
        .toList();
    if (matches.isNotEmpty) {
      return matches;
    }

    final targetDept = department != null && department.trim().isNotEmpty
        ? findDepartment(department)
        : departments.first;

    // Fallback mentors if section/year is not populated yet
    return [
      MentorInfo(
        id: 'mentor_cse_${year}_${cleanSec.toLowerCase()}_1',
        name: 'Faculty Counselor (${targetDept.shortName} Yr $year - Sec $cleanSec)',
        email: 'counselor.cse.${cleanSec.toLowerCase()}1@srmist.edu.in',
        year: year,
        section: cleanSec,
        batchNumber: 1,
        rollRange: 'Roll 01 - 45',
        cabin: 'TP-401',
        department: targetDept.name,
      ),
      MentorInfo(
        id: 'mentor_cse_${year}_${cleanSec.toLowerCase()}_2',
        name: 'Faculty Counselor (${targetDept.shortName} Yr $year - Sec $cleanSec)',
        email: 'counselor.cse.${cleanSec.toLowerCase()}2@srmist.edu.in',
        year: year,
        section: cleanSec,
        batchNumber: 2,
        rollRange: 'Roll 46 - 90',
        cabin: 'TP-402',
        department: targetDept.name,
      ),
    ];
  }

  /// Auto-detect batch from SRM Register Number (e.g. RA2511003050157)
  /// Looks at last digits: if last 2-3 digits <= 45 -> Batch 1, else Batch 2
  static int suggestBatchFromRegisterNumber(String regNo) {
    final digits = regNo.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 2) {
      final lastTwo = int.tryParse(digits.substring(digits.length - 2)) ?? 1;
      return lastTwo <= 45 ? 1 : 2;
    }
    return 1;
  }

  /// Check if an email belongs to a designated faculty mentor
  static bool isMentorEmail(String email) {
    final lower = email.trim().toLowerCase();
    return _cachedMentors.any((m) => m.email.trim().toLowerCase() == lower);
  }

  /// Find mentor by email address
  static MentorInfo? findMentorByEmail(String email) {
    final lower = email.trim().toLowerCase();
    try {
      return _cachedMentors.firstWhere((m) => m.email.trim().toLowerCase() == lower);
    } catch (_) {
      return null;
    }
  }
}
