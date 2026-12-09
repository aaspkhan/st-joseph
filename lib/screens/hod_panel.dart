// ignore_for_file: unused_element
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/od_models.dart';
import '../models/srm_directory.dart';
import '../services/document_viewer_helper.dart';
import '../services/od_report_pdf_service.dart';
import '../services/od_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/approval_timeline.dart';
import '../widgets/status_badge.dart';
import 'od_pass_screen.dart';

class HodPanel extends StatefulWidget {
  final OdRepository repository;

  const HodPanel({
    super.key,
    required this.repository,
  });

  @override
  State<HodPanel> createState() => _HodPanelState();
}

class _HodPanelState extends State<HodPanel> {
  int _currentTabIndex = 0; // 0: OD Sanctions, 1: Monthly Report, 2: Department, 3: Profile
  String _selectedStatusFilter = 'All';
  int _selectedYearFilter = 0; // 0: All, 1: 1st Year, 2: 2nd Year, 3: 3rd Year, 4: 4th Year
  String _selectedSectionFilter = 'All'; // All, A, B, C, D, E, F, G, H
  DateTime? _inspectedDate = DateTime.now();
  bool _filterByDate = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  String _sectionSearchQuery = '';
  final TextEditingController _sectionSearchController = TextEditingController();
  int _deptTabSelectedYear = 2;

