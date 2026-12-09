import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/od_models.dart';
import '../models/srm_directory.dart';
import '../services/document_viewer_helper.dart';
import '../services/od_repository.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/approval_timeline.dart';
import '../widgets/status_badge.dart';
import 'apply_od_screen.dart';
import 'od_pass_screen.dart';
import '../widgets/certificate_upload_dialog.dart';

class StudentPanel extends StatefulWidget {
  final OdRepository repository;

  const StudentPanel({
    super.key,
    required this.repository,
  });

  @override
  State<StudentPanel> createState() => _StudentPanelState();
}

class _StudentPanelState extends State<StudentPanel> {
  int _currentTabIndex = 0;
  String _selectedFilter = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _hasCheckedSetup = false;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepositoryUpdated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkSetupPrompt();
    });
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepositoryUpdated);
    _searchController.dispose();
    super.dispose();
  }

  void _onRepositoryUpdated() {
    if (!mounted) return;
    setState(() {});
    _checkSetupPrompt();
  }

  void _checkSetupPrompt() {
    if (_hasCheckedSetup) return;
    if (widget.repository.isProfileSyncing) return;

    final user = widget.repository.currentUser;
    if (user.role == UserRole.student) {
      if (user.rollNumber.isEmpty || user.section.isEmpty || user.batchNumber == 0) {
        _hasCheckedSetup = true;
        _showAcademicSetupModal(context, user);
      } else {
        _hasCheckedSetup = true;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.repository.currentUser;
    final requests = widget.repository.studentRequests;

    final totalApplied = requests.length;
    final approvedCount = requests.where((r) => r.status == OdStatus.approved).length;
    final pendingCount = requests.where((r) =>
        r.status == OdStatus.pendingMentor || r.status == OdStatus.pendingHod).length;
    final declinedCount = requests.where((r) =>
        r.status == OdStatus.rejectedMentor || r.status == OdStatus.rejectedHod).length;
    final approvedDays = requests
        .where((r) => r.status == OdStatus.approved)
        .fold<int>(0, (sum, r) => sum + r.totalDays);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          _buildHomeTab(user, requests, totalApplied, pendingCount, approvedCount, approvedDays),
          _buildTrackOdTab(user, requests, pendingCount, approvedCount, declinedCount),
          _buildProfileTab(user, requests, approvedDays),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
          border: Border(
            top: BorderSide(color: AppColors.cardBorder.withValues(alpha: 0.8)),
          ),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _currentTabIndex,
            onDestinationSelected: (index) {
              setState(() => _currentTabIndex = index);
            },
            backgroundColor: Colors.white,
            indicatorColor: AppColors.primaryLight.withValues(alpha: 0.14),
            elevation: 0,
            height: 64,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded, color: AppColors.primaryLight),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: pendingCount > 0,
                  label: Text('$pendingCount'),
                  backgroundColor: AppColors.warning,
                  child: const Icon(Icons.track_changes_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: pendingCount > 0,
                  label: Text('$pendingCount'),
                  backgroundColor: AppColors.warning,
                  child: const Icon(Icons.track_changes_rounded, color: AppColors.primaryLight),
                ),
                label: 'Track OD Status',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded, color: AppColors.primaryLight),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: HOME
  // ==========================================
  Widget _buildHomeTab(
    UserProfile user,
    List<OdRequest> requests,
    int totalApplied,
    int pendingCount,
    int approvedCount,
    int approvedDays,
  ) {
    final recentRequests = requests.take(3).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchOdRequestsFromSupabase();
      },
      child: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Student Information Header (Name, Reg No, Mentor Name)
                _buildHomeStudentHeader(user),

                // Quick Stats Grid
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricCard(
                        title: 'Total Applied',
                        value: '$totalApplied',
                        icon: Icons.assignment_rounded,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildMetricCard(
                        title: 'In Review',
                        value: '$pendingCount',
                        icon: Icons.hourglass_top_rounded,
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildMetricCard(
                        title: 'Approved',
                        value: '$approvedCount',
                        icon: Icons.verified_rounded,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildMetricCard(
                        title: 'OD Days',
                        value: '$approvedDays',
                        icon: Icons.calendar_today_rounded,
                        color: AppColors.accentPurple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Post-Event Certificate Urgent/Overdue Action Banner
                _buildCertificateActionBanner(),

                // Direct Mentor Block Notice Banner (if blocked)
                if (widget.repository.isStudentDirectlyBlocked(user.email, rollNumber: user.rollNumber)) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFCA5A5), width: 1.5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.block_rounded, color: Color(0xFFDC2626), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'OD Access Blocked by Faculty Mentor',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.repository.getStudentDirectBlockReason(
                                      user.email,
                                      rollNumber: user.rollNumber,
                                    ) ??
                                    'Please contact your faculty mentor to request an unblock.',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF7F1D1D),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Apply for OD Banner Button
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.primaryLight],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryLight.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _handleApplyOd(context, user),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.add_task_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Apply for New On-Duty (OD)',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'Symposiums, Hackathons, Paper presentations',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: Colors.white70,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Recent Applications Section Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Recent Applications',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _currentTabIndex = 1);
                      },
                      icon: const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.primaryLight),
                      label: Text(
                        'Track All (${requests.length})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryLight,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Recent Applications List / Empty state
                if (recentRequests.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.assignment_outlined, size: 32, color: AppColors.primaryLight),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No OD Applications Yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Participating in a hackathon, paper presentation, or sports meet? Tap above to apply for official OD.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  )
                else
                  ...recentRequests.map((req) => _buildRequestCard(req)),

                const SizedBox(height: 16),

                // CSE OD Guidelines Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.info_outline_rounded, color: AppColors.primaryLight, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'SRM CSE OD Regulations',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildRegulationBullet('Minimum 75% overall academic attendance required.'),
                      _buildRegulationBullet('Apply at least 2 working days prior to the event.'),
                      _buildRegulationBullet('Attach official invitation letter or event brochure.'),
                      _buildRegulationBullet('Multi-stage digital approval: Class Mentor → HOD.'),
                      _buildRegulationBullet('Mandatory for ALL categories: Upload participant or winner certificate within 24h post-event.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    );
  }

  Widget _buildRegulationBullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 5, right: 8),
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), height: 1.3),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: TRACK OD STATUS
  // ==========================================
  Widget _buildTrackOdTab(
    UserProfile user,
    List<OdRequest> requests,
    int pendingCount,
    int approvedCount,
    int declinedCount,
  ) {
    final filtered = requests.where((r) {
      if (_selectedFilter == 'Approved' && r.status != OdStatus.approved) {
        return false;
      }
      if (_selectedFilter == 'In Review' &&
          r.status != OdStatus.pendingMentor &&
          r.status != OdStatus.pendingHod) {
        return false;
      }
      if (_selectedFilter == 'Declined' &&
          r.status != OdStatus.rejectedMentor &&
          r.status != OdStatus.rejectedHod) {
        return false;
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final match = r.eventName.toLowerCase().contains(q) ||
            r.collegeOrVenue.toLowerCase().contains(q) ||
            r.id.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchOdRequestsFromSupabase();
      },
      child: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Track OD Status',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Real-time multi-stage approval tracker',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => _handleApplyOd(context, user),
                      icon: const Icon(Icons.add_circle_rounded, color: AppColors.primaryLight, size: 28),
                      tooltip: 'Apply New OD',
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Search Bar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Search by event, venue, or application ID...',
                      hintStyle: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ('All', requests.length),
                      ('In Review', pendingCount),
                      ('Approved', approvedCount),
                      ('Declined', declinedCount),
                    ].map((entry) {
                      final filter = entry.$1;
                      final count = entry.$2;
                      final isSelected = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text('$filter ($count)'),
                          selected: isSelected,
                          onSelected: (_) => setState(() => _selectedFilter = filter),
                          backgroundColor: Colors.white,
                          selectedColor: AppColors.primaryLight.withValues(alpha: 0.15),
                          side: BorderSide(
                            color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? AppColors.primaryLight : AppColors.textSecondary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Tracking Cards List
        if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.track_changes_rounded, size: 40, color: AppColors.primaryLight),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'No Applications Found',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _searchQuery.isNotEmpty
                          ? 'No results match "$_searchQuery". Try clearing your search.'
                          : 'You do not have any applications in this status filter.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                    if (requests.isEmpty) ...[
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => _handleApplyOd(context, user),
                        icon: const Icon(Icons.add_task_rounded, size: 16),
                        label: const Text('Apply for OD Now'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryLight,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final req = filtered[index];
                  return _buildTrackingCard(req);
                },
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    ),
    );
  }

  /// Enhanced Live Tracking Card with visual multi-stage approval stepper
  Widget _buildTrackingCard(OdRequest request) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final startStr = dateFormat.format(request.startDate);
    final endStr = dateFormat.format(request.endDate);
    String dateDisplay;
    if (request.startDate.year == request.endDate.year &&
        request.startDate.month == request.endDate.month &&
        request.startDate.day == request.endDate.day) {
      dateDisplay = startStr;
    } else if (request.startDate.year == request.endDate.year &&
        request.startDate.month == request.endDate.month) {
      dateDisplay = '${DateFormat('dd').format(request.startDate)} - ${DateFormat('dd MMM yyyy').format(request.endDate)}';
    } else if (request.startDate.year == request.endDate.year) {
      dateDisplay = '${DateFormat('dd MMM').format(request.startDate)} - ${DateFormat('dd MMM yyyy').format(request.endDate)}';
    } else {
      dateDisplay = '$startStr - $endStr';
    }
    final isApproved = request.status == OdStatus.approved;
    final isRejected = request.status == OdStatus.rejectedMentor || request.status == OdStatus.rejectedHod;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isApproved
              ? AppColors.success.withValues(alpha: 0.4)
              : (isRejected ? AppColors.error.withValues(alpha: 0.35) : AppColors.cardBorder),
          width: isApproved || isRejected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Category & Status Badges
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: CategoryBadge(category: request.category, customLabel: request.customCategory, isCompact: true)),
                const SizedBox(width: 6),
                StatusBadge(status: request.status, isCompact: true),
              ],
            ),
            const SizedBox(height: 10),

            // Application ID
            Text(
              request.id,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),

            // Event Title
            Text(
              request.eventName,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),

            // Venue info
            Row(
              children: [
                const Icon(Icons.location_on_rounded, size: 14, color: AppColors.primaryLight),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    request.collegeOrVenue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Date & Days Pill (Responsive Wrap prevents RenderFlex overflow)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.date_range_rounded, size: 13, color: AppColors.primaryLight),
                      const SizedBox(width: 5),
                      Text(
                        dateDisplay,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 3,
                        height: 3,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: const BoxDecoration(
                          color: Color(0xFF94A3B8),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        '${request.totalDays} Day${request.totalDays > 1 ? 's' : ''} (${request.session.label})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 4-Stage Visual Approval Stepper
            _buildApprovalStepper(request),
            const SizedBox(height: 14),

            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 10),

            // Bottom Actions Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: TextButton.icon(
                    onPressed: () => _showRequestDetailsModal(request),
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text(
                      'Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryLight,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                  ),
                ),
                if (isApproved)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Post-Event Participant / Winner Certificate Button
                      if (request.isDateOver) ...[
                        if (!request.isCertificateSubmitted)
                          ElevatedButton.icon(
                            onPressed: () => CertificateUploadDialog.show(
                              context,
                              request: request,
                              repository: widget.repository,
                            ),
                            icon: const Icon(Icons.workspace_premium_rounded, size: 14),
                            label: Text(
                              request.isCertificateOverdue ? 'Cert Overdue' : 'Upload Cert (24h)',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: request.isCertificateOverdue
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF6366F1),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          )
                        else if (request.isCertificatePendingReview)
                          InkWell(
                            onTap: () => DocumentViewerHelper.openCertificateDocument(context, request),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF93C5FD)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.hourglass_bottom_rounded, size: 13, color: Color(0xFF2563EB)),
                                  SizedBox(width: 4),
                                  Text(
                                    'Cert In Review',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF1D4ED8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (request.isCertificateVerified)
                          InkWell(
                            onTap: () => DocumentViewerHelper.openCertificateDocument(context, request),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFF86EFAC)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.verified_rounded, size: 13, color: Color(0xFF16A34A)),
                                  SizedBox(width: 4),
                                  Text(
                                    'Cert Verified',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF15803D),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (request.isCertificateRejected)
                          ElevatedButton.icon(
                            onPressed: () => CertificateUploadDialog.show(
                              context,
                              request: request,
                              repository: widget.repository,
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 14),
                            label: const Text('Re-upload Cert'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        const SizedBox(width: 6),
                      ],
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => OdPassScreen(request: request)),
                          );
                        },
                        icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                        label: const Text('OD Pass'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  )
                else if (isRejected)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.info_outline_rounded, size: 13, color: Color(0xFFDC2626)),
                        SizedBox(width: 4),
                        Text(
                          'Declined',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.hourglass_empty_rounded, size: 13, color: Color(0xFFD97706)),
                        SizedBox(width: 4),
                        Text(
                          'In Progress',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFD97706)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 4-stage stepper visualization for live tracking
  Widget _buildApprovalStepper(OdRequest request) {
    final status = request.status;

    // Check states for each step
    final step1Done = true; // Submitted
    final step2Done = status == OdStatus.pendingHod || status == OdStatus.approved;
    final step2Pending = status == OdStatus.pendingMentor;
    final step2Rejected = status == OdStatus.rejectedMentor;

    final step3Done = status == OdStatus.approved;
    final step3Pending = status == OdStatus.pendingHod;
    final step3Rejected = status == OdStatus.rejectedHod;

    final step4Done = status == OdStatus.approved;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          _buildStepNode(label: 'Submitted', isDone: step1Done, isPending: false, isRejected: false),
          _buildStepConnector(isDone: step2Done || step2Pending),
          _buildStepNode(
            label: 'Mentor',
            isDone: step2Done,
            isPending: step2Pending,
            isRejected: step2Rejected,
          ),
          _buildStepConnector(isDone: step3Done || step3Pending),
          _buildStepNode(
            label: 'HOD',
            isDone: step3Done,
            isPending: step3Pending,
            isRejected: step3Rejected,
          ),
          _buildStepConnector(isDone: step4Done),
          _buildStepNode(
            label: 'OD Pass',
            isDone: step4Done,
            isPending: false,
            isRejected: step2Rejected || step3Rejected,
            isPass: true,
          ),
        ],
      ),
    );
  }

  Widget _buildStepNode({
    required String label,
    required bool isDone,
    required bool isPending,
    required bool isRejected,
    bool isPass = false,
  }) {
    Color bg;
    Color border;
    IconData icon;
    Color iconColor;

    if (isRejected) {
      bg = const Color(0xFFFEF2F2);
      border = const Color(0xFFF87171);
      icon = Icons.close_rounded;
      iconColor = const Color(0xFFDC2626);
    } else if (isDone) {
      bg = const Color(0xFFF0FDF4);
      border = const Color(0xFF4ADE80);
      icon = isPass ? Icons.qr_code_rounded : Icons.check_rounded;
      iconColor = const Color(0xFF16A34A);
    } else if (isPending) {
      bg = const Color(0xFFFFFBEB);
      border = const Color(0xFFFBBF24);
      icon = Icons.hourglass_top_rounded;
      iconColor = const Color(0xFFD97706);
    } else {
      bg = const Color(0xFFF1F5F9);
      border = const Color(0xFFCBD5E1);
      icon = isPass ? Icons.lock_outline_rounded : Icons.radio_button_unchecked_rounded;
      iconColor = const Color(0xFF94A3B8);
    }

    return Expanded(
      flex: 3,
      child: Column(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: border, width: 1.5),
            ),
            child: Icon(icon, size: 14, color: iconColor),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isDone || isPending ? FontWeight.w800 : FontWeight.w500,
              color: isRejected
                  ? const Color(0xFFDC2626)
                  : (isDone
                      ? const Color(0xFF16A34A)
                      : (isPending ? const Color(0xFFD97706) : const Color(0xFF64748B))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepConnector({required bool isDone}) {
    return Expanded(
      flex: 1,
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 14),
        color: isDone ? const Color(0xFF4ADE80) : const Color(0xFFCBD5E1),
      ),
    );
  }

  // ==========================================
  // TAB 3: PROFILE
  // ==========================================
  Widget _buildProfileTab(UserProfile user, List<OdRequest> requests, int approvedDays) {
    final mentor = SrmDirectory.getMentorFor(
      year: user.year > 0 ? user.year : 2,
      section: user.section.isNotEmpty ? user.section : 'C',
      batchNumber: user.batchNumber > 0 ? user.batchNumber : 1,
    );

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Page Title
                const Text(
                  'My Profile',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Institutional academic identity & counselor details',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),

                // Student Identity Card
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF1D4ED8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1E3A8A).withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.school_rounded, color: Colors.white, size: 16),
                                  ),
                                  const SizedBox(width: 8),
                                  const Flexible(
                                    child: Text(
                                      'SRM INSTITUTE OF SCIENCE & TECH',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFBBF24).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFFBBF24).withValues(alpha: 0.5)),
                              ),
                              child: const Text(
                                'STUDENT',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFFBBF24),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white.withValues(alpha: 0.2),
                              child: Text(
                                user.avatarInitials,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.name,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    user.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('REGISTER NUMBER', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 1),
                                  Text(
                                    user.rollNumber.isNotEmpty ? user.rollNumber : 'NOT CONFIGURED',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: user.rollNumber.isNotEmpty ? const Color(0xFFFDE68A) : Colors.amber.shade200,
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text('DEPARTMENT', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 1),
                                  Text(
                                    SrmDirectory.getDepartmentShortName(user.department),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Academic Information Card
                _buildCardContainer(
                  title: 'Academic Details',
                  icon: Icons.school_rounded,
                  iconColor: const Color(0xFF1565C0),
                  trailing: TextButton.icon(
                    onPressed: () => _showAcademicSetupModal(context, user),
                    icon: const Icon(Icons.edit_rounded, size: 14),
                    label: const Text('Change'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildInfoRow('Department', user.department),
                      const Divider(height: 16),
                      _buildInfoRow('Academic Year', '${user.year > 0 ? user.year : 2}nd Year (${user.semester > 0 ? user.semester : 3}rd Semester)'),
                      const Divider(height: 16),
                      _buildInfoRow('Section', 'Section ${user.section.isNotEmpty ? user.section : "Pending"}'),
                      const Divider(height: 16),
                      _buildInfoRow('Batch Assignment', 'Batch ${user.batchNumber} (${user.batchNumber == 1 ? "Roll 01-45" : "Roll 46-90"})'),
                      const Divider(height: 16),
                      _buildInfoRow('SRM Registration No', user.rollNumber.isNotEmpty ? user.rollNumber : 'Pending Setup'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Assigned Mentor Card
                _buildCardContainer(
                  title: 'Assigned Faculty Mentor',
                  icon: Icons.person_pin_rounded,
                  iconColor: const Color(0xFF059669),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: const Text('Active Counselor', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF16A34A))),
                  ),
                  child: Column(
                    children: [
                      _buildInfoRow('Counselor Name', user.mentorName.isNotEmpty ? user.mentorName : mentor.name),
                      const Divider(height: 16),
                      _buildInfoRow('Faculty Cabin', mentor.cabin),
                      const Divider(height: 16),
                      _buildInfoRow('Counseling Batch', mentor.batchLabel),
                      const Divider(height: 16),
                      _buildInfoRow('Role', 'Class Counselor (1st Level OD Reviewer)'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // OD Summary Card
                _buildCardContainer(
                  title: 'OD Summary',
                  icon: Icons.assignment_turned_in_rounded,
                  iconColor: AppColors.primary,
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$approvedDays',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary),
                              ),
                              const SizedBox(height: 2),
                              const Text('Approved OD Days', style: TextStyle(fontSize: 10, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '${requests.length}',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary),
                              ),
                              const SizedBox(height: 2),
                              const Text('Total Applied', style: TextStyle(fontSize: 10, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Sign Out Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          title: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w800)),
                          content: const Text('Are you sure you want to sign out from CSE OD-Sync?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text('Cancel'),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                widget.repository.logout();
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                              child: const Text('Sign Out', style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      );
                    },
                    icon: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626), size: 18),
                    label: const Text(
                      'Sign Out of OD-Sync',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      backgroundColor: const Color(0xFFFEF2F2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCardContainer({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (trailing != null) ...[
                const Spacer(),
                trailing,
              ],
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestCard(OdRequest request) {
    final dateFormat = DateFormat('dd MMM');
    final startStr = dateFormat.format(request.startDate);
    final endStr = dateFormat.format(request.endDate);
    final dateDisplay = request.startDate == request.endDate ? startStr : '$startStr - $endStr';

    final isApproved = request.status == OdStatus.approved;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isApproved ? AppColors.success.withValues(alpha: 0.35) : AppColors.cardBorder,
          width: isApproved ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showRequestDetailsModal(request),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Category & Status
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: CategoryBadge(category: request.category, customLabel: request.customCategory, isCompact: true)),
                    const SizedBox(width: 6),
                    StatusBadge(status: request.status, isCompact: true),
                  ],
                ),
                const SizedBox(height: 12),

                // Event Title
                Text(
                  request.eventName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),

                // Venue & Date Info
                Row(
                  children: [
                    const Icon(Icons.place_rounded, size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        request.collegeOrVenue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Bottom Divider & Details
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.scaffoldBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded, size: 13, color: AppColors.primaryLight),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '$dateDisplay • ${request.session.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (isApproved)
                        InkWell(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => OdPassScreen(request: request)),
                            );
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.qr_code_rounded, size: 14, color: AppColors.success),
                              SizedBox(width: 3),
                              Text(
                                'Pass',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          request.id,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontFamily: 'monospace',
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showRequestDetailsModal(OdRequest request) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (_, controller) {
            return ListView(
              controller: controller,
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.cardBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      CategoryBadge(category: request.category, customLabel: request.customCategory),
                      StatusBadge(status: request.status),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  request.eventName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  request.collegeOrVenue,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),

                // If approved, prominent pass banner
                if (request.status == OdStatus.approved) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.successBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_rounded, color: AppColors.success, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Official OD Pass Issued',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.success,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Authorized by Head of Department',
                                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => OdPassScreen(request: request)),
                            );
                          },
                          icon: const Icon(Icons.qr_code_rounded, size: 16),
                          label: const Text('Show Pass'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Post-Event Participant / Winner Certificate Verification Section
                  if (request.isDateOver) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: request.isCertificateVerified
                            ? const Color(0xFFF0FDF4)
                            : (request.isCertificateOverdue
                                ? const Color(0xFFFEF2F2)
                                : const Color(0xFFF8FAFC)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: request.isCertificateVerified
                              ? const Color(0xFF86EFAC)
                              : (request.isCertificateOverdue
                                  ? const Color(0xFFFCA5A5)
                                  : AppColors.cardBorder),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                request.isCertificateVerified
                                    ? Icons.verified_user_rounded
                                    : (request.isCertificateOverdue
                                        ? Icons.lock_clock_rounded
                                        : Icons.workspace_premium_rounded),
                                color: request.isCertificateVerified
                                    ? const Color(0xFF16A34A)
                                    : (request.isCertificateOverdue
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF6366F1)),
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  request.isCertificateVerified
                                      ? 'Participant / Winner Certificate Verified'
                                      : (request.isCertificatePendingReview
                                          ? 'Certificate Submitted • Awaiting Mentor Verification'
                                          : (request.isCertificateRejected
                                              ? 'Certificate Rejected by Mentor'
                                              : 'Event Completion Certificate Required')),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: request.isCertificateVerified
                                        ? const Color(0xFF15803D)
                                        : (request.isCertificateOverdue || request.isCertificateRejected
                                            ? const Color(0xFFDC2626)
                                            : AppColors.textPrimary),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (request.isCertificateSubmitted) ...[
                            Text(
                              'Type: ${request.completionProofDisplayTitle}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            if (request.completionAchievement != null && request.completionAchievement!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Achievement: ${request.completionAchievement}',
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                              ),
                            ],
                            if (request.completionMentorRemarks != null && request.completionMentorRemarks!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Mentor Remarks: "${request.completionMentorRemarks}"',
                                style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: AppColors.textSecondary),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => DocumentViewerHelper.openCertificateDocument(context, request),
                                  icon: const Icon(Icons.remove_red_eye_rounded, size: 14),
                                  label: const Text('View Certificate'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                if (request.isCertificateRejected) ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      CertificateUploadDialog.show(
                                        context,
                                        request: request,
                                        repository: widget.repository,
                                      );
                                    },
                                    icon: const Icon(Icons.upload_file_rounded, size: 14),
                                    label: const Text('Re-upload Certificate'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ] else ...[
                            Text(
                              '24-Hour Post-Event Grace Window: ${request.certificateRemainingTimeDisplay}. Per university policy, you cannot apply for subsequent ODs until this certificate is uploaded and verified.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: request.isCertificateOverdue ? const Color(0xFFDC2626) : AppColors.textSecondary,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(
                              onPressed: () {
                                Navigator.of(ctx).pop();
                                CertificateUploadDialog.show(
                                  context,
                                  request: request,
                                  repository: widget.repository,
                                );
                              },
                              icon: const Icon(Icons.upload_file_rounded, size: 14),
                              label: const Text('Upload Certificate Now'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: request.isCertificateOverdue ? const Color(0xFFDC2626) : const Color(0xFF6366F1),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],

                // Rationale Box
                const Text(
                  'Purpose & Rationale',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.scaffoldBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    request.reason,
                    style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.4),
                  ),
                ),
                const SizedBox(height: 20),

                // Attached Proof
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Attached Proof / Supporting Document',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (request.hasValidProofUrl) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Cloud Stored',
                          style: TextStyle(fontSize: 10, color: AppColors.primaryLight, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => DocumentViewerHelper.openDocument(context, request),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: request.hasValidProofUrl
                            ? AppColors.primaryLight.withValues(alpha: 0.35)
                            : AppColors.cardBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            request.isProofImage
                                ? Icons.image_rounded
                                : Icons.picture_as_pdf_rounded,
                            color: AppColors.primaryLight,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                request.proofDisplayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              if (request.hasValidProofUrl)
                                Text(
                                  request.isProofImage
                                      ? 'Tap to preview & verify document'
                                      : 'Tap to view / download document',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.primaryLight,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: (request.hasValidProofUrl ? AppColors.primaryLight : AppColors.success)
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            request.hasValidProofUrl
                                ? (request.isProofImage ? Icons.visibility_rounded : Icons.open_in_new_rounded)
                                : Icons.check_circle_rounded,
                            size: 16,
                            color: request.hasValidProofUrl ? AppColors.primaryLight : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Audit Trail Stepper
                ApprovalTimeline(request: request),
                const SizedBox(height: 20),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildHomeStudentHeader(UserProfile user) {
    final hasRegNo = user.rollNumber.isNotEmpty;
    final mentorName = user.mentorName.isNotEmpty ? user.mentorName : 'Not Assigned';

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Student Name & Register Number
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STUDENT PORTAL • ${SrmDirectory.getDepartmentCode(user.department)}',
                      style: TextStyle(
                        color: AppColors.primaryLight.withValues(alpha: 0.8),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _showAcademicSetupModal(context, user),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: hasRegNo
                        ? AppColors.primary.withValues(alpha: 0.08)
                        : Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hasRegNo
                          ? AppColors.primary.withValues(alpha: 0.18)
                          : Colors.amber.shade700.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    hasRegNo ? user.rollNumber : 'Setup Pending',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: hasRegNo ? AppColors.primary : Colors.amber.shade900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Mentor Name Card (Full display without clipping)
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _showAcademicSetupModal(context, user),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.person_pin_rounded,
                        size: 20,
                        color: Color(0xFF1565C0),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              const Text(
                                'ASSIGNED MENTOR',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              if (user.mentorName.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF0FDF4),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFBBF7D0)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 10,
                                        color: Color(0xFF16A34A),
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'Active Counselor',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            mentorName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              fontSize: 13.5,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCertificateActionBanner() {
    final proofBlocking = widget.repository.currentStudentProofBlockingOd;
    if (proofBlocking == null) return const SizedBox.shrink();

    final isSubmitted = proofBlocking.completionProofStatus == 'submitted';
    final isRejected = proofBlocking.completionProofStatus == 'rejected';

    if (isSubmitted) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF818CF8), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.hourglass_top_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PROOF SUBMITTED • AWAITING MENTOR REVIEW',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF4338CA),
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        'Transferred to ${proofBlocking.mentorName.isNotEmpty ? proofBlocking.mentorName : "Class Mentor"}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF312E81),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Your ${proofBlocking.completionProofDisplayTitle} for "${proofBlocking.eventName}" has been forwarded to your mentor for verification. '
              'Once your mentor approves your certificate, your OD application access will unlock automatically.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF3730A3), height: 1.4),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => DocumentViewerHelper.openCertificateDocument(context, proofBlocking),
                icon: const Icon(Icons.remove_red_eye_rounded, size: 15),
                label: const Text('View Submitted Proof'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF4338CA),
                  side: const BorderSide(color: Color(0xFF818CF8)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isRejected) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEF4444), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.highlight_off_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PROOF REJECTED BY MENTOR • OD BLOCKED',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFDC2626),
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        'Re-upload Required to Unblock ODs',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Mentor Remarks: "${proofBlocking.completionMentorRemarks ?? "Submitted document was not verified."}"\n'
              'Please upload a clear participant or winner certificate to unblock subsequent OD applications.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF7F1D1D), height: 1.4),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: () => CertificateUploadDialog.show(
                  context,
                  request: proofBlocking,
                  repository: widget.repository,
                ),
                icon: const Icon(Icons.upload_file_rounded, size: 15),
                label: const Text('Re-upload Proof Now'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Proof Missing / Not Submitted Yet
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEF4444), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF4444).withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.lock_clock_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'OD APPLICATION BLOCKED',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFDC2626),
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      'Participant / Winner Proof Required (${proofBlocking.certificateRemainingTimeDisplay})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF991B1B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Your OD for "${proofBlocking.eventName}" (${proofBlocking.effectiveCategoryDisplay}) concluded on ${DateFormat('dd MMM yyyy').format(proofBlocking.endDate)}. '
            'Per institutional policy, all OD categories require students to upload their participant certificate, completion proof, or winner certificate within 24 hours. '
            'Once uploaded, it will be sent to your mentor for verification to unblock future OD applications.',
            style: const TextStyle(fontSize: 12, color: Color(0xFF7F1D1D), height: 1.45),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => CertificateUploadDialog.show(
                context,
                request: proofBlocking,
                repository: widget.repository,
              ),
              icon: const Icon(Icons.upload_file_rounded, size: 16),
              label: const Text('Upload Participant / Winner Proof'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleApplyOd(BuildContext context, UserProfile user) async {
    if (user.rollNumber.isEmpty || user.section.isEmpty || user.batchNumber == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please complete your Academic & Mentor Setup before applying for OD.'),
          backgroundColor: Color(0xFFD97706),
        ),
      );
      _showAcademicSetupModal(context, user);
      return;
    }

    // Refresh direct mentor block status live from Supabase before opening Apply OD
    final studentEmail = user.email.trim().toLowerCase();
    final studentRoll = user.rollNumber.trim().toUpperCase();
    await widget.repository.refreshStudentBlockStatus(
      studentEmail: studentEmail,
      rollNumber: studentRoll,
    );
    if (!context.mounted) return;

    // Check direct mentor block
    if (widget.repository.isStudentDirectlyBlocked(studentEmail, rollNumber: studentRoll)) {
      final reason = widget.repository.getStudentDirectBlockReason(
            studentEmail,
            rollNumber: studentRoll,
          ) ??
          'You have been blocked from applying for OD by your faculty mentor.';
      _showDirectMentorBlockedModal(context, reason);
      return;
    }

    // Check strict post-event proof rule
    final proofBlocking = widget.repository.currentStudentProofBlockingOd;
    if (proofBlocking != null) {
      _showCertificateBlockedModal(context, proofBlocking);
      return;
    }

    // Check active scheduled OD block
    final blockingOd = widget.repository.currentStudentActiveBlockingOd;
    if (blockingOd != null) {
      _showActiveOdBlockedModal(context, blockingOd);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ApplyOdScreen(repository: widget.repository),
      ),
    );
  }

  void _showDirectMentorBlockedModal(BuildContext context, String reason) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(22),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA), width: 2),
              ),
              child: const Icon(
                Icons.block_rounded,
                color: Color(0xFFDC2626),
                size: 38,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'OD Access Blocked',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFFDC2626),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Text(
                'ACTION BY FACULTY MENTOR',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFDC2626),
                  letterSpacing: 0.3,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Your faculty mentor has blocked your account from applying for On-Duty (OD) passes.\n\nReason:\n"$reason"\n\nPlease contact your assigned faculty counselor to discuss and request an unblock.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Understood', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCertificateBlockedModal(BuildContext context, OdRequest proofBlocking) {
    final isSubmitted = proofBlocking.completionProofStatus == 'submitted';
    final isRejected = proofBlocking.completionProofStatus == 'rejected';

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(22),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isSubmitted ? const Color(0xFFEEF2FF) : const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSubmitted
                    ? Icons.hourglass_top_rounded
                    : (isRejected ? Icons.highlight_off_rounded : Icons.lock_rounded),
                color: isSubmitted ? const Color(0xFF4F46E5) : const Color(0xFFDC2626),
                size: 40,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isSubmitted
                  ? 'Awaiting Mentor Verification'
                  : (isRejected ? 'Proof Rejected by Mentor' : 'OD Application Blocked'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isSubmitted ? const Color(0xFFEEF2FF) : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSubmitted ? const Color(0xFFA5B4FC) : const Color(0xFFFCA5A5),
                ),
              ),
              child: Text(
                isSubmitted
                    ? 'PROOF UNDER REVIEW'
                    : (isRejected ? 'RE-UPLOAD REQUIRED' : 'PARTICIPANT / WINNER PROOF REQUIRED'),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isSubmitted ? const Color(0xFF4338CA) : const Color(0xFFDC2626),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isSubmitted
                  ? 'You have uploaded your ${proofBlocking.completionProofDisplayTitle} for "${proofBlocking.eventName}".\n\n'
                    'It has been transferred to your mentor (${proofBlocking.mentorName.isNotEmpty ? proofBlocking.mentorName : "Class Mentor"}). Per SRM regulations, once your mentor verifies and approves your proof, your OD applying access will be immediately unblocked.'
                  : (isRejected
                      ? 'Your mentor rejected the certificate for "${proofBlocking.eventName}":\n\n'
                        '"${proofBlocking.completionMentorRemarks ?? "Proof document invalid or unreadable"}"\n\n'
                        'Please re-upload a clear participant or winner certificate to unblock OD applications.'
                      : 'Per SRM institutional policy, students who receive an OD Pass for ANY category (${proofBlocking.effectiveCategoryDisplay}, Hackathons, Symposiums, Workshops, Sports, Conferences, Internships, Cultural, etc.) must submit proof of participation or winner / completion certificate once the event date concludes.\n\n'
                        'Because your OD for "${proofBlocking.eventName}" concluded on ${DateFormat('dd MMM yyyy').format(proofBlocking.endDate)} without verified proof, further OD applications are restricted until your mentor verifies your certificate or grants an unblock exemption.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    child: const Text('Dismiss', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: isSubmitted
                      ? ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(dialogCtx).pop();
                            DocumentViewerHelper.openCertificateDocument(context, proofBlocking);
                          },
                          icon: const Icon(Icons.remove_red_eye_rounded, size: 16),
                          label: const Text('View Proof'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4F46E5),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        )
                      : ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(dialogCtx).pop();
                            CertificateUploadDialog.show(
                              context,
                              request: proofBlocking,
                              repository: widget.repository,
                            );
                          },
                          icon: const Icon(Icons.upload_file_rounded, size: 16),
                          label: Text(isRejected ? 'Re-upload Proof' : 'Upload Proof'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showActiveOdBlockedModal(BuildContext context, OdRequest blockingOd) {
    final endFormatted = DateFormat('dd MMM yyyy').format(blockingOd.endDate);
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(22),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.calendar_month_rounded,
                color: AppColors.warning,
                size: 38,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Active OD in Progress',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'You currently have an active sanctioned OD application (${blockingOd.id} for "${blockingOd.eventName}") scheduled until $endFormatted.\n\nPer university policy, students may only submit a new OD application once the current event date has concluded.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryLight,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Understood', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAcademicSetupModal(BuildContext context, UserProfile user) {
    final nameController = TextEditingController(
      text: user.name.isNotEmpty && user.name != 'Student User' ? user.name : '',
    );
    final emailController = TextEditingController(
      text: user.email,
    );
    final initialRoll = user.rollNumber.isNotEmpty
        ? user.rollNumber
        : (SupabaseConfig.extractRegisterNumberFromEmail(user.email) ?? '');
    final regController = TextEditingController(
      text: initialRoll,
    );
    String selectedDepartment = (user.department.isNotEmpty)
        ? SrmDirectory.findDepartment(user.department).name
        : SrmDirectory.departments.first.name;
    int selectedYear = user.year > 0 ? user.year : 2;
    String selectedSection = user.section.isNotEmpty ? user.section : 'A';
    int selectedBatch = user.batchNumber > 0 ? user.batchNumber : 1;
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final currentDept = SrmDirectory.findDepartment(selectedDepartment);
            final mentorsForSection = SrmDirectory.getMentorsForSection(
              selectedSection,
              year: selectedYear,
              department: selectedDepartment,
            );
            final currentMentor = SrmDirectory.getMentorFor(
              year: selectedYear,
              section: selectedSection,
              batchNumber: selectedBatch,
              department: selectedDepartment,
            );

            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.school_rounded, color: Color(0xFF1565C0), size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Student & Mentor Setup',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                              ),
                              Text(
                                'Enter all details required for the student profile & mentor assignment',
                                style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 1. Student Full Name
                    const Text(
                      'Full Name (as per SRM records) *',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        hintText: 'Enter your full name',
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. SRM Registration Number
                    const Text(
                      'SRM Registration Number *',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: regController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        hintText: 'e.g. RA2511003050157',
                        prefixIcon: const Icon(Icons.badge_outlined, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                      onChanged: (val) {
                        final suggested = SrmDirectory.suggestBatchFromRegisterNumber(val);
                        setModalState(() {
                          selectedBatch = suggested;
                        });
                      },
                    ),
                    const SizedBox(height: 14),

                    // 3. Email Address
                    const Text(
                      'Email Address *',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        hintText: 'e.g. student@srmist.edu.in',
                        prefixIcon: const Icon(Icons.mail_outline_rounded, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. Department Selection
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Department / Branch *',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Text(
                            currentDept.code,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF1565C0)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Department Dropdown Picker
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: SrmDirectory.departments.any((d) => d.name == selectedDepartment)
                              ? selectedDepartment
                              : SrmDirectory.departments.first.name,
                          isExpanded: true,
                          icon: const SizedBox.shrink(),
                          iconSize: 0,
                          borderRadius: BorderRadius.circular(14),
                          items: SrmDirectory.departments.map((dept) {
                            final isCurr = dept.name == selectedDepartment;
                            return DropdownMenuItem<String>(
                              value: dept.name,
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: isCurr ? const Color(0xFF1565C0) : const Color(0xFFE2E8F0),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      dept.icon,
                                      size: 15,
                                      color: isCurr ? Colors.white : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          dept.name,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: isCurr ? FontWeight.w800 : FontWeight.w600,
                                            color: isCurr ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          dept.shortName,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: isCurr ? const Color(0xFF1565C0) : const Color(0xFF64748B),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isCurr ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isCurr ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Text(
                                      dept.code,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: isCurr ? const Color(0xFF1565C0) : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                selectedDepartment = val;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Quick-Select Department Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: SrmDirectory.departments.map((info) {
                          final isChosen = selectedDepartment == info.name;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () {
                                setModalState(() {
                                  selectedDepartment = info.name;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
                                decoration: BoxDecoration(
                                  color: isChosen ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isChosen ? const Color(0xFF1565C0) : const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      info.icon,
                                      size: 12,
                                      color: isChosen ? Colors.white : const Color(0xFF475569),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      info.shortName,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: isChosen ? FontWeight.w800 : FontWeight.w600,
                                        color: isChosen ? Colors.white : const Color(0xFF334155),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 5. Academic Year Selection
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            'Academic Year & Sem',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                          ),
                        ),
                        Text(
                          'Semester ${selectedYear == 2 ? 3 : (selectedYear * 2) - 1}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1565C0)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [1, 2, 3, 4].map((y) {
                        final isSelected = selectedYear == y;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              onTap: () => setModalState(() {
                                selectedYear = y;
                                final validSections = SrmDirectory.getSectionsForYear(y);
                                if (!validSections.contains(selectedSection)) {
                                  selectedSection = validSections.first;
                                }
                              }),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: Text(
                                  y == 1 ? '1st Yr' : y == 2 ? '2nd Yr' : y == 3 ? '3rd Yr' : '4th Yr',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected ? Colors.white : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // 6. Section Selection (Year 2: A to H, Year 1, 3, 4: A to F)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            '${currentDept.shortName} Section (${selectedYear == 2 ? "A to H" : "A to F"})',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                          ),
                        ),
                        Text(
                          'Section $selectedSection',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF1565C0)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SrmDirectory.getSectionsForYear(selectedYear).map((sec) {
                        final isSelected = selectedSection == sec;
                        return InkWell(
                          onTap: () => setModalState(() => selectedSection = sec),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFCBD5E1),
                                width: isSelected ? 1.8 : 1,
                              ),
                            ),
                            child: Text(
                              sec,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: isSelected ? Colors.white : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),

                    // 7. Batch & Mentor Selection (2 mentors per section)
                    const Text(
                      'Batch Counselor / Mentor (2 per section)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 8),
                    ...mentorsForSection.map((mentor) {
                      final isSelected = selectedBatch == mentor.batchNumber;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFE2E8F0),
                            width: isSelected ? 1.8 : 1,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setModalState(() => selectedBatch = mentor.batchNumber);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected ? const Color(0xFF1565C0) : const Color(0xFF94A3B8),
                                      width: isSelected ? 6 : 2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              mentor.name,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                                color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF334155),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFF1565C0) : const Color(0xFFE2E8F0),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              mentor.rollRange,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                                color: isSelected ? Colors.white : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Cabin: ${mentor.cabin} • ${mentor.department} • ${mentor.email}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),

                    // Confirm & Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: isSaving ? null : () async {
                          final fullName = nameController.text.trim();
                          final email = emailController.text.trim();
                          final reg = regController.text.trim();

                          if (fullName.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter your Full Name'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return;
                          }
                          if (email.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter your Email Address'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return;
                          }
                          if (reg.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter your SRM Registration Number (e.g. RA25...)'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return;
                          }

                          setModalState(() => isSaving = true);

                          final result = await widget.repository.updateStudentAcademicProfile(
                            fullName: fullName,
                            email: email,
                            registerNumber: reg.toUpperCase(),
                            department: selectedDepartment,
                            year: selectedYear,
                            semester: selectedYear == 2 ? 3 : (selectedYear * 2) - 1,
                            section: selectedSection,
                            batchNumber: selectedBatch,
                          );

                          setModalState(() => isSaving = false);

                          if (!context.mounted) return;

                          if (result.success) {
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Student profile saved successfully! ${currentDept.shortName} • Mentor assigned: ${currentMentor.name}'),
                                backgroundColor: const Color(0xFF1565C0),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Error saving profile: ${result.error}'),
                                backgroundColor: Colors.redAccent,
                                duration: const Duration(seconds: 5),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1565C0),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                              )
                            : const Text(
                                'Save & Confirm Profile',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
