import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:od/main.dart';
import 'package:od/models/od_models.dart';
import 'package:od/screens/hod_panel.dart';
import 'package:od/screens/mentor_panel.dart';
import 'package:od/screens/mentor_qr_scanner_screen.dart';
import 'package:od/screens/od_pass_screen.dart';
import 'package:od/screens/srm_login_screen.dart';
import 'package:od/screens/student_panel.dart';
import 'package:od/services/od_repository.dart';
import 'package:od/theme/app_theme.dart';

void main() {
  testWidgets('App renders Portal View by default with Continue with Google and CSE branding', (WidgetTester tester) async {
    final repo = OdRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SrmLoginScreen(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Portal View elements
    expect(find.text('CAMPUS PORTAL'), findsOneWidget);
    expect(find.text('Single Sign-On for All Access'), findsOneWidget);
    expect(find.text('Students • Mentors • HOD'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    // Verify NetID login elements are completely absent
    expect(find.text('STUDENT LOGIN'), findsNothing);
    expect(find.text("NetID (without '@srmist.edu.in')"), findsNothing);
    expect(find.text('Password'), findsNothing);
    expect(find.text('PARENT LOGIN'), findsNothing);

    // Verify "CSE" branding is present and old branding is absent
    expect(find.text('CSE'), findsOneWidget);
    expect(find.text('DEPARTMENT OF COMPUTER SCIENCE & ENGINEERING'), findsOneWidget);
    expect(find.textContaining('Powered by'), findsNothing);
    expect(find.textContaining('eVarsity'), findsNothing);
    expect(find.textContaining('V 14.6'), findsNothing);
  });

  testWidgets('Student Panel renders without overflows on small devices', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = OdRepository();
    await repo.loginWithSupabase(
      email: 'student@srmist.edu.in',
      fullName: 'Rahul Sharma',
    );
    await repo.updateStudentAcademicProfile(
      fullName: 'Rahul Sharma',
      email: 'student@srmist.edu.in',
      registerNumber: 'RA2511003050157',
      year: 2,
      semester: 3,
      section: 'C',
      batchNumber: 1,
    );

    final oldHandler = FlutterError.onError;
    FlutterErrorDetails? caughtDetails;
    FlutterError.onError = (details) {
      caughtDetails = details;
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SafeArea(
            child: StudentPanel(repository: repo),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    FlutterError.onError = oldHandler;
    if (caughtDetails != null) {
      debugPrint('CAUGHT OVERFLOW: ${caughtDetails!.exceptionAsString()}');
      for (final line in caughtDetails!.informationCollector!()) {
        debugPrint(line.toString());
      }
    }

    expect(find.text('STUDENT PORTAL • CSE'), findsOneWidget);
    expect(caughtDetails, isNull);
  });

  testWidgets('Mentor Panel renders without overflows on small devices', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = OdRepository();
    await repo.loginWithSupabase(
      email: 'Saranya.nagaraj@gmail.com',
      fullName: 'Dr.N.Saranya',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SafeArea(
            child: MentorPanel(repository: repo),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MENTOR CONSOLE • CSE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HOD Panel renders without overflows on small devices', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = OdRepository();
    await repo.loginWithSupabase(
      email: 'blackff131h@gmail.com',
      fullName: 'Head of Department',
    );

    final oldHandler = FlutterError.onError;
    FlutterErrorDetails? caughtDetails;
    FlutterError.onError = (details) {
      caughtDetails = details;
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SafeArea(
            child: HodPanel(repository: repo),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DEPARTMENT SANCTION CONSOLE • CSE'), findsOneWidget);
    expect(find.text('Dr.S.Kanaga Suba Raja'), findsOneWidget);

    // Switch to Department tab
    await tester.tap(find.text('Department'));
    await tester.pumpAndSettle();

    FlutterError.onError = oldHandler;
    if (caughtDetails != null) {
      debugPrint('CAUGHT HOD OVERFLOW: ${caughtDetails!.exceptionAsString()}');
      for (final line in caughtDetails!.informationCollector!()) {
        debugPrint(line.toString());
      }
    }

    expect(find.text('Department Directory & Mentors'), findsOneWidget);
    expect(caughtDetails, isNull);

    // Switch to Profile tab
    await tester.tap(find.text('HOD Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Dr.S.Kanaga Suba Raja'), findsWidgets);
    expect(find.text('FET47'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('OdRepository state workflow test', () async {
    final repo = OdRepository();

    // 1. Student applies for OD
    final req = await repo.applyOd(
      category: OdCategory.hackathon,
      eventName: 'CodeChef Algorithmic Contest',
      collegeOrVenue: 'NIT Trichy',
      startDate: DateTime.now().add(const Duration(days: 5)),
      endDate: DateTime.now().add(const Duration(days: 6)),
      session: OdSession.fullDay,
      reason: 'Representing CSE Department in Competitive Programming finale.',
    );

    expect(req.status, OdStatus.pendingMentor);

    // 2. Mentor approves and forwards to HOD
    repo.mentorApprove(req.id, 'Good track record, recommended.');
    final afterMentor = repo.getRequestById(req.id);
    expect(afterMentor?.status, OdStatus.pendingHod);
    expect(afterMentor?.mentorRemarks, 'Good track record, recommended.');

    // 3. HOD approves and issues digital pass
    repo.hodApprove(req.id, 'Approved by HOD.');
    final afterHod = repo.getRequestById(req.id);
    expect(afterHod?.status, OdStatus.approved);
    expect(afterHod?.approvalQrPayload.isNotEmpty, true);
  });

  test('UserProfile toJson and fromJson roundtrip serialization', () {
    const original = UserProfile(
      id: 'usr_student_test',
      name: 'Aditya Kumar',
      email: 'ak@srmist.edu.in',
      role: UserRole.student,
      rollNumber: 'RA2511003050199',
      department: 'Computer Science & Engineering',
      yearSection: 'II Year - CSE C',
      year: 2,
      semester: 3,
      section: 'C',
      batchNumber: 2,
      mentorName: 'Dr. Faculty Mentor',
      mentorId: 'FAC001',
      mentorEmail: 'mentor@srmist.edu.in',
      attendancePercentage: 92.5,
      avatarInitials: 'AK',
      cabin: 'IST201',
    );

    final json = original.toJson();
    final restored = UserProfile.fromJson(json);

    expect(restored.id, original.id);
    expect(restored.name, original.name);
    expect(restored.email, original.email);
    expect(restored.role, original.role);
    expect(restored.rollNumber, original.rollNumber);
    expect(restored.section, original.section);
    expect(restored.batchNumber, original.batchNumber);
    expect(restored.mentorName, original.mentorName);
    expect(restored.attendancePercentage, original.attendancePercentage);
    expect(restored.cabin, original.cabin);
  });

  testWidgets('OdSyncApp immediately displays main home screen when initialLoggedIn is true', (WidgetTester tester) async {
    const studentProfile = UserProfile(
      id: 'usr_student_saved',
      name: 'Priya Sundaram',
      email: 'priya@srmist.edu.in',
      role: UserRole.student,
      rollNumber: 'RA2511003050100',
      year: 2,
      section: 'A',
      batchNumber: 1,
      avatarInitials: 'PS',
    );

    await tester.pumpWidget(
      const OdSyncApp(
        initialLoggedIn: true,
        initialRole: UserRole.student,
        initialProfile: studentProfile,
      ),
    );
    await tester.pump();

    // Verify: SrmLoginScreen ("Continue with Google") is NOT rendered
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('CAMPUS PORTAL'), findsNothing);

    // Verify: Main student home page is shown immediately on the first frame
    expect(find.text('Priya Sundaram'), findsWidgets);
    expect(find.text('RA2511003050100'), findsWidgets);
  });

  testWidgets('OdPassScreen displays mentor name and correct HOD name', (WidgetTester tester) async {
    final request = OdRequest(
      id: 'OD-CSE-2026-TEST',
      studentId: 'usr_student_01',
      studentName: 'Aasip Khan',
      studentEmail: 'ak@srmist.edu.in',
      rollNumber: 'RA2511003050123',
      yearSection: 'II Year - CSE A',
      studentAttendance: 88.0,
      mentorId: 'mentor_01',
      mentorName: 'Dr. Faculty Mentor',
      category: OdCategory.hackathon,
      eventName: 'Smart India Hackathon',
      collegeOrVenue: 'SRM University',
      startDate: DateTime(2026, 4, 1),
      endDate: DateTime(2026, 4, 2),
      session: OdSession.fullDay,
      reason: 'Participation in finals',
      status: OdStatus.approved,
      appliedAt: DateTime(2026, 3, 20),
      approvalQrPayload: 'OD-CSE-2026-TEST|RA2511003050123',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: OdPassScreen(request: request),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify mentor name
    expect(find.text('Dr. Faculty Mentor'), findsOneWidget);
    // Verify HOD name is Dr.S.Kanaga Suba Raja and NOT Dr. S. Meenakshi
    expect(find.text('Dr.S.Kanaga Suba Raja'), findsOneWidget);
    expect(find.text('Dr. S. Meenakshi'), findsNothing);
  });

  testWidgets('MentorQrScannerScreen displays green big tick on valid pass and red X mark on fake pass', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = OdRepository();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MentorQrScannerScreen(repository: repo),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verify initial scanner elements
    expect(find.text('OD Pass QR Scanner'), findsOneWidget);
    expect(find.byKey(const Key('test_genuine_pass_btn')), findsOneWidget);
    expect(find.byKey(const Key('test_fake_pass_btn')), findsOneWidget);

    // 1. Test Genuine Pass -> Green Big Tick
    await tester.tap(find.byKey(const Key('test_genuine_pass_btn')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.text('OFFICIAL PASS VERIFIED'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    expect(find.text('Grant Attendance Exemption'), findsOneWidget);

    // 2. Scan Another -> returns to scanner view
    await tester.tap(find.text('Scan Another Pass'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byKey(const Key('test_fake_pass_btn')), findsOneWidget);

    // 3. Test Fake Pass -> Red Big X Mark
    await tester.tap(find.byKey(const Key('test_fake_pass_btn')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.text('FAKE / INVALID OD PASS'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsWidgets);
    expect(find.text('DO NOT GRANT ATTENDANCE'), findsOneWidget);
  });

  test('Student department selection assigns CSE mentor and updates academic profile', () async {
    final repo = OdRepository();
    await repo.loginWithSupabase(
      email: 'student.cse@srmist.edu.in',
      fullName: 'Aarav Patel',
    );

    // 1. Test CSE department selection for Section A Batch 1
    final cseResA1 = await repo.updateStudentAcademicProfile(
      fullName: 'Aarav Patel',
      email: 'student.cse@srmist.edu.in',
      registerNumber: 'RA2511003050101',
      department: 'Computer Science & Engineering',
      year: 2,
      semester: 3,
      section: 'A',
      batchNumber: 1,
    );
    expect(cseResA1.success, isTrue);
    expect(repo.currentUser.department, 'Computer Science & Engineering');
    expect(repo.currentUser.mentorName, 'Dr.S.Kanaga Suba Raja');
    expect(repo.currentUser.yearSection, 'II Year - CSE A');

    // 2. Test CSE department selection for Section A Batch 2
    final cseResA2 = await repo.updateStudentAcademicProfile(
      fullName: 'Aarav Patel',
      email: 'student.cse@srmist.edu.in',
      registerNumber: 'RA2511003050146',
      department: 'Computer Science & Engineering',
      year: 2,
      semester: 3,
      section: 'A',
      batchNumber: 2,
    );
    expect(cseResA2.success, isTrue);
    expect(repo.currentUser.department, 'Computer Science & Engineering');
    expect(repo.currentUser.mentorName, 'Dr.L.Josephine Usha');
    expect(repo.currentUser.yearSection, 'II Year - CSE A');

    // 3. Test CSE department selection for Section B Batch 1
    final cseResB1 = await repo.updateStudentAcademicProfile(
      fullName: 'Aarav Patel',
      email: 'student.cse@srmist.edu.in',
      registerNumber: 'RA2511003050201',
      department: 'Computer Science & Engineering',
      year: 2,
      semester: 3,
      section: 'B',
      batchNumber: 1,
    );
    expect(cseResB1.success, isTrue);
    expect(repo.currentUser.department, 'Computer Science & Engineering');
    expect(repo.currentUser.mentorName, 'Dr. M. Aalan Babu');
    expect(repo.currentUser.yearSection, 'II Year - CSE B');
  });

  test('Student who saved and confirmed profile retains profile on subsequent login without showing setup pending', () async {
    final repo = OdRepository();
    const testEmail = 'rahul.sharma@srmist.edu.in';
    const testName = 'Rahul Sharma';
    const testRegNo = 'RA2511003050157';

    // 1. Initial login (before academic setup)
    await repo.loginWithSupabase(
      email: testEmail,
      fullName: testName,
    );
    expect(repo.currentUser.rollNumber, isEmpty);

    // 2. Student saves & confirms academic profile
    final result = await repo.updateStudentAcademicProfile(
      fullName: testName,
      email: testEmail,
      registerNumber: testRegNo,
      department: 'Computer Science & Engineering',
      year: 2,
      semester: 3,
      section: 'C',
      batchNumber: 1,
    );
    expect(result.success, isTrue);
    expect(repo.currentUser.rollNumber, testRegNo);
    expect(repo.currentUser.section, 'C');
    expect(repo.currentUser.batchNumber, 1);
    expect(repo.currentUser.mentorName, isNotEmpty);

    // 3. Student logs out
    repo.logout(notifySupabase: false);
    expect(repo.isLoggedIn, isFalse);

    // 4. Student logs in again now
    await repo.loginWithSupabase(
      email: testEmail,
      fullName: testName,
    );

    // Profile must be restored immediately and NOT reset to Setup Pending
    expect(repo.isLoggedIn, isTrue);
    expect(repo.currentUser.rollNumber, testRegNo);
    expect(repo.currentUser.section, 'C');
    expect(repo.currentUser.batchNumber, 1);
    expect(repo.currentUser.mentorName, isNotEmpty);
  });
}