  // ==========================================
  // MONTHLY REPORT CONSOLE STATE
  // ==========================================
  int _reportMonth = DateTime.now().month;
  int _reportYear = DateTime.now().year;
  bool _reportAllMonths = false;
  String _reportStatusFilter = 'Approved'; // 'Approved' (Default: Students who went), 'All', 'Pending', 'Declined'
  int _reportYearFilter = 0; // 0: All Years, 1: 1st Year, 2: 2nd Year, 3: 3rd Year, 4: 4th Year
  String _reportSectionFilter = 'All'; // 'All', 'A', 'B', 'C', ...
  OdCategory? _reportCategoryFilter; // null = All Categories, or specific Category
  String _reportHackathonScopeFilter = 'All'; // 'All', 'Internal Hackathon', 'External Hackathon'
  String _reportSearchQuery = '';
  final TextEditingController _reportSearchController = TextEditingController();
  int _reportTabSelectedYear = 2; // Academic year viewed in Section distribution

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepoUpdated);
    widget.repository.fetchMentorsFromSupabase();
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoUpdated);
    _searchController.dispose();
    _sectionSearchController.dispose();
    _reportSearchController.dispose();
    super.dispose();
  }

  void _onRepoUpdated() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hod = widget.repository.currentUser;
    final allRequests = widget.repository.hodRequests;
    final pendingQueue = widget.repository.hodPendingQueue;
    final approvedList = allRequests.where((r) => r.status == OdStatus.approved).toList();
    final rejectedList = allRequests.where((r) => r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor).toList();

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          _buildSanctionsTab(hod, allRequests, pendingQueue, approvedList, rejectedList),
          _buildMonthlyReportTab(allRequests, hod),
          _buildDepartmentTab(allRequests),
          _buildProfileTab(hod, approvedList.length, allRequests.length),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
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
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingQueue.isNotEmpty,
                label: Text('${pendingQueue.length}'),
                backgroundColor: AppColors.warning,
                textColor: Colors.white,
                child: const Icon(Icons.verified_user_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingQueue.isNotEmpty,
                label: Text('${pendingQueue.length}'),
                backgroundColor: AppColors.warning,
                textColor: Colors.white,
                child: const Icon(Icons.verified_user_rounded, color: AppColors.primaryLight),
              ),
              label: 'OD Sanctions',
            ),
            const NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              selectedIcon: Icon(Icons.analytics_rounded, color: AppColors.primaryLight),
              label: 'Monthly Report',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_balance_outlined),
              selectedIcon: Icon(Icons.account_balance_rounded, color: AppColors.primaryLight),
              label: 'Department',
            ),
            const NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings_rounded, color: AppColors.primaryLight),
              label: 'HOD Profile',
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 0: OD SANCTIONS QUEUE
  // ==========================================
  Widget _buildSanctionsTab(
    UserProfile hod,
    List<OdRequest> allRequests,
    List<OdRequest> pendingQueue,
    List<OdRequest> approvedList,
    List<OdRequest> rejectedList,
  ) {
    final activeDate = _inspectedDate ?? DateTime.now();
    final requestsOnActiveDate = allRequests.where((r) => _isRequestActiveOnDate(r, activeDate)).toList();
    final y1Active = requestsOnActiveDate.where((r) => r.year == 1).length;
    final y2Active = requestsOnActiveDate.where((r) => r.year == 2).length;
    final y3Active = requestsOnActiveDate.where((r) => r.year == 3).length;
    final y4Active = requestsOnActiveDate.where((r) => r.year == 4).length;
    final approvedOnActiveDate = requestsOnActiveDate.where((r) => r.status == OdStatus.approved).length;
    final pendingOnActiveDate = requestsOnActiveDate.where((r) => r.status == OdStatus.pendingHod).length;

    final filtered = allRequests.where((r) {
      if (_selectedStatusFilter == 'Pending' && r.status != OdStatus.pendingHod) {
        return false;
      }
      if (_selectedStatusFilter == 'Approved' && r.status != OdStatus.approved) {
        return false;
      }
      if (_selectedStatusFilter == 'Declined' &&
          r.status != OdStatus.rejectedHod &&
          r.status != OdStatus.rejectedMentor) {
        return false;
      }
      if (_selectedYearFilter != 0 && r.year != _selectedYearFilter) {
        return false;
      }
      if (_selectedSectionFilter != 'All' && r.section.toUpperCase() != _selectedSectionFilter.toUpperCase()) {
        return false;
      }
      if (_filterByDate && _inspectedDate != null) {
        if (!_isRequestActiveOnDate(r, _inspectedDate!)) {
          return false;
        }
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchStudent = r.studentName.toLowerCase().contains(q);
        final matchRoll = r.rollNumber.toLowerCase().contains(q);
        final matchEvent = r.eventName.toLowerCase().contains(q);
        final matchMentor = r.mentorName.toLowerCase().contains(q);
        final matchSec = r.yearSection.toLowerCase().contains(q);
        if (!matchStudent && !matchRoll && !matchEvent && !matchMentor && !matchSec) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchOdRequestsFromSupabase();
      },
      child: CustomScrollView(
        slivers: [
          // Sleek Header & Metrics
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEPARTMENT SANCTION CONSOLE • CSE',
                              style: TextStyle(
                                color: AppColors.primaryLight.withValues(alpha: 0.85),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Dr.S.Kanaga Suba Raja',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Executive Monthly Report Button
                      InkWell(
                        onTap: () => setState(() => _currentTabIndex = 1),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF93C5FD)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.analytics_rounded, size: 15, color: Color(0xFF1565C0)),
                              SizedBox(width: 5),
                              Text(
                                'Monthly Report',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1565C0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.security_rounded, size: 14, color: AppColors.primary),
                            SizedBox(width: 4),
                            Text(
                              'HOD',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Dept. of Computer Science & Engineering • Final Sanctioning Authority',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 18),

                  // Executive Statistics Cards
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Pending Sanction',
                          value: '${pendingQueue.length}',
                          subtitle: 'Mentor Endorsed',
                          icon: Icons.assignment_late_rounded,
                          color: AppColors.warning,
                          isUrgent: pendingQueue.isNotEmpty,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Sanctioned ODs',
                          value: '${approvedList.length}',
                          subtitle: 'Digital Passes Live',
                          icon: Icons.verified_user_rounded,
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Active Today',
                          value: '${allRequests.where((r) => _isRequestActiveOnDate(r, DateTime.now()) && r.status == OdStatus.approved).length}',
                          subtitle: 'Students Out on OD',
                          icon: Icons.today_rounded,
                          color: const Color(0xFF0284C7),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricCard(
                          title: 'Term Total',
                          value: '${allRequests.length}',
                          subtitle: 'CSE Records',
                          icon: Icons.analytics_rounded,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ========================================================
                  // DATE INTELLIGENCE & YEAR-WISE DAILY OD ROSTER
                  // ========================================================
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _filterByDate ? const Color(0xFF1565C0) : AppColors.cardBorder,
                        width: _filterByDate ? 1.5 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header with Date Controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.calendar_month_rounded, size: 16, color: Color(0xFF1565C0)),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'DAILY OD ROSTER & YEAR INTELLIGENCE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                            InkWell(
                              onTap: () {
                                setState(() => _filterByDate = !_filterByDate);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _filterByDate ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _filterByDate ? Icons.check_circle_rounded : Icons.filter_alt_outlined,
                                      size: 13,
                                      color: _filterByDate ? Colors.white : AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _filterByDate ? 'Date Filter ON' : 'Filter by Date',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: _filterByDate ? Colors.white : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Date Quick Chips
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildDateQuickChip(
                                label: 'Today (${DateFormat('dd MMM').format(DateTime.now())})',
                                isSelected: _isSameDay(_inspectedDate, DateTime.now()) && _filterByDate,
                                onTap: () {
                                  setState(() {
                                    _inspectedDate = DateTime.now();
                                    _filterByDate = true;
                                  });
                                },
                              ),
                              const SizedBox(width: 6),
                              _buildDateQuickChip(
                                label: 'Tomorrow',
                                isSelected: _isSameDay(_inspectedDate, DateTime.now().add(const Duration(days: 1))) && _filterByDate,
                                onTap: () {
                                  setState(() {
                                    _inspectedDate = DateTime.now().add(const Duration(days: 1));
                                    _filterByDate = true;
                                  });
                                },
                              ),
                              const SizedBox(width: 6),
                              _buildDateQuickChip(
                                label: 'Pick Date 📅',
                                isSelected: !_isSameDay(_inspectedDate, DateTime.now()) &&
                                    !_isSameDay(_inspectedDate, DateTime.now().add(const Duration(days: 1))) &&
                                    _filterByDate,
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _inspectedDate ?? DateTime.now(),
                                    firstDate: DateTime.now().subtract(const Duration(days: 90)),
                                    lastDate: DateTime.now().add(const Duration(days: 180)),
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      _inspectedDate = picked;
                                      _filterByDate = true;
                                    });
                                  }
                                },
                              ),
                              if (_filterByDate) ...[
                                const SizedBox(width: 6),
                                _buildDateQuickChip(
                                  label: 'Show All Dates ✕',
                                  isClear: true,
                                  onTap: () {
                                    setState(() => _filterByDate = false);
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Active Date Banner
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.event_available_rounded, size: 14, color: Color(0xFF1565C0)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Inspected Date: ${DateFormat('EEEE, dd MMMM yyyy').format(activeDate)}',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF93C5FD)),
                                ),
                                child: Text(
                                  '${requestsOnActiveDate.length} Students on OD',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF1565C0)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // 4 Year KPI Breakdown Cards
                        Row(
                          children: [
                            Expanded(
                              child: _buildYearRosterCard(
                                yearNum: 1,
                                yearLabel: '1st Year',
                                count: y1Active,
                                subLabel: 'B.Tech CSE',
                                color: const Color(0xFF0284C7),
                                isSelected: _selectedYearFilter == 1,
                                onTap: () {
                                  setState(() => _selectedYearFilter = _selectedYearFilter == 1 ? 0 : 1);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildYearRosterCard(
                                yearNum: 2,
                                yearLabel: '2nd Year',
                                count: y2Active,
                                subLabel: 'B.Tech CSE',
                                color: const Color(0xFF1565C0),
                                isSelected: _selectedYearFilter == 2,
                                onTap: () {
                                  setState(() => _selectedYearFilter = _selectedYearFilter == 2 ? 0 : 2);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildYearRosterCard(
                                yearNum: 3,
                                yearLabel: '3rd Year',
                                count: y3Active,
                                subLabel: 'B.Tech CSE',
                                color: const Color(0xFF7C3AED),
                                isSelected: _selectedYearFilter == 3,
                                onTap: () {
                                  setState(() => _selectedYearFilter = _selectedYearFilter == 3 ? 0 : 3);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildYearRosterCard(
                                yearNum: 4,
                                yearLabel: '4th Year',
                                count: y4Active,
                                subLabel: 'B.Tech CSE',
                                color: const Color(0xFF0D9488),
                                isSelected: _selectedYearFilter == 4,
                                onTap: () {
                                  setState(() => _selectedYearFilter = _selectedYearFilter == 4 ? 0 : 4);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap any year box above to filter list. Active ODs on date: $approvedOnActiveDate approved • $pendingOnActiveDate pending HOD',
                          style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Real-time Search Box
                  Container(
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
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search by student name, register no, mentor, or event...',
                        hintStyle: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textSecondary),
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
                  const SizedBox(height: 12),

                  // Academic Year Quick Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildYearFilterChip(0, 'All Years', allRequests.length),
                        const SizedBox(width: 6),
                        _buildYearFilterChip(1, '1st Year', allRequests.where((r) => r.year == 1).length),
                        const SizedBox(width: 6),
                        _buildYearFilterChip(2, '2nd Year', allRequests.where((r) => r.year == 2).length),
                        const SizedBox(width: 6),
                        _buildYearFilterChip(3, '3rd Year', allRequests.where((r) => r.year == 3).length),
                        const SizedBox(width: 6),
                        _buildYearFilterChip(4, '4th Year', allRequests.where((r) => r.year == 4).length),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Section Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'].map((sec) {
                        final isSel = _selectedSectionFilter == sec;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () => setState(() => _selectedSectionFilter = sec),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: isSel ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSel ? const Color(0xFF1565C0) : const Color(0xFFCBD5E1),
                                ),
                              ),
                              child: Text(
                                sec == 'All' ? 'All Sections' : 'Sec $sec',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                                  color: isSel ? Colors.white : const Color(0xFF334155),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Status Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterPill('All', allRequests.length),
                        const SizedBox(width: 8),
                        _buildFilterPill('Pending', pendingQueue.length, isWarning: true),
                        const SizedBox(width: 8),
                        _buildFilterPill('Approved', approvedList.length, isSuccess: true),
                        const SizedBox(width: 8),
                        _buildFilterPill('Declined', rejectedList.length, isError: true),
                      ],
                    ),
                  ),

                  // Bulk Sanction Action Banner
                  if (pendingQueue.isNotEmpty && _selectedStatusFilter != 'Approved' && _selectedStatusFilter != 'Declined')
                    Container(
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.bolt_rounded, color: Color(0xFFD97706), size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${pendingQueue.length} Mentor-Endorsed ODs Awaiting HOD',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                                ),
                                const Text(
                                  'Ready for final departmental sanction & digital pass generation',
                                  style: TextStyle(fontSize: 11, color: Color(0xFFB45309)),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () => _openBulkSanctionModal(pendingQueue),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: Text(
                              'Sanction All (${pendingQueue.length})',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Requests List
          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _selectedStatusFilter == 'Pending'
                            ? Icons.check_circle_outline_rounded
                            : Icons.folder_open_rounded,
                        size: 52,
                        color: _selectedStatusFilter == 'Pending' ? AppColors.success : AppColors.textSecondary,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _selectedStatusFilter == 'Pending'
                            ? 'All Applications Fully Processed!'
                            : 'No matching OD records found',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _selectedStatusFilter == 'Pending'
                            ? 'All mentor-endorsed applications have received final HOD action.'
                            : 'Try adjusting your search query or filter chips.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final req = filtered[index];
                    return _buildHodApplicationCard(req);
                  },
                  childCount: filtered.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    bool isUrgent = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: isUrgent ? AppColors.warningBg : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isUrgent ? AppColors.warning.withValues(alpha: 0.4) : AppColors.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 18, color: color),
              if (isUrgent)
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.warning,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: isUrgent ? AppColors.warning : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPill(
    String label,
    int count, {
    bool isWarning = false,
    bool isSuccess = false,
    bool isError = false,
  }) {
    final isSelected = _selectedStatusFilter == label;
    Color activeColor = AppColors.primary;
    if (isWarning) activeColor = AppColors.warning;
    if (isSuccess) activeColor = AppColors.success;
    if (isError) activeColor = AppColors.error;

    return InkWell(
      onTap: () => setState(() => _selectedStatusFilter = label),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? activeColor : AppColors.cardBorder,
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.white : AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isRequestActiveOnDate(OdRequest r, DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final start = DateTime(r.startDate.year, r.startDate.month, r.startDate.day);
    final end = DateTime(r.endDate.year, r.endDate.month, r.endDate.day);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Widget _buildDateQuickChip({
    required String label,
    required VoidCallback onTap,
    bool isSelected = false,
    bool isClear = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isClear
              ? const Color(0xFFFEE2E2)
              : (isSelected ? const Color(0xFF1565C0) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isClear
                ? const Color(0xFFFCA5A5)
                : (isSelected ? const Color(0xFF1565C0) : const Color(0xFFCBD5E1)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isClear
                ? const Color(0xFFDC2626)
                : (isSelected ? Colors.white : const Color(0xFF334155)),
          ),
        ),
      ),
    );
  }

  Widget _buildYearRosterCard({
    required int yearNum,
    required String yearLabel,
    required int count,
    required String subLabel,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.12) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE2E8F0),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  yearLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? color : const Color(0xFF334155),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isSelected ? color : const Color(0xFF0F172A),
              ),
            ),
            Text(
              'on OD',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? color : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYearFilterChip(int year, String label, int count) {
    final isSel = _selectedYearFilter == year;
    return InkWell(
      onTap: () => setState(() => _selectedYearFilter = year),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSel ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSel ? const Color(0xFF0F172A) : const Color(0xFFCBD5E1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                color: isSel ? Colors.white : const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: isSel ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: isSel ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBulkSanctionModal(List<OdRequest> pendingList) {
    final remarksController = TextEditingController(
      text: 'Sanctioned. Official CSE Digital OD Passes authorized for all endorsed applicants.',
    );
    bool isProcessing = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              expand: false,
              builder: (_, controller) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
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
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.playlist_add_check_rounded, color: Color(0xFF16A34A), size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bulk Sanction OD Applications (${pendingList.length})',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                                ),
                                const Text(
                                  'Authorize digital passes for all mentor-endorsed requests',
                                  style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // List of pending applications
                      Expanded(
                        child: ListView.separated(
                          controller: controller,
                          itemCount: pendingList.length,
                          separatorBuilder: (_, index) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final req = pendingList[idx];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: AppColors.primary,
                                    child: Text(
                                      req.studentName.isNotEmpty ? req.studentName[0].toUpperCase() : 'S',
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          req.studentName,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)),
                                        ),
                                        Text(
                                          '${req.rollNumber} • ${req.yearSection} • Mentor: ${req.mentorName}',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                        ),
                                        Text(
                                          'Event: ${req.eventName} (${DateFormat('dd MMM').format(req.startDate)} - ${DateFormat('dd MMM').format(req.endDate)})',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF1565C0), fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.verified_rounded, size: 18, color: Color(0xFF16A34A)),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: remarksController,
                        decoration: InputDecoration(
                          labelText: 'HOD Executive Endorsement Remarks',
                          hintText: 'Enter approval comments...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: isProcessing
                              ? null
                              : () async {
                                  final nav = Navigator.of(ctx);
                                  final messenger = ScaffoldMessenger.of(context);
                                  setModalState(() => isProcessing = true);
                                  for (final r in pendingList) {
                                    await widget.repository.hodApprove(r.id, remarksController.text);
                                  }
                                  if (!mounted) return;
                                  nav.pop();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text('Successfully sanctioned all ${pendingList.length} applications! Digital passes issued.'),
                                      backgroundColor: const Color(0xFF16A34A),
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: isProcessing
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(
                                  'Approve & Issue Digital Passes (${pendingList.length})',
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _openExecutiveReportModal(List<OdRequest> allRequests, UserProfile hod) {
    final approved = allRequests.where((r) => r.status == OdStatus.approved).toList();
    final pending = allRequests.where((r) => r.status == OdStatus.pendingHod).toList();
    final rejected = allRequests.where((r) => r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor).toList();

    // Year breakdown
    final y1Total = allRequests.where((r) => r.year == 1).length;
    final y1App = approved.where((r) => r.year == 1).length;
    final y1Pend = pending.where((r) => r.year == 1).length;
    final y1Rej = rejected.where((r) => r.year == 1).length;

    final y2Total = allRequests.where((r) => r.year == 2).length;
    final y2App = approved.where((r) => r.year == 2).length;
    final y2Pend = pending.where((r) => r.year == 2).length;
    final y2Rej = rejected.where((r) => r.year == 2).length;

    final y3Total = allRequests.where((r) => r.year == 3).length;
    final y3App = approved.where((r) => r.year == 3).length;
    final y3Pend = pending.where((r) => r.year == 3).length;
    final y3Rej = rejected.where((r) => r.year == 3).length;

    final y4Total = allRequests.where((r) => r.year == 4).length;
    final y4App = approved.where((r) => r.year == 4).length;
    final y4Pend = pending.where((r) => r.year == 4).length;
    final y4Rej = rejected.where((r) => r.year == 4).length;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.90,
          maxChildSize: 0.96,
          minChildSize: 0.6,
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
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // SRM Header
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SRM INSTITUTE OF SCIENCE & TECHNOLOGY',
                                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Department of Computer Science & Engineering',
                                style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF334155)),
                            ),
                            child: const Text(
                              'SENATE AUDIT',
                              style: TextStyle(color: Color(0xFF38BDF8), fontSize: 10, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'OD Clearance & Attendance Exemption Summary Report • Academic Year 2025-2026',
                        style: TextStyle(color: Colors.grey.shade300, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Signatory: ${hod.name} • HOD CSE • Generated: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Report KPI Cards
                Row(
                  children: [
                    _buildReportStatTile('Total Applications', '${allRequests.length}', const Color(0xFF1565C0)),
                    const SizedBox(width: 8),
                    _buildReportStatTile('Sanctioned ODs', '${approved.length}', const Color(0xFF16A34A)),
                    const SizedBox(width: 8),
                    _buildReportStatTile('Pending Review', '${pending.length}', const Color(0xFFD97706)),
                    const SizedBox(width: 8),
                    _buildReportStatTile('Declined', '${rejected.length}', const Color(0xFFDC2626)),
                  ],
                ),
                const SizedBox(height: 20),

                // Year-Wise Audit Table
                const Text(
                  'ACADEMIC YEAR-WISE OD DISTRIBUTION',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155), letterSpacing: 0.8),
                ),
                const SizedBox(height: 8),
                Table(
                  border: TableBorder.all(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(10)),
                  columnWidths: const {
                    0: FlexColumnWidth(2.5),
                    1: FlexColumnWidth(1.2),
                    2: FlexColumnWidth(1.2),
                    3: FlexColumnWidth(1.2),
                    4: FlexColumnWidth(1.2),
                  },
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                      children: ['Class / Year', 'Total', 'Approved', 'Pending', 'Declined'].map((h) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          child: Text(
                            h,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
                          ),
                        );
                      }).toList(),
                    ),
                    _buildReportTableRow('1st Year CSE', '$y1Total', '$y1App', '$y1Pend', '$y1Rej'),
                    _buildReportTableRow('2nd Year CSE', '$y2Total', '$y2App', '$y2Pend', '$y2Rej'),
                    _buildReportTableRow('3rd Year CSE', '$y3Total', '$y3App', '$y3Pend', '$y3Rej'),
                    _buildReportTableRow('4th Year CSE', '$y4Total', '$y4App', '$y4Pend', '$y4Rej'),
                  ],
                ),
                const SizedBox(height: 20),

                // Student Exemption Roster Preview
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'STUDENT ATTENDANCE EXEMPTION ROSTER',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155), letterSpacing: 0.8),
                    ),
                    Text(
                      '${allRequests.length} Records',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: allRequests.length,
                    separatorBuilder: (_, index) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    itemBuilder: (context, idx) {
                      final r = allRequests[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: Row(
                          children: [
                            Text('${idx + 1}.', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${r.studentName} (${r.rollNumber})',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  ),
                                  Text(
                                    '${r.yearSection} • ${r.eventName} • ${DateFormat('dd MMM').format(r.startDate)} - ${DateFormat('dd MMM').format(r.endDate)}',
                                    style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: r.status == OdStatus.approved
                                    ? const Color(0xFFDCFCE7)
                                    : (r.status == OdStatus.pendingHod ? const Color(0xFFFEF3C7) : const Color(0xFFFEE2E2)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                r.status == OdStatus.approved ? 'Sanctioned' : (r.status == OdStatus.pendingHod ? 'Pending' : 'Declined'),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: r.status == OdStatus.approved
                                      ? const Color(0xFF16A34A)
                                      : (r.status == OdStatus.pendingHod ? const Color(0xFFD97706) : const Color(0xFFDC2626)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),

                // Export Actions: Download PDF and Close
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _downloadAuditPdf(allRequests, hod),
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                        label: const Text('Download PDF'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('Close'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _downloadAuditPdf(List<OdRequest> requests, UserProfile hod, {String? periodLabel}) async {
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                SizedBox(width: 12),
                Text('Generating official PDF report...'),
              ],
            ),
            backgroundColor: Color(0xFF0F172A),
            duration: Duration(seconds: 2),
          ),
        );
      }

      await OdReportPdfService.downloadAuditPdf(
        requests: requests,
        hod: hod,
        periodLabel: periodLabel ?? _currentReportMonthLabel,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Official PDF report generated! Check your Downloads folder.'),
                ),
              ],
            ),
            backgroundColor: Color(0xFF16A34A),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error generating PDF report: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to download PDF: $e'),
            backgroundColor: const Color(0xFFDC2626),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Future<void> _printAuditPdf(List<OdRequest> requests, UserProfile hod, {String? periodLabel}) async {
    try {
      await OdReportPdfService.printAuditPdf(
        requests: requests,
        hod: hod,
        periodLabel: periodLabel ?? _currentReportMonthLabel,
      );
    } catch (e) {
      debugPrint('Error opening print preview: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to open print preview: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  String _generatePrintableAuditHtml(List<OdRequest> requests, UserProfile hod) {
    final approved = requests.where((r) => r.status == OdStatus.approved).toList();
    final y1Total = requests.where((r) => r.year == 1).length;
    final y1App = approved.where((r) => r.year == 1).length;
    final y2Total = requests.where((r) => r.year == 2).length;
    final y2App = approved.where((r) => r.year == 2).length;
    final y3Total = requests.where((r) => r.year == 3).length;
    final y3App = approved.where((r) => r.year == 3).length;
    final y4Total = requests.where((r) => r.year == 4).length;
    final y4App = approved.where((r) => r.year == 4).length;

    final dateStr = DateFormat('dd MMMM yyyy, hh:mm a').format(DateTime.now());

    final rowsHtml = StringBuffer();
    for (int i = 0; i < requests.length; i++) {
      final r = requests[i];
      final statusLabel = r.status == OdStatus.approved
          ? 'Sanctioned'
          : (r.status == OdStatus.pendingHod ? 'Pending HOD' : 'Declined');
      final statusColor = r.status == OdStatus.approved
          ? '#16a34a'
          : (r.status == OdStatus.pendingHod ? '#d97706' : '#dc2626');
      final startStr = DateFormat('dd MMM yyyy').format(r.startDate);
      final endStr = DateFormat('dd MMM yyyy').format(r.endDate);
      final dates = startStr == endStr ? startStr : '$startStr - $endStr';
      final categoryLabel = (r.customCategory != null && r.customCategory!.trim().isNotEmpty)
          ? r.customCategory!.trim()
          : (r.eventScopeLabel.isNotEmpty ? '${r.category.label} (${r.eventScopeLabel})' : r.category.label);

      rowsHtml.writeln('''
        <tr>
          <td style="text-align:center;">${i + 1}</td>
          <td><strong>${r.rollNumber}</strong></td>
          <td>${r.studentName}</td>
          <td>${r.formattedYearSection}</td>
          <td>$categoryLabel</td>
          <td>${r.eventName}</td>
          <td>${r.collegeOrVenue}</td>
          <td>$dates</td>
          <td style="text-align:center;">${r.totalDays}</td>
          <td style="color:$statusColor; font-weight:bold;">$statusLabel</td>
        </tr>
      ''');
    }

    return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>SRMIST CSE - OD Attendance Exemption Audit Report</title>
  <style>
    @page {
      size: A4 landscape;
      margin: 12mm 10mm 12mm 10mm;
    }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      color: #0f172a;
      margin: 0;
      padding: 16px;
      font-size: 11px;
      line-height: 1.4;
    }
    .header-table {
      width: 100%;
      border-bottom: 2.5px solid #1e3a8a;
      padding-bottom: 8px;
      margin-bottom: 12px;
    }
    .institute-title {
      font-size: 16px;
      font-weight: 800;
      color: #1e3a8a;
      letter-spacing: 0.5px;
      text-transform: uppercase;
    }
    .dept-title {
      font-size: 13px;
      font-weight: 700;
      color: #334155;
    }
    .report-title {
      font-size: 12px;
      font-weight: 800;
      color: #047857;
      margin-top: 4px;
      letter-spacing: 0.4px;
    }
    .meta-box {
      background: #f8fafc;
      border: 1px solid #e2e8f0;
      border-radius: 6px;
      padding: 8px 12px;
      margin-bottom: 12px;
      font-size: 11px;
    }
    .year-table, .data-table {
      width: 100%;
      border-collapse: collapse;
      margin-bottom: 14px;
    }
    .year-table th, .year-table td, .data-table th, .data-table td {
      border: 1px solid #cbd5e1;
      padding: 5px 7px;
      font-size: 10px;
    }
    .data-table th, .year-table th {
      background-color: #f1f5f9;
      font-weight: 800;
      text-transform: uppercase;
      color: #334155;
    }
    .data-table tr:nth-child(even) {
      background-color: #f8fafc;
    }
    .signature-section {
      margin-top: 20px;
      display: flex;
      justify-content: space-between;
      page-break-inside: avoid;
    }
    .sig-box {
      border-top: 1.5px solid #334155;
      padding-top: 4px;
      width: 240px;
      text-align: center;
      font-size: 10.5px;
      font-weight: 700;
    }
    @media print {
      body {
        padding: 0;
      }
      .no-print {
        display: none !important;
      }
    }
  </style>
  <script>
    window.onload = function() {
      setTimeout(function() {
        window.print();
      }, 400);
    };
  </script>
</head>
<body>
  <table class="header-table">
    <tr>
      <td>
        <div class="institute-title">SRM Institute of Science and Technology</div>
        <div class="dept-title">Department of Computer Science & Engineering • Kattankulathur Campus</div>
        <div class="report-title">OFFICIAL OD CLEARANCE & ATTENDANCE EXEMPTION SENATE AUDIT REPORT</div>
      </td>
      <td style="text-align: right; vertical-align: top;">
        <span style="display:inline-block; padding: 4px 8px; background: #e0f2fe; color: #0369a1; border-radius: 4px; font-weight: 800; font-size: 10px;">INSTITUTIONAL SENATE COPY</span>
      </td>
    </tr>
  </table>

  <div class="meta-box">
    <strong>Signatory Authority:</strong> ${hod.name} (Head of Department, CSE) &nbsp;|&nbsp;
    <strong>Generated Date:</strong> $dateStr &nbsp;|&nbsp;
    <strong>Academic Year:</strong> 2025-2026 &nbsp;|&nbsp;
    <strong>Total Records:</strong> ${requests.length} Applications
  </div>

  <table class="year-table">
    <thead>
      <tr>
        <th>Class / Academic Year</th>
        <th>Total Applications</th>
        <th>Approved (Sanctioned)</th>
        <th>Pending HOD Review</th>
        <th>Declined</th>
      </tr>
    </thead>
    <tbody>
      <tr><td>1st Year CSE</td><td style="text-align:center;">$y1Total</td><td style="text-align:center; font-weight:bold; color:#16a34a;">$y1App</td><td style="text-align:center; color:#d97706;">${requests.where((r) => r.year == 1 && r.status == OdStatus.pendingHod).length}</td><td style="text-align:center; color:#dc2626;">${requests.where((r) => r.year == 1 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length}</td></tr>
      <tr><td>2nd Year CSE</td><td style="text-align:center;">$y2Total</td><td style="text-align:center; font-weight:bold; color:#16a34a;">$y2App</td><td style="text-align:center; color:#d97706;">${requests.where((r) => r.year == 2 && r.status == OdStatus.pendingHod).length}</td><td style="text-align:center; color:#dc2626;">${requests.where((r) => r.year == 2 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length}</td></tr>
      <tr><td>3rd Year CSE</td><td style="text-align:center;">$y3Total</td><td style="text-align:center; font-weight:bold; color:#16a34a;">$y3App</td><td style="text-align:center; color:#d97706;">${requests.where((r) => r.year == 3 && r.status == OdStatus.pendingHod).length}</td><td style="text-align:center; color:#dc2626;">${requests.where((r) => r.year == 3 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length}</td></tr>
      <tr><td>4th Year CSE</td><td style="text-align:center;">$y4Total</td><td style="text-align:center; font-weight:bold; color:#16a34a;">$y4App</td><td style="text-align:center; color:#d97706;">${requests.where((r) => r.year == 4 && r.status == OdStatus.pendingHod).length}</td><td style="text-align:center; color:#dc2626;">${requests.where((r) => r.year == 4 && (r.status == OdStatus.rejectedHod || r.status == OdStatus.rejectedMentor)).length}</td></tr>
    </tbody>
  </table>

  <div style="font-weight: 800; font-size: 11px; margin-bottom: 6px; color: #1e293b; text-transform: uppercase;">Student Attendance Exemption Roster (${requests.length} Students)</div>
  <table class="data-table">
    <thead>
      <tr>
        <th style="width: 25px;">#</th>
        <th>Register No.</th>
        <th>Student Name</th>
        <th>Class / Section</th>
        <th>Category</th>
        <th>Event / Competition Name</th>
        <th>Venue</th>
        <th>Dates</th>
        <th style="width: 35px;">Days</th>
        <th style="width: 70px;">Status</th>
      </tr>
    </thead>
    <tbody>
      ${rowsHtml.toString()}
    </tbody>
  </table>

  <div class="signature-section">
    <div class="sig-box">
      Faculty Counselors / Mentors<br>
      <span style="font-size: 9px; font-weight: normal; color: #64748b;">Verified with Attendance Records</span>
    </div>
    <div class="sig-box">
      ${hod.name}<br>
      Head of the Department, CSE<br>
      <span style="font-size: 9px; font-weight: normal; color: #64748b;">Authorized Signatory • SRMIST</span>
    </div>
  </div>
</body>
</html>
''';
  }

  String _generateCsvReport(List<OdRequest> requests, UserProfile hod) {
    final buffer = StringBuffer();
    buffer.writeln('SRM INSTITUTE OF SCIENCE AND TECHNOLOGY - DEPARTMENT OF COMPUTER SCIENCE & ENGINEERING');
    buffer.writeln('OFFICIAL OD ATTENDANCE EXEMPTION & SENATE AUDIT REPORT');
    buffer.writeln('Head of Department: ${hod.name}');
    buffer.writeln('Generated Date: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}');
    buffer.writeln('');
    buffer.writeln('Register Number,Student Name,Year,Section,Event Name,Venue,Start Date,End Date,Total Days,Session,Mentor Name,Status,Mentor Remarks,HOD Remarks');

    for (final r in requests) {
      final statusStr = r.status == OdStatus.approved
          ? 'Approved'
          : (r.status == OdStatus.pendingHod ? 'Pending HOD' : (r.status == OdStatus.pendingMentor ? 'Pending Mentor' : 'Declined'));
      final row = [
        '"${r.rollNumber}"',
        '"${r.studentName}"',
        '${r.year}',
        '"${r.section}"',
        '"${r.eventName.replaceAll('"', '""')}"',
        '"${r.collegeOrVenue.replaceAll('"', '""')}"',
        DateFormat('yyyy-MM-dd').format(r.startDate),
        DateFormat('yyyy-MM-dd').format(r.endDate),
        '${r.totalDays}',
        '"${r.session.name}"',
        '"${r.mentorName}"',
        '"$statusStr"',
        '"${(r.mentorRemarks ?? '').replaceAll('"', '""')}"',
        '"${(r.hodRemarks ?? '').replaceAll('"', '""')}"',
      ];
      buffer.writeln(row.join(','));
    }
    return buffer.toString();
  }

  Widget _buildReportStatTile(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: color)),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  TableRow _buildReportTableRow(String title, String total, String approved, String pending, String declined) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(title, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(total, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF1565C0))),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(approved, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF16A34A))),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(pending, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFD97706))),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(declined, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFFDC2626))),
        ),
      ],
    );
  }

  Widget _buildHodApplicationCard(OdRequest request) {
    final dateFormat = DateFormat('dd MMM');
    final startStr = dateFormat.format(request.startDate);
    final endStr = dateFormat.format(request.endDate);
    final dateDisplay = request.startDate == request.endDate ? startStr : '$startStr - $endStr';

    final isPendingHod = request.status == OdStatus.pendingHod;
    final isApproved = request.status == OdStatus.approved;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPendingHod
              ? AppColors.primaryLight.withValues(alpha: 0.5)
              : (isApproved ? AppColors.success.withValues(alpha: 0.35) : AppColors.cardBorder),
          width: isPendingHod || isApproved ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Badges Row (Using spaceBetween so they never overflow)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: CategoryBadge(category: request.category, customLabel: request.customCategory, isCompact: true)),
                const SizedBox(width: 6),
                StatusBadge(status: request.status, isCompact: true),
              ],
            ),
            const SizedBox(height: 12),

            // Student Avatar + Academic Credentials
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primaryDark,
                  child: Text(
                    request.studentName.isNotEmpty
                        ? request.studentName.substring(0, request.studentName.length >= 2 ? 2 : 1).toUpperCase()
                        : 'ST',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.studentName,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${request.rollNumber} • ${request.yearSection}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Event Details
            Text(
              request.eventName,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textSecondary),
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

            // Mentor Endorsement Card
            if (request.mentorRemarks != null && request.mentorRemarks!.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.verified_rounded, size: 16, color: AppColors.success),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mentor Endorsement (${request.mentorName})',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '"${request.mentorRemarks}"',
                            style: const TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: Color(0xFF334155),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Student Attached Document Proof
            if (request.attachedProofName.isNotEmpty) ...[
              InkWell(
                onTap: () => DocumentViewerHelper.openDocument(context, request, showActions: false),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: request.hasValidProofUrl
                          ? AppColors.primaryLight.withValues(alpha: 0.35)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        request.isProofImage ? Icons.image_rounded : Icons.picture_as_pdf_rounded,
                        size: 16,
                        color: AppColors.primaryLight,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              request.proofDisplayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                            ),
                            Text(
                              request.hasValidProofUrl
                                  ? (request.isProofImage ? 'Tap to preview document' : 'Tap to open document')
                                  : 'Attached Document',
                              style: const TextStyle(fontSize: 10, color: AppColors.primaryLight, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        request.isProofImage ? Icons.visibility_rounded : Icons.open_in_new_rounded,
                        size: 15,
                        color: AppColors.primaryLight,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Footer: Date Range + Action
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_month_rounded, size: 14, color: AppColors.primaryLight),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            dateDisplay,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text('(${request.totalDays}d)', style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (isPendingHod)
                    ElevatedButton.icon(
                      onPressed: () => _openHodApprovalModal(request),
                      icon: const Icon(Icons.gavel_rounded, size: 14),
                      label: const Text('Sanction'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    )
                  else if (isApproved)
                    InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OdPassScreen(
                              request: request,
                              hodName: widget.repository.currentUser.name,
                            ),
                          ),
                        );
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.qr_code_rounded, size: 16, color: AppColors.success),
                          SizedBox(width: 4),
                          Text(
                            'View Pass >',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    InkWell(
                      onTap: () => _openHodApprovalModal(request, readOnly: true),
                      child: const Text(
                        'Details >',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryLight),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: CLEAR MONTHLY REPORT & ANALYTICS
  // ==========================================
  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  String get _currentReportMonthLabel {
    if (_reportAllMonths) return 'Academic Year $_reportYear (All Months)';
    return '${_monthNames[_reportMonth - 1]} $_reportYear';
  }

  Widget _buildMonthlyReportTab(List<OdRequest> allRequests, UserProfile hod) {
    // 1. Base list filtered by selected Month & Status filter
    final monthBaseList = allRequests.where((r) {
      if (!_reportAllMonths) {
        final inFrom = r.startDate.year == _reportYear && r.startDate.month == _reportMonth;
        final inTo = r.endDate.year == _reportYear && r.endDate.month == _reportMonth;
        if (!inFrom && !inTo) return false;
      }
      if (_reportStatusFilter == 'Approved' && r.status != OdStatus.approved) return false;
      if (_reportStatusFilter == 'Pending' && r.status != OdStatus.pendingHod) return false;
      if (_reportStatusFilter == 'Declined' && (r.status != OdStatus.rejectedHod && r.status != OdStatus.rejectedMentor)) return false;
      return true;
    }).toList();

    // 2. Metrics on Base Month List
    final uniqueStudentsBase = monthBaseList.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet();
    final totalDaysBase = monthBaseList.fold<int>(0, (sum, r) => sum + r.totalDays);
    final activeSectionsBase = monthBaseList.map((r) => '${r.year}_${r.section.trim().toUpperCase()}').toSet();

    // Category Breakdown Counts
    final hackathons = monthBaseList.where((r) => r.isHackathon).toList();
    final hackathonStudents = hackathons.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;
    final internalHackathons = hackathons.where((r) => r.isInternalHackathon).toList();
    final externalHackathons = hackathons.where((r) => r.isExternalHackathon).toList();

    final sports = monthBaseList.where((r) => r.isSports).toList();
    final sportsStudents = sports.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final symposiums = monthBaseList.where((r) => r.category == OdCategory.symposium).toList();
    final symposiumStudents = symposiums.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final workshops = monthBaseList.where((r) => r.category == OdCategory.workshop).toList();
    final workshopStudents = workshops.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final papers = monthBaseList.where((r) => r.category == OdCategory.paperPresentation).toList();
    final paperStudents = papers.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final internships = monthBaseList.where((r) => r.category == OdCategory.internship).toList();
    final internshipStudents = internships.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final culturals = monthBaseList.where((r) => r.category == OdCategory.cultural).toList();
    final culturalStudents = culturals.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final duties = monthBaseList.where((r) => r.category == OdCategory.specialAssignment).toList();
    final others = monthBaseList.where((r) => r.category == OdCategory.other).toList();
    final dutyOtherStudents = [...duties, ...others].map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    // Academic Year Breakdown Counts
    final y1List = monthBaseList.where((r) => r.year == 1).toList();
    final y1Students = y1List.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final y2List = monthBaseList.where((r) => r.year == 2).toList();
    final y2Students = y2List.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final y3List = monthBaseList.where((r) => r.year == 3).toList();
    final y3Students = y3List.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    final y4List = monthBaseList.where((r) => r.year == 4).toList();
    final y4Students = y4List.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;

    // 3. Sub-filtered Roster List for Search & Active Category / Section Filter
    final filteredRoster = monthBaseList.where((r) {
      if (_reportYearFilter != 0 && r.year != _reportYearFilter) return false;
      if (_reportSectionFilter != 'All' && r.section.trim().toUpperCase() != _reportSectionFilter.trim().toUpperCase()) return false;
      if (_reportCategoryFilter != null && r.category != _reportCategoryFilter) return false;
      if (_reportCategoryFilter == OdCategory.hackathon && _reportHackathonScopeFilter != 'All') {
        if (_reportHackathonScopeFilter == 'Internal Hackathon' && !r.isInternalHackathon) return false;
        if (_reportHackathonScopeFilter == 'External Hackathon' && !r.isExternalHackathon) return false;
      }
      if (_reportSearchQuery.trim().isNotEmpty) {
        final q = _reportSearchQuery.trim().toLowerCase();
        final matchName = r.studentName.toLowerCase().contains(q);
        final matchRoll = r.rollNumber.toLowerCase().contains(q);
        final matchEvent = r.eventName.toLowerCase().contains(q);
        final matchSec = r.yearSection.toLowerCase().contains(q);
        final matchVenue = r.collegeOrVenue.toLowerCase().contains(q);
        if (!matchName && !matchRoll && !matchEvent && !matchSec && !matchVenue) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchOdRequestsFromSupabase();
      },
      child: CustomScrollView(
        slivers: [
          // Header & Month Navigator
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEPARTMENT SENATE CONSOLE • CSE',
                              style: TextStyle(
                                color: AppColors.primaryLight.withValues(alpha: 0.85),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Monthly OD & Participation Report',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
                        label: const Text('Audit Report', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _openExecutiveReportModal(monthBaseList, hod),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Clear report of students attending Hackathons, Sports, Symposiums across all Years & Sections',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),

                  // Month & Period Selection Toolbar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.cardBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.chevron_left_rounded, color: AppColors.textPrimary),
                              tooltip: 'Previous Month',
                              onPressed: _reportAllMonths
                                  ? null
                                  : () {
                                      setState(() {
                                        if (_reportMonth == 1) {
                                          _reportMonth = 12;
                                          _reportYear--;
                                        } else {
                                          _reportMonth--;
                                        }
                                      });
                                    },
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => _showReportMonthPicker(context),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.calendar_month_rounded, size: 16, color: AppColors.primaryLight),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          _currentReportMonthLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.textSecondary),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.chevron_right_rounded, color: AppColors.textPrimary),
                              tooltip: 'Next Month',
                              onPressed: _reportAllMonths
                                  ? null
                                  : () {
                                      setState(() {
                                        if (_reportMonth == 12) {
                                          _reportMonth = 1;
                                          _reportYear++;
                                        } else {
                                          _reportMonth++;
                                        }
                                      });
                                    },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Quick Toggles: Status & Period
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: const Text('Approved ODs (Sanctioned)'),
                                selected: _reportStatusFilter == 'Approved',
                                selectedColor: const Color(0xFF10B981),
                                labelStyle: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _reportStatusFilter == 'Approved' ? Colors.white : AppColors.textPrimary,
                                ),
                                onSelected: (_) => setState(() => _reportStatusFilter = 'Approved'),
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                label: const Text('All Applications'),
                                selected: _reportStatusFilter == 'All',
                                selectedColor: AppColors.primary,
                                labelStyle: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _reportStatusFilter == 'All' ? Colors.white : AppColors.textPrimary,
                                ),
                                onSelected: (_) => setState(() => _reportStatusFilter = 'All'),
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                label: Text(_reportAllMonths ? 'All Months Active' : 'View Full Academic Year'),
                                selected: _reportAllMonths,
                                selectedColor: const Color(0xFF6366F1),
                                labelStyle: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _reportAllMonths ? Colors.white : AppColors.textPrimary,
                                ),
                                onSelected: (val) => setState(() => _reportAllMonths = val),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // High-Level KPI Summary Cards
                  Row(
                    children: [
                      Expanded(
                        child: _buildReportMetricCard(
                          title: 'Students on OD',
                          value: '${uniqueStudentsBase.length}',
                          subtitle: 'Unique participants',
                          icon: Icons.school_rounded,
                          color: const Color(0xFF1565C0),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildReportMetricCard(
                          title: 'OD Sanctions',
                          value: '${monthBaseList.length}',
                          subtitle: 'Total approvals',
                          icon: Icons.verified_rounded,
                          color: const Color(0xFF16A34A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildReportMetricCard(
                          title: 'Exemption Days',
                          value: '$totalDaysBase',
                          subtitle: 'Total duty days',
                          icon: Icons.calendar_today_rounded,
                          color: const Color(0xFFD97706),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildReportMetricCard(
                          title: 'Sections Represented',
                          value: '${activeSectionsBase.length}',
                          subtitle: 'Across Years 1 to 4',
                          icon: Icons.groups_rounded,
                          color: const Color(0xFF8B5CF6),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ========================================================
                  // SECTION A: CATEGORY BREAKDOWN (HACKATHONS, SPORTS, ETC.)
                  // ========================================================
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '1. STUDENT PARTICIPATION BY CATEGORY',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF334155),
                          letterSpacing: 0.8,
                        ),
                      ),
                      if (_reportCategoryFilter != null)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _reportCategoryFilter = null;
                              _reportHackathonScopeFilter = 'All';
                            });
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Reset Category Filter', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tap any category card to filter student records below',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),

                  // Category Cards Grid
                  // Row 1: Hackathon & Sports (Hero Categories)
                  Row(
                    children: [
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.hackathon,
                          title: 'Technical Hackathons',
                          studentCount: hackathonStudents,
                          odCount: hackathons.length,
                          icon: Icons.terminal_rounded,
                          color: const Color(0xFF6366F1),
                          isSelected: _reportCategoryFilter == OdCategory.hackathon,
                          extraSubtitle: '🏢 Internal: ${internalHackathons.length} • 🌐 External: ${externalHackathons.length}',
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.hackathon ? null : OdCategory.hackathon;
                              _reportHackathonScopeFilter = 'All';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.sports,
                          title: 'Sports & Athletics',
                          studentCount: sportsStudents,
                          odCount: sports.length,
                          icon: Icons.sports_basketball_rounded,
                          color: const Color(0xFF10B981),
                          isSelected: _reportCategoryFilter == OdCategory.sports,
                          extraSubtitle: '${sports.length} Sports OD passes granted',
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.sports ? null : OdCategory.sports;
                            });
                          },
                        ),
                      ),
                    ],
                  ),

                  // Sub-Scope Selector when Hackathon is selected
                  if (_reportCategoryFilter == OdCategory.hackathon) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          const Text('Hackathon Scope:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF312E81))),
                          const SizedBox(width: 8),
                          Wrap(
                            spacing: 6,
                            children: ['All', 'Internal Hackathon', 'External Hackathon'].map((scope) {
                              final isSel = _reportHackathonScopeFilter == scope;
                              final label = scope == 'All'
                                  ? 'All (${hackathons.length})'
                                  : (scope == 'Internal Hackathon'
                                      ? 'Internal (${internalHackathons.length})'
                                      : 'External (${externalHackathons.length})');
                              return ChoiceChip(
                                label: Text(label),
                                selected: isSel,
                                selectedColor: const Color(0xFF6366F1),
                                labelStyle: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: isSel ? Colors.white : const Color(0xFF312E81),
                                ),
                                onSelected: (_) => setState(() => _reportHackathonScopeFilter = scope),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 10),
                  // Row 2: Symposium & Workshop
                  Row(
                    children: [
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.symposium,
                          title: 'Technical Symposium',
                          studentCount: symposiumStudents,
                          odCount: symposiums.length,
                          icon: Icons.lightbulb_rounded,
                          color: const Color(0xFF0EA5E9),
                          isSelected: _reportCategoryFilter == OdCategory.symposium,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.symposium ? null : OdCategory.symposium;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.workshop,
                          title: 'Workshop / Bootcamp',
                          studentCount: workshopStudents,
                          odCount: workshops.length,
                          icon: Icons.build_circle_rounded,
                          color: const Color(0xFFF59E0B),
                          isSelected: _reportCategoryFilter == OdCategory.workshop,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.workshop ? null : OdCategory.workshop;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Row 3: Paper Presentation & Internship
                  Row(
                    children: [
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.paperPresentation,
                          title: 'Paper / Conference',
                          studentCount: paperStudents,
                          odCount: papers.length,
                          icon: Icons.article_rounded,
                          color: const Color(0xFF8B5CF6),
                          isSelected: _reportCategoryFilter == OdCategory.paperPresentation,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.paperPresentation ? null : OdCategory.paperPresentation;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.internship,
                          title: 'Internship / IV',
                          studentCount: internshipStudents,
                          odCount: internships.length,
                          icon: Icons.business_center_rounded,
                          color: const Color(0xFF0284C7),
                          isSelected: _reportCategoryFilter == OdCategory.internship,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.internship ? null : OdCategory.internship;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Row 4: Cultural & Duty / Others
                  Row(
                    children: [
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.cultural,
                          title: 'Cultural & Arts',
                          studentCount: culturalStudents,
                          odCount: culturals.length,
                          icon: Icons.theater_comedy_rounded,
                          color: const Color(0xFFEC4899),
                          isSelected: _reportCategoryFilter == OdCategory.cultural,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.cultural ? null : OdCategory.cultural;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildCategoryTurnoutCard(
                          category: OdCategory.specialAssignment,
                          title: 'Dept Duty & Other',
                          studentCount: dutyOtherStudents,
                          odCount: duties.length + others.length,
                          icon: Icons.verified_user_rounded,
                          color: const Color(0xFF14B8A6),
                          isSelected: _reportCategoryFilter == OdCategory.specialAssignment || _reportCategoryFilter == OdCategory.other,
                          onTap: () {
                            setState(() {
                              _reportCategoryFilter = _reportCategoryFilter == OdCategory.specialAssignment ? null : OdCategory.specialAssignment;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ========================================================
                  // SECTION B: YEAR & SECTION DISTRIBUTION MATRIX
                  // ========================================================
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '2. ACADEMIC YEAR & SECTION BREAKDOWN',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF334155),
                          letterSpacing: 0.8,
                        ),
                      ),
                      if (_reportSectionFilter != 'All' || _reportYearFilter != 0)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _reportSectionFilter = 'All';
                              _reportYearFilter = 0;
                            });
                          },
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Reset Section Filter', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Exact counts per class section. Tap a section tile to view its students',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),

                  // Year Turnout Pills
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildYearTurnoutChip(
                          year: 1,
                          label: '1st Year CSE',
                          studentCount: y1Students,
                          odCount: y1List.length,
                          color: const Color(0xFF6366F1),
                          isSelected: _reportTabSelectedYear == 1,
                          onTap: () => setState(() => _reportTabSelectedYear = 1),
                        ),
                        const SizedBox(width: 8),
                        _buildYearTurnoutChip(
                          year: 2,
                          label: '2nd Year CSE',
                          studentCount: y2Students,
                          odCount: y2List.length,
                          color: const Color(0xFF0EA5E9),
                          isSelected: _reportTabSelectedYear == 2,
                          onTap: () => setState(() => _reportTabSelectedYear = 2),
                        ),
                        const SizedBox(width: 8),
                        _buildYearTurnoutChip(
                          year: 3,
                          label: '3rd Year CSE',
                          studentCount: y3Students,
                          odCount: y3List.length,
                          color: const Color(0xFF10B981),
                          isSelected: _reportTabSelectedYear == 3,
                          onTap: () => setState(() => _reportTabSelectedYear = 3),
                        ),
                        const SizedBox(width: 8),
                        _buildYearTurnoutChip(
                          year: 4,
                          label: '4th Year CSE',
                          studentCount: y4Students,
                          odCount: y4List.length,
                          color: const Color(0xFFF59E0B),
                          isSelected: _reportTabSelectedYear == 4,
                          onTap: () => setState(() => _reportTabSelectedYear = 4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Section Matrix for the selected academic year
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_reportTabSelectedYear == 1 ? "1st" : _reportTabSelectedYear == 2 ? "2nd" : _reportTabSelectedYear == 3 ? "3rd" : "4th"} Year Sections Distribution',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                            ),
                            Text(
                              '${SrmDirectory.getSectionsForYear(_reportTabSelectedYear).length} Sections',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: SrmDirectory.getSectionsForYear(_reportTabSelectedYear).map((sec) {
                            final secRequests = monthBaseList.where((r) => r.year == _reportTabSelectedYear && r.section.trim().toUpperCase() == sec).toList();
                            final secStudents = secRequests.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet().length;
                            final isSel = _reportSectionFilter.toUpperCase() == sec && (_reportYearFilter == 0 || _reportYearFilter == _reportTabSelectedYear);
                            final mentors = SrmDirectory.getMentorsForSection(sec, year: _reportTabSelectedYear);
                            final mentorName = mentors.isNotEmpty ? mentors.first.name : 'Counselor';

                            return InkWell(
                              onTap: () {
                                setState(() {
                                  if (isSel) {
                                    _reportSectionFilter = 'All';
                                    _reportYearFilter = 0;
                                  } else {
                                    _reportSectionFilter = sec;
                                    _reportYearFilter = _reportTabSelectedYear;
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: (MediaQuery.of(context).size.width - 76) / 2,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isSel
                                      ? AppColors.primary.withValues(alpha: 0.1)
                                      : (secStudents > 0 ? const Color(0xFFF8FAFC) : Colors.white),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSel
                                        ? AppColors.primary
                                        : (secStudents > 0 ? const Color(0xFF93C5FD) : AppColors.cardBorder),
                                    width: isSel ? 1.8 : 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Section $sec',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: isSel ? AppColors.primary : const Color(0xFF1E293B),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: secStudents > 0 ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '$secStudents Students',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: secStudents > 0 ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${secRequests.length} OD Passes • $mentorName',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ========================================================
                  // EXPORT & REPORT ACTIONS (DOWNLOAD OFFICIAL PDF & PRINT)
                  // ========================================================
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _downloadAuditPdf(filteredRoster, hod, periodLabel: _currentReportMonthLabel),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text(
                            'Download Official PDF',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _printAuditPdf(filteredRoster, hod, periodLabel: _currentReportMonthLabel),
                          icon: const Icon(Icons.print_rounded, size: 18),
                          label: const Text(
                            'Print / Preview PDF',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F172A),
                            side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ========================================================
                  // SECTION C: DETAILED STUDENT ROSTER TABLE
                  // ========================================================
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '3. STUDENT OD ROSTER & RECORDS',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF334155),
                          letterSpacing: 0.8,
                        ),
                      ),
                      Text(
                        '${filteredRoster.length} Records',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Real-time Search Box
                  TextField(
                    controller: _reportSearchController,
                    decoration: InputDecoration(
                      hintText: 'Search by Student Name, Register Number, Event...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _reportSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _reportSearchController.clear();
                                setState(() => _reportSearchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.cardBorder)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.cardBorder)),
                    ),
                    onChanged: (val) => setState(() => _reportSearchQuery = val),
                  ),

                  // Active Filter Indicators
                  if (_reportCategoryFilter != null || _reportSectionFilter != 'All' || _reportSearchQuery.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_reportCategoryFilter != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Chip(
                                label: Text('Category: ${_reportCategoryFilter!.shortLabel}'),
                                deleteIcon: const Icon(Icons.close_rounded, size: 14),
                                onDeleted: () => setState(() => _reportCategoryFilter = null),
                              ),
                            ),
                          if (_reportSectionFilter != 'All')
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Chip(
                                label: Text('Class: ${_reportYearFilter != 0 ? "$_reportYearFilter Yr " : ""}Sec $_reportSectionFilter'),
                                deleteIcon: const Icon(Icons.close_rounded, size: 14),
                                onDeleted: () => setState(() {
                                  _reportSectionFilter = 'All';
                                  _reportYearFilter = 0;
                                }),
                              ),
                            ),
                          if (_reportSearchQuery.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Chip(
                                label: Text('Search: "$_reportSearchQuery"'),
                                deleteIcon: const Icon(Icons.close_rounded, size: 14),
                                onDeleted: () {
                                  _reportSearchController.clear();
                                  setState(() => _reportSearchQuery = '');
                                },
                              ),
                            ),
                          TextButton(
                            onPressed: () {
                              _reportSearchController.clear();
                              setState(() {
                                _reportCategoryFilter = null;
                                _reportSectionFilter = 'All';
                                _reportYearFilter = 0;
                                _reportSearchQuery = '';
                              });
                            },
                            child: const Text('Clear All', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.error)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Student Roster Items List
          if (filteredRoster.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
                child: Container(
                  padding: const EdgeInsets.all(30),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.inbox_rounded, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 10),
                      const Text(
                        'No OD Records Found',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'No students match the selected filter criteria for $_currentReportMonthLabel.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final r = filteredRoster[index];
                    return _buildMonthlyReportStudentCard(r, index + 1);
                  },
                  childCount: filteredRoster.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================
  // MONTHLY REPORT SUB-COMPONENTS & HELPERS
  // ==========================================
  Widget _buildReportMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: color,
                    height: 1.1,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTurnoutCard({
    required OdCategory category,
    required String title,
    required int studentCount,
    required int odCount,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
    String? extraSubtitle,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? color : (studentCount > 0 ? color.withValues(alpha: 0.35) : AppColors.cardBorder),
            width: isSelected ? 1.8 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 16),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected ? color : color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$studentCount Students',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? Colors.white : color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              extraSubtitle ?? '$odCount approved passes',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: isSelected ? color : const Color(0xFF64748B),
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYearTurnoutChip({
    required int year,
    required String label,
    required int studentCount,
    required int odCount,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? color : AppColors.cardBorder,
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$label: ',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.white : AppColors.textPrimary,
              ),
            ),
            Text(
              '$studentCount Students',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: isSelected ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlyReportStudentCard(OdRequest r, int index) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final startStr = dateFormat.format(r.startDate);
    final endStr = dateFormat.format(r.endDate);
    final dateDisplay = r.startDate.year == r.endDate.year && r.startDate.month == r.endDate.month && r.startDate.day == r.endDate.day
        ? startStr
        : '$startStr - $endStr';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _openHodApprovalModal(r, readOnly: true),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Student Name, Reg No & Year Section
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '#$index',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF64748B)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.studentName,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            r.rollNumber,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Correct Year & Section Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF0F172A).withValues(alpha: 0.15)),
                      ),
                      child: Text(
                        r.formattedYearSection,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Event & Venue
                Row(
                  children: [
                    const Icon(Icons.event_available_rounded, size: 15, color: Color(0xFF64748B)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        r.eventName,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                      ),
                    ),
                  ],
                ),
                if (r.collegeOrVenue.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.place_rounded, size: 14, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          r.collegeOrVenue,
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),

                // Bottom Badges Row: Category, Scope, Dates, Status
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CategoryBadge(category: r.category, customLabel: r.customCategory, isCompact: true),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_month_rounded, size: 12, color: Color(0xFF64748B)),
                          const SizedBox(width: 4),
                          Text(
                            '$dateDisplay (${r.totalDays}d)',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(status: r.status, isCompact: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showReportMonthPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Select Reporting Month', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                    DropdownButton<int>(
                      value: _reportYear,
                      underline: const SizedBox(),
                      items: [2025, 2026, 2027].map((yr) => DropdownMenuItem(value: yr, child: Text('$yr'))).toList(),
                      onChanged: (yr) {
                        if (yr != null) {
                          setState(() => _reportYear = yr);
                          Navigator.pop(ctx);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 2.2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: 12,
                  itemBuilder: (context, i) {
                    final mIndex = i + 1;
                    final isSel = !_reportAllMonths && _reportMonth == mIndex;
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _reportMonth = mIndex;
                          _reportAllMonths = false;
                        });
                        Navigator.pop(ctx);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSel ? AppColors.primary : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _monthNames[i],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isSel ? Colors.white : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() => _reportAllMonths = true);
                      Navigator.pop(ctx);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('View All Months of Academic Year', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _generateMonthlyTextSummary(List<OdRequest> requests, UserProfile hod, String periodLabel) {
    final buffer = StringBuffer();
    buffer.writeln('============================================================');
    buffer.writeln('SRM INSTITUTE OF SCIENCE & TECHNOLOGY');
    buffer.writeln('DEPARTMENT OF COMPUTER SCIENCE & ENGINEERING');
    buffer.writeln('MONTHLY ON-DUTY (OD) CLEARANCE & ATTENDANCE REPORT');
    buffer.writeln('============================================================');
    buffer.writeln('Period: $periodLabel');
    buffer.writeln('Signatory: ${hod.name} (HOD CSE)');
    buffer.writeln('Generated: ${DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now())}');
    buffer.writeln('Filter Status: $_reportStatusFilter');
    buffer.writeln('');

    final uniqueStudents = requests.map((r) => r.rollNumber.isNotEmpty ? r.rollNumber : r.studentId).toSet();
    final totalDays = requests.fold<int>(0, (sum, r) => sum + r.totalDays);

    buffer.writeln('--- 1. EXECUTIVE SUMMARY ---');
    buffer.writeln('• Total Unique Students on OD: ${uniqueStudents.length} Students');
    buffer.writeln('• Total Sanctioned Applications: ${requests.length} Passes');
    buffer.writeln('• Cumulative Attendance Exemption Days: $totalDays Days');
    buffer.writeln('');

    buffer.writeln('--- 2. PARTICIPATION BY CATEGORY ---');
    final hackathons = requests.where((r) => r.isHackathon).toList();
    final hackStudents = hackathons.map((r) => r.rollNumber).toSet().length;
    final intHack = hackathons.where((r) => r.isInternalHackathon).length;
    final extHack = hackathons.where((r) => r.isExternalHackathon).length;
    buffer.writeln('• Technical Hackathons / Coding: $hackStudents Students ($intHack Internal, $extHack External)');

    final sports = requests.where((r) => r.isSports).toList();
    buffer.writeln('• Sports & Athletics: ${sports.map((r) => r.rollNumber).toSet().length} Students (${sports.length} ODs)');

    final symposiums = requests.where((r) => r.category == OdCategory.symposium).toList();
    buffer.writeln('• Technical Symposiums: ${symposiums.map((r) => r.rollNumber).toSet().length} Students');

    final workshops = requests.where((r) => r.category == OdCategory.workshop).toList();
    buffer.writeln('• Workshops & Bootcamps: ${workshops.map((r) => r.rollNumber).toSet().length} Students');

    final papers = requests.where((r) => r.category == OdCategory.paperPresentation).toList();
    buffer.writeln('• Paper Presentations & Conferences: ${papers.map((r) => r.rollNumber).toSet().length} Students');

    final internships = requests.where((r) => r.category == OdCategory.internship).toList();
    buffer.writeln('• Internships / Industrial Visits: ${internships.map((r) => r.rollNumber).toSet().length} Students');

    final culturals = requests.where((r) => r.category == OdCategory.cultural).toList();
    buffer.writeln('• Cultural & Fine Arts: ${culturals.map((r) => r.rollNumber).toSet().length} Students');
    buffer.writeln('');

    buffer.writeln('--- 3. YEAR & SECTION DISTRIBUTION ---');
    for (int yr = 1; yr <= 4; yr++) {
      final yrReqs = requests.where((r) => r.year == yr).toList();
      final yrStudents = yrReqs.map((r) => r.rollNumber).toSet().length;
      final yrRoman = yr == 1 ? 'I' : yr == 2 ? 'II' : yr == 3 ? 'III' : 'IV';
      buffer.writeln('[$yrRoman Year CSE] Total Students: $yrStudents');
      final sections = SrmDirectory.getSectionsForYear(yr);
      final secSummaries = <String>[];
      for (final sec in sections) {
        final secCount = yrReqs.where((r) => r.section.trim().toUpperCase() == sec).map((r) => r.rollNumber).toSet().length;
        if (secCount > 0) secSummaries.add('Sec $sec: $secCount');
      }
      if (secSummaries.isNotEmpty) {
        buffer.writeln('  Section Breakdown: ${secSummaries.join(', ')}');
      } else {
        buffer.writeln('  Section Breakdown: None');
      }
    }
    buffer.writeln('');

    buffer.writeln('--- 4. STUDENT ATTENDANCE EXEMPTION ROSTER ---');
    for (int i = 0; i < requests.length; i++) {
      final r = requests[i];
      final scopeStr = r.eventScopeLabel.isNotEmpty ? ' [${r.eventScopeLabel}]' : '';
      buffer.writeln('${i + 1}. ${r.studentName} (${r.rollNumber}) | ${r.formattedYearSection} | ${r.category.shortLabel}$scopeStr | ${r.eventName} | ${DateFormat('dd MMM').format(r.startDate)} - ${DateFormat('dd MMM').format(r.endDate)} (${r.totalDays}d) | Mentor: ${r.mentorName}');
    }
    return buffer.toString();
  }


  // ==========================================
  // TAB 2: DEPARTMENT OVERVIEW & MENTORS
  // ==========================================
  Widget _buildDepartmentTab(List<OdRequest> allRequests) {
    final sections = SrmDirectory.getSectionsForYear(_deptTabSelectedYear);
    final mentors = SrmDirectory.allMentors.where((m) => m.year == _deptTabSelectedYear).toList();

    final filteredSections = sections.where((sec) {
      if (_sectionSearchQuery.isEmpty) return true;
      final q = _sectionSearchQuery.toLowerCase();
      if (sec.toLowerCase().contains(q)) return true;
      final secMentors = SrmDirectory.getMentorsForSection(sec, year: _deptTabSelectedYear);
      return secMentors.any((m) => m.name.toLowerCase().contains(q) || m.email.toLowerCase().contains(q));
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchMentorsFromSupabase();
      },
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ACADEMIC YEAR 2025 - 2026',
                              style: TextStyle(
                                color: AppColors.primaryLight.withValues(alpha: 0.85),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Department Directory & Mentors',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.sync_rounded, color: AppColors.primary),
                        tooltip: 'Sync Directory',
                        onPressed: () async {
                          await widget.repository.fetchMentorsFromSupabase();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Faculty counselors directory synchronized.'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_deptTabSelectedYear == 1 ? "1st" : _deptTabSelectedYear == 2 ? "2nd" : _deptTabSelectedYear == 3 ? "3rd" : "4th"} Year CSE • ${sections.length} Sections • ${mentors.length} Faculty Counselors',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),

                  // Academic Year Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [1, 2, 3, 4].map((yr) {
                        final isSel = _deptTabSelectedYear == yr;
                        final yrLabel = yr == 1 ? '1st Year' : yr == 2 ? '2nd Year' : yr == 3 ? '3rd Year' : '4th Year';
                        final secCount = yr == 2 ? '8 Sec (A-H)' : '6 Sec (A-F)';
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text('$yrLabel ($secCount)'),
                            selected: isSel,
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isSel ? Colors.white : AppColors.textPrimary,
                            ),
                            onSelected: (_) => setState(() => _deptTabSelectedYear = yr),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Section OD Absence Intensity for Selected Year
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'SECTION OD INTENSITY • YEAR $_deptTabSelectedYear',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF475569),
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              '${allRequests.where((r) => r.year == _deptTabSelectedYear && r.status == OdStatus.approved).length} Active OD Passes',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF16A34A),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: sections.map((sec) {
                              final secApproved = allRequests.where((r) => r.year == _deptTabSelectedYear && r.section.toUpperCase() == sec.toUpperCase() && r.status == OdStatus.approved).length;
                              final secPending = allRequests.where((r) => r.year == _deptTabSelectedYear && r.section.toUpperCase() == sec.toUpperCase() && r.status == OdStatus.pendingHod).length;
                              return Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: secApproved > 0 ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: secApproved > 0 ? const Color(0xFF93C5FD) : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'Sec $sec',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: secApproved > 0 ? const Color(0xFF1565C0) : const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$secApproved ODs',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: secApproved > 0 ? const Color(0xFF1565C0) : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                    if (secPending > 0)
                                      Text(
                                        '+$secPending pend',
                                        style: const TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFD97706),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Department Summary Cards
                Row(
                  children: [
                    Expanded(
                      child: _buildDeptStatCard(
                        'Total Counselors',
                        '${mentors.length}',
                        '2 per Section',
                        Icons.supervisor_account_rounded,
                        AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildDeptStatCard(
                        'CSE Sections',
                        '${sections.length}',
                        'Sections A through H',
                        Icons.grid_view_rounded,
                        AppColors.info,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildDeptStatCard(
                        'Exemptions Granted',
                        '${allRequests.where((r) => r.status == OdStatus.approved).length}',
                        'Digital Passes',
                        Icons.verified_rounded,
                        AppColors.success,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Section Search Bar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: TextField(
                    controller: _sectionSearchController,
                    onChanged: (val) => setState(() => _sectionSearchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search section (e.g. C) or counselor name...',
                      hintStyle: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textSecondary),
                      suffixIcon: _sectionSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _sectionSearchController.clear();
                                setState(() => _sectionSearchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'SECTION-WISE BATCH COUNSELORS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Section Cards
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final sec = filteredSections[index];
                final secMentors = SrmDirectory.getMentorsForSection(sec, year: _deptTabSelectedYear);
                final secRequests = allRequests.where((r) => r.yearSection.contains('CSE $sec') || r.yearSection.contains('CSE-$sec')).toList();

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Section $sec',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      '${_deptTabSelectedYear == 1 ? "1st" : _deptTabSelectedYear == 2 ? "2nd" : _deptTabSelectedYear == 3 ? "3rd" : "4th"} Year CSE',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${secRequests.length} ODs',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Counselors for this Section
                        ...secMentors.map((m) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.primaryLight.withValues(alpha: 0.15),
                                  child: Text(
                                    'B${m.batchNumber}',
                                    style: const TextStyle(
                                      color: AppColors.primaryLight,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        '${m.batchLabel} • Cabin: ${m.cabin}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                      ),
                                      Text(
                                        m.email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10.5, color: AppColors.primaryLight),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                );
              },
              childCount: filteredSections.length,
            ),
          ),
        ),
      ],
    ),
  );
}

  Widget _buildDeptStatCard(String title, String value, String subtitle, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: HOD PROFILE & REGULATIONS
  // ==========================================
  Widget _buildProfileTab(UserProfile hod, int approvedCount, int totalCount) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Institutional Credentials Card (SRM IST Head of Department)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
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
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDE68A).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFDE68A).withValues(alpha: 0.35)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.stars_rounded, color: Color(0xFFFDE68A), size: 14),
                              SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'SRM IST • FACULTY OF ENGINEERING',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFFDE68A),
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.verified_user_rounded, color: Colors.white70, size: 20),
                    ],
                  ),
                  const SizedBox(height: 18),

                  Row(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFFDE68A),
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/hod_profile.png',
                            width: 62,
                            height: 62,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, -0.2),
                            errorBuilder: (context, error, stackTrace) => Container(
                              color: AppColors.primaryLight,
                              alignment: Alignment.center,
                              child: const Text(
                                'SK',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Dr.S.Kanaga Suba Raja',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Head of Department',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF93C5FD),
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              hod.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Bottom Identity Row (Fixed: Uses flex Expanded to completely prevent any overflow)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('AUTHORITY ID', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 1),
                              Text(
                                hod.rollNumber.isNotEmpty ? hod.rollNumber : 'FET47',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFFFDE68A)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('OFFICE CABIN', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 1),
                              Text(
                                hod.cabin.isNotEmpty ? hod.cabin : 'IST322 (HOD Chamber)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Department Administration Details Card
          Container(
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
                const Row(
                  children: [
                    Icon(Icons.account_balance_rounded, size: 18, color: AppColors.primaryLight),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Department Portfolio',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildProfileInfoRow('Department', 'Computer Science & Engineering'),
                const Divider(height: 16, color: Color(0xFFF1F5F9)),
                _buildProfileInfoRow('Academic Scope', 'Undergraduate (B.Tech - 4 Years)'),
                const Divider(height: 16, color: Color(0xFFF1F5F9)),
                _buildProfileInfoRow('Active Faculty Counselors', '16 Mentors (II Year A-H)'),
                const Divider(height: 16, color: Color(0xFFF1F5F9)),
                _buildProfileInfoRow('Authorized Sanctions', '$approvedCount Digital Passes Issued'),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Institutional Regulations & SOP Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.policy_rounded, color: AppColors.primaryLight, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SRM Academic OD Ordinance & Senate SOP',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildRegulationBullet('Clause 14.1', 'Minimum 75% overall physical attendance threshold is mandatory prior to granting OD exemptions.'),
                const SizedBox(height: 8),
                _buildRegulationBullet('Clause 14.2', 'Only mentor-endorsed applications qualify for final departmental HOD sanctioning.'),
                const SizedBox(height: 8),
                _buildRegulationBullet('Clause 14.3', 'A digitally verified QR pass is automatically issued upon HOD approval for campus gate and ERP synchronization.'),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Sign Out Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _confirmSignOut(),
              icon: const Icon(Icons.logout_rounded, size: 18, color: AppColors.error),
              label: const Text(
                'Sign Out from HOD Console',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.error,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFFECDD3), width: 1.5),
                backgroundColor: const Color(0xFFFFF1F2),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildProfileInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }

  Widget _buildRegulationBullet(String tag, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            tag,
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.primaryLight),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), height: 1.4),
          ),
        ),
      ],
    );
  }

  void _openHodApprovalModal(OdRequest request, {bool readOnly = false}) {
    final remarksController = TextEditingController(
      text: request.hodRemarks ?? 'Approved. Official CSE Department On-Duty Pass authorized.',
    );

    final presetChips = [
      'Approved. Official CSE OD Pass authorized.',
      'Sanction Granted - Verified with event organizer.',
      'Approved under SRM Tech Symposium quota.',
      'Subject to mandatory academic test makeup.',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.88,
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'HOD Sanction Review',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
                        ),
                        StatusBadge(status: request.status, isCompact: true),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Student & Academic Credentials
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.primaryDark,
                            child: Text(
                              request.studentName.isNotEmpty
                                  ? request.studentName.substring(0, request.studentName.length >= 2 ? 2 : 1).toUpperCase()
                                  : 'ST',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  request.studentName,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Roll: ${request.rollNumber} • ${request.yearSection}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Mentor Endorsement Callout
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_rounded, size: 16, color: AppColors.info),
                              const SizedBox(width: 6),
                              Text(
                                'Mentor Recommendation (${request.mentorName})',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.info),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            request.mentorRemarks ?? 'Vetted and recommended for final departmental sign-off.',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Event Details
                    Text(
                      request.eventName,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text('Venue: ${request.collegeOrVenue}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(height: 8),
                    Text('Rationale: ${request.reason}', style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.4)),
                    if (request.parentName != null && request.parentName!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Parent / Guardian: ${request.parentName}${request.parentPhone != null && request.parentPhone!.isNotEmpty ? ' (${request.parentPhone})' : ''}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                    ],
                    const SizedBox(height: 16),

                    // Student Document Proof
                    InkWell(
                      onTap: () => DocumentViewerHelper.openDocument(context, request, showActions: false),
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
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    request.hasValidProofUrl
                                        ? (request.isProofImage
                                            ? 'Tap to preview & verify document'
                                            : 'Tap to open & verify document')
                                        : 'Attached Official Document',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: request.hasValidProofUrl ? AppColors.primaryLight : AppColors.textSecondary,
                                      fontWeight: request.hasValidProofUrl ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (request.hasValidProofUrl)
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  request.isProofImage ? Icons.visibility_rounded : Icons.open_in_new_rounded,
                                  size: 16,
                                  color: AppColors.primaryLight,
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Attached',
                                  style: TextStyle(fontSize: 10, color: AppColors.success, fontWeight: FontWeight.w800),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // HOD Final Remarks
                    if (!readOnly && request.status == OdStatus.pendingHod) ...[
                      const Text(
                        'Official HOD Order / Sanction Remarks *',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 8),

                      // Quick preset recommendation chips
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: presetChips.map((chipText) {
                          return ActionChip(
                            label: Text(chipText, style: const TextStyle(fontSize: 11)),
                            backgroundColor: const Color(0xFFF1F5F9),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            onPressed: () {
                              setModalState(() {
                                remarksController.text = chipText;
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),

                      TextFormField(
                        controller: remarksController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'Official comments for attendance exemption record...',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.cardBorder),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Sanction Actions
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                widget.repository.hodReject(request.id, remarksController.text);
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('OD Request declined by HOD.')),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                side: const BorderSide(color: AppColors.error),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Decline OD', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                widget.repository.hodApprove(request.id, remarksController.text);
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('OD Sanctioned! Official Digital Pass issued to student.'),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.verified_user_rounded, size: 18),
                              label: const Text('Sanction & Issue Pass'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                textStyle: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      ApprovalTimeline(request: request),
                      if (request.status == OdStatus.approved) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => OdPassScreen(
                                    request: request,
                                    hodName: widget.repository.currentUser.name,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.qr_code_rounded, size: 18),
                            label: const Text('View Official Digital OD Pass'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.success,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              textStyle: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 20),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  void _confirmSignOut() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Sign Out', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
        content: const Text(
          'Are you sure you want to sign out from the SRM CSE Department HOD Console?',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.repository.logout();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
