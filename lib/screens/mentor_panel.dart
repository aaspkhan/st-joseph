import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/od_models.dart';
import '../services/document_viewer_helper.dart';
import '../services/od_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/approval_timeline.dart';
import '../widgets/status_badge.dart';
import 'mentor_qr_scanner_screen.dart';

class MentorPanel extends StatefulWidget {
  final OdRepository repository;

  const MentorPanel({
    super.key,
    required this.repository,
  });

  @override
  State<MentorPanel> createState() => _MentorPanelState();
}

class _MentorPanelState extends State<MentorPanel> {
  /// Opens the phone dialer with the parent's number pre-filled.
  Future<void> _callParent(BuildContext context, String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    var launched = false;
    if (number.isNotEmpty) {
      try {
        launched = await launchUrl(
          Uri(scheme: 'tel', path: number),
          mode: LaunchMode.externalApplication,
        );
      } catch (e) {
        debugPrint('Could not open dialer: $e');
      }
    }
    if (!launched) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not open the phone dialer. Please call $phone manually.')),
      );
    }
  }

  int _currentTabIndex = 0; // 0: OD Queue, 1: Mentees, 2: Profile
  String _selectedStatusFilter = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  String _menteeSearchQuery = '';
  final TextEditingController _menteeSearchController = TextEditingController();

  List<MenteeRecord> _mentees = [];
  bool _isLoadingMentees = false;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepoUpdated);
    _loadMentees();
    widget.repository.refreshMentorCabin(widget.repository.currentUser.email);
  }

  Future<void> _loadMentees() async {
    final mentor = widget.repository.currentUser;
    setState(() => _isLoadingMentees = true);
    final list = await widget.repository.fetchMenteesForMentor(mentor);
    if (mounted) {
      setState(() {
        _mentees = list;
        _isLoadingMentees = false;
      });
    }
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoUpdated);
    _searchController.dispose();
    _menteeSearchController.dispose();
    super.dispose();
  }

  void _onRepoUpdated() {
    if (mounted) {
      setState(() {});
      _loadMentees();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mentor = widget.repository.currentUser;
    final allRequests = widget.repository.mentorRequests;
    final pendingQueue = widget.repository.mentorPendingQueue;
    final endorsedCount = allRequests
        .where((r) => r.status == OdStatus.pendingHod || r.status == OdStatus.approved)
        .length;
    final approvedCount = allRequests.where((r) => r.status == OdStatus.approved).length;
    final rejectedCount = allRequests
        .where((r) => r.status == OdStatus.rejectedMentor || r.status == OdStatus.rejectedHod)
        .length;
    final withHodCount = allRequests.where((r) => r.status == OdStatus.pendingHod).length;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('mentor_scan_od_fab'),
        heroTag: 'mentor_qr_scanner_fab',
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => MentorQrScannerScreen(repository: widget.repository),
            ),
          );
        },
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white),
        label: const Text(
          'Scan OD Pass',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          _buildQueueTab(
            mentor,
            allRequests,
            pendingQueue,
            endorsedCount,
            approvedCount,
            rejectedCount,
            withHodCount,
          ),
          _buildMenteesTab(mentor),
          _buildProfileTab(mentor, allRequests.length, endorsedCount),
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
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: pendingQueue.isNotEmpty,
                  label: Text('${pendingQueue.length}'),
                  backgroundColor: AppColors.warning,
                  textColor: Colors.white,
                  child: const Icon(Icons.assignment_turned_in_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: pendingQueue.isNotEmpty,
                  label: Text('${pendingQueue.length}'),
                  backgroundColor: AppColors.warning,
                  textColor: Colors.white,
                  child: const Icon(Icons.assignment_turned_in_rounded, color: AppColors.primaryLight),
                ),
                label: 'OD Review',
              ),
              const NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups_rounded, color: AppColors.primaryLight),
                label: 'My Mentees',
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
  // TAB 1: OD REVIEW QUEUE
  // ==========================================
  Widget _buildQueueTab(
    UserProfile mentor,
    List<OdRequest> allRequests,
    List<OdRequest> pendingQueue,
    int endorsedCount,
    int approvedCount,
    int rejectedCount,
    int withHodCount,
  ) {
    final filtered = allRequests.where((r) {
      if (_selectedStatusFilter == 'Pending' && r.status != OdStatus.pendingMentor) {
        return false;
      }
      if (_selectedStatusFilter == 'Proof Review' && r.completionProofStatus != 'submitted') {
        return false;
      }
      if (_selectedStatusFilter == 'With HOD' && r.status != OdStatus.pendingHod) {
        return false;
      }
      if (_selectedStatusFilter == 'Approved' && r.status != OdStatus.approved) {
        return false;
      }
      if (_selectedStatusFilter == 'Declined' &&
          r.status != OdStatus.rejectedMentor &&
          r.status != OdStatus.rejectedHod) {
        return false;
      }

      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.toLowerCase().trim();
        final match = r.studentName.toLowerCase().contains(q) ||
            r.rollNumber.toLowerCase().contains(q) ||
            r.eventName.toLowerCase().contains(q) ||
            r.id.toLowerCase().contains(q) ||
            r.collegeOrVenue.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await widget.repository.fetchOdRequestsFromSupabase();
        await _loadMentees();
      },
      child: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MENTOR CONSOLE • CSE',
                            style: TextStyle(
                              color: AppColors.primaryLight.withValues(alpha: 0.8),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            mentor.name,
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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
                      ),
                      child: const Text(
                        'Class Counselor',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Assigned Class Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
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
                    children: [
                      const Icon(Icons.school_rounded, size: 16, color: AppColors.primaryLight),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Assigned: ${mentor.yearSection.isNotEmpty ? mentor.yearSection : "II Year - CSE Section C"} (Batch ${mentor.batchNumber > 0 ? mentor.batchNumber : 1})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          mentor.batchNumber == 2 ? 'Roll 46-90' : 'Roll 01-45',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),


                // Quick Stat Cards Grid
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricCard(
                        title: 'Pending Review',
                        value: '${pendingQueue.length}',
                        icon: Icons.pending_actions_rounded,
                        color: AppColors.warning,
                        isUrgent: pendingQueue.isNotEmpty,
                        onTap: () => setState(() => _selectedStatusFilter = 'Pending'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildMetricCard(
                        title: 'With HOD',
                        value: '$withHodCount',
                        icon: Icons.forward_to_inbox_rounded,
                        color: AppColors.primaryLight,
                        onTap: () => setState(() => _selectedStatusFilter = 'With HOD'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildMetricCard(
                        title: 'Total Approved',
                        value: '$approvedCount',
                        icon: Icons.verified_rounded,
                        color: AppColors.success,
                        onTap: () => setState(() => _selectedStatusFilter = 'Approved'),
                      ),
                    ),
                  ],
                ),

                // Post-Event Proof Verification Urgent Banner
                if (widget.repository.mentorCertificateQueue.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${widget.repository.mentorCertificateQueue.length} Post-OD Proof(s) Awaiting Review',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Verify certificates to allow students to apply for subsequent ODs.',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          onPressed: () => setState(() => _selectedStatusFilter = 'Proof Review'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF4F46E5),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: const Text('Review'),
                        ),
                      ],
                    ),
                  ),
                ],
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
                      hintText: 'Search student, reg no, or event...',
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
                const SizedBox(height: 12),

                // Filter Chips Row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ('All', allRequests.length),
                      ('Pending', pendingQueue.length),
                      ('Proof Review', widget.repository.mentorCertificateQueue.length),
                      ('With HOD', withHodCount),
                      ('Approved', approvedCount),
                      ('Declined', rejectedCount),
                    ].map((entry) {
                      final filter = entry.$1;
                      final count = entry.$2;
                      final isSelected = _selectedStatusFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text('$filter ($count)'),
                          selected: isSelected,
                          onSelected: (_) => setState(() => _selectedStatusFilter = filter),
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

        // List of Requests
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
                      child: Icon(
                        _selectedStatusFilter == 'Pending'
                            ? Icons.task_alt_rounded
                            : Icons.search_off_rounded,
                        size: 40,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _selectedStatusFilter == 'Pending'
                          ? 'All Mentee Applications Reviewed!'
                          : 'No Applications Found',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _searchQuery.isNotEmpty
                          ? 'No results match "$_searchQuery".'
                          : (_selectedStatusFilter == 'Pending'
                              ? 'Any newly submitted student OD will appear here instantly for review.'
                              : 'No OD applications match this filter status.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 30),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final req = filtered[index];
                  return _buildMentorRequestCard(req);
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
    required IconData icon,
    required Color color,
    bool isUrgent = false,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: isUrgent ? const Color(0xFFFFFBEB) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isUrgent ? const Color(0xFFFCD34D) : AppColors.cardBorder,
            width: isUrgent ? 1.5 : 1,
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
                Icon(icon, size: 20, color: color),
                if (isUrgent)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFFD97706),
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
                fontWeight: FontWeight.w800,
                color: isUrgent ? const Color(0xFFB45309) : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: isUrgent ? const Color(0xFFB45309) : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // REQUEST CARD
  // ==========================================
  Widget _buildMentorRequestCard(OdRequest request) {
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

    final isPending = request.status == OdStatus.pendingMentor;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPending ? const Color(0xFFFCD34D) : AppColors.cardBorder,
          width: isPending ? 1.5 : 1,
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
          onTap: () => _openReviewModal(request, readOnly: !isPending),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Category Badge & Status Badge (spaced, never overflowing)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: CategoryBadge(category: request.category, customLabel: request.customCategory, isCompact: true)),
                    const SizedBox(width: 6),
                    StatusBadge(status: request.status, isCompact: true),
                  ],
                ),
                const SizedBox(height: 12),

                // Student Profile Strip
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: AppColors.primaryLight,
                        child: Text(
                          request.studentName.isNotEmpty
                              ? request.studentName.split(' ').map((s) => s.isNotEmpty ? s[0] : '').take(2).join().toUpperCase()
                              : 'ST',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              request.studentName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${request.rollNumber} • ${request.yearSection}',
                              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),

                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Event Title & ID
                Text(
                  request.id,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  request.eventName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),

                // Venue Info
                Row(
                  children: [
                    const Icon(Icons.place_rounded, size: 13, color: AppColors.textSecondary),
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
                const SizedBox(height: 10),

                // Date & Duration Pill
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

                // Post-Event Proof Submitted Tag
                if (request.completionProofStatus == 'submitted') ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFA5B4FC)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFF4F46E5)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Post-Event Proof: ${request.completionProofDisplayTitle}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF4338CA)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (request.completionAchievement != null && request.completionAchievement!.isNotEmpty)
                                Text(
                                  request.completionAchievement!,
                                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF6366F1), fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4F46E5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'NEEDS VERIFICATION',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (request.isMentorUnblocked) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_open_rounded, size: 13, color: Color(0xFF16A34A)),
                        SizedBox(width: 4),
                        Text(
                          'OD Access Unblocked by Mentor (Exemption Active)',
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF15803D)),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Bottom Action
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (request.attachedProofName.isNotEmpty)
                      Expanded(
                        child: InkWell(
                          onTap: () => DocumentViewerHelper.openDocument(context, request, showActions: false),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  request.isProofImage ? Icons.image_rounded : Icons.attach_file_rounded,
                                  size: 14,
                                  color: request.hasValidProofUrl ? AppColors.primaryLight : AppColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    request.proofDisplayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: request.hasValidProofUrl ? AppColors.primaryLight : AppColors.textMuted,
                                      fontWeight: request.hasValidProofUrl ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    const SizedBox(width: 8),
                    if (isPending)
                      ElevatedButton.icon(
                        onPressed: () => _openReviewModal(request),
                        icon: const Icon(Icons.assignment_turned_in_rounded, size: 15),
                        label: const Text('Review & Endorse'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryLight,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      )
                    else if (request.completionProofStatus == 'submitted')
                      ElevatedButton.icon(
                        onPressed: () => _openReviewModal(request),
                        icon: const Icon(Icons.workspace_premium_rounded, size: 15),
                        label: const Text('Verify Proof'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4F46E5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      )
                    else
                      TextButton.icon(
                        onPressed: () => _openReviewModal(request, readOnly: true),
                        icon: const Icon(Icons.visibility_outlined, size: 14),
                        label: const Text('View Trail'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primaryLight,
                          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // REVIEW BOTTOM SHEET MODAL
  // ==========================================
  void _openReviewModal(OdRequest request, {bool readOnly = false}) {
    final remarksController = TextEditingController(
      text: request.mentorRemarks ??
          'Verified student participation. Strongly recommended for departmental OD sanction.',
    );
    final certRemarksController = TextEditingController(
      text: request.completionMentorRemarks ?? '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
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
                        Text(
                          readOnly ? 'Application Audit Details' : 'Mentor Endorsement Review',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        StatusBadge(status: request.status, isCompact: true),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Student Profile Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: AppColors.primary,
                                child: Text(
                                  request.studentName.isNotEmpty
                                      ? request.studentName.split(' ').map((s) => s.isNotEmpty ? s[0] : '').take(2).join().toUpperCase()
                                      : 'ST',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      request.studentName,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Reg No: ${request.rollNumber} • ${request.yearSection}',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Event Particulars Card
                    Container(
                      padding: const EdgeInsets.all(14),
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
                                request.id,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                              ),
                              CategoryBadge(category: request.category, customLabel: request.customCategory, isCompact: true),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            request.eventName,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.place_rounded, size: 14, color: AppColors.textSecondary),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  request.collegeOrVenue,
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.calendar_month_rounded, size: 14, color: AppColors.primaryLight),
                              const SizedBox(width: 6),
                              Text(
                                '${DateFormat('dd MMM yyyy').format(request.startDate)} - ${DateFormat('dd MMM yyyy').format(request.endDate)} • ${request.totalDays} Day(s) (${request.session.label})',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Student Rationale
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.notes_rounded, size: 14, color: AppColors.textSecondary),
                              SizedBox(width: 6),
                              Text(
                                'Student Rationale:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            request.reason,
                            style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF334155)),
                          ),
                          if (request.parentName != null && request.parentName!.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.family_restroom_rounded, size: 13, color: Color(0xFF475569)),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      'Parent: ${request.parentName}${request.parentPhone != null && request.parentPhone!.isNotEmpty ? ' (${request.parentPhone})' : ''}',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (request.parentPhone != null && request.parentPhone!.trim().isNotEmpty) ...[
                              const SizedBox(height: 8),
                              ElevatedButton.icon(
                                onPressed: () => _callParent(context, request.parentPhone!),
                                icon: const Icon(Icons.call_rounded, size: 16),
                                label: const Text('Call Parent'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF15803D),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Document Proof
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

                    // Mentor Input & Recommendation
                    if (!readOnly && request.status == OdStatus.pendingMentor) ...[
                      const Text(
                        'Mentor Recommendation Remarks *',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 8),

                      // Quick Tag Presets
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          'Verified participation & event brochure',
                          'Recommended for ${request.category.shortLabel}',
                          'Official college representation',
                          'Winner / Achievement recognized',
                          'Attendance is < 75%',
                        ].map((preset) {
                          return ActionChip(
                            label: Text(preset, style: const TextStyle(fontSize: 11)),
                            backgroundColor: const Color(0xFFF1F5F9),
                            onPressed: () {
                              setModalState(() {
                                remarksController.text = preset;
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
                          hintText: 'Enter endorsement notes for HOD...',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.cardBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.cardBorder),
                          ),
                          contentPadding: const EdgeInsets.all(12),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Actions
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                widget.repository.mentorReject(request.id, remarksController.text);
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('OD Request declined with mentor feedback.'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                side: const BorderSide(color: AppColors.error),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Decline'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                widget.repository.mentorApprove(request.id, remarksController.text);
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Endorsed & Transferred to HOD Panel!'),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.forward_to_inbox_rounded, size: 18),
                              label: const Text('Endorse & Send to HOD'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryLight,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      // Post-Event Proof Verification & Mentor Unblock Section
                      if (request.status == OdStatus.approved &&
                          (request.isDateOver ||
                              request.completionProofUrl != null ||
                              request.isCertificateRequired ||
                              request.isMentorUnblocked)) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: request.completionProofStatus == 'submitted'
                                  ? const Color(0xFF818CF8)
                                  : request.isCertificateVerified
                                      ? const Color(0xFF86EFAC)
                                      : request.isMentorUnblocked
                                          ? const Color(0xFF93C5FD)
                                          : const Color(0xFFE2E8F0),
                              width: request.completionProofStatus == 'submitted' ? 1.5 : 1.0,
                            ),
                            boxShadow: request.completionProofStatus == 'submitted'
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFF4F46E5).withValues(alpha: 0.08),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: request.isCertificateVerified
                                          ? const Color(0xFFDCFCE7)
                                          : request.completionProofStatus == 'submitted'
                                              ? const Color(0xFFEEF2FF)
                                              : request.isMentorUnblocked
                                                  ? const Color(0xFFDBEAFE)
                                                  : const Color(0xFFFEE2E2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      request.isCertificateVerified
                                          ? Icons.verified_rounded
                                          : request.completionProofStatus == 'submitted'
                                              ? Icons.workspace_premium_rounded
                                              : request.isMentorUnblocked
                                                  ? Icons.lock_open_rounded
                                                  : Icons.lock_rounded,
                                      size: 18,
                                      color: request.isCertificateVerified
                                          ? const Color(0xFF16A34A)
                                          : request.completionProofStatus == 'submitted'
                                              ? const Color(0xFF4F46E5)
                                              : request.isMentorUnblocked
                                                  ? const Color(0xFF2563EB)
                                                  : const Color(0xFFDC2626),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Post-OD Proof Verification',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          request.isCertificateVerified
                                              ? 'Verified by Mentor • Next OD Unlocked'
                                              : request.isMentorUnblocked
                                                  ? 'Exemption Granted by Mentor • OD Unlocked'
                                                  : request.completionProofStatus == 'submitted'
                                                      ? 'Proof Transferred from Student • Pending Verification'
                                                      : request.completionProofStatus == 'rejected'
                                                          ? 'Proof Rejected • Next OD Blocked'
                                                          : 'Proof Not Uploaded • Next OD Blocked',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: request.isCertificateVerified
                                                ? const Color(0xFF16A34A)
                                                : request.isMentorUnblocked
                                                    ? const Color(0xFF2563EB)
                                                    : request.completionProofStatus == 'submitted'
                                                        ? const Color(0xFF4F46E5)
                                                        : const Color(0xFFDC2626),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (request.completionProofUrl != null) ...[
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFE2E8F0)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            request.completionProofType == 'winner'
                                                ? Icons.emoji_events_rounded
                                                : Icons.card_membership_rounded,
                                            size: 16,
                                            color: request.completionProofType == 'winner'
                                                ? Colors.amber.shade800
                                                : AppColors.primaryLight,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              request.completionProofDisplayTitle,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (request.completionProofSubmittedAt != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          'Submitted: ${DateFormat('dd MMM yyyy, hh:mm a').format(request.completionProofSubmittedAt!)}',
                                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                        ),
                                      ],
                                      if (request.completionAchievement != null && request.completionAchievement!.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFEF3C7),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            'Achievement: ${request.completionAchievement!}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.amber.shade900,
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: () => DocumentViewerHelper.openCertificateDocument(context, request),
                                          icon: const Icon(Icons.remove_red_eye_rounded, size: 16),
                                          label: const Text('View / Preview Submitted Document'),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.primaryLight,
                                            side: const BorderSide(color: AppColors.primaryLight),
                                            padding: const EdgeInsets.symmetric(vertical: 10),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),

                                const Text(
                                  'Mentor Verification Notes & Feedback',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    'Verified official participant certificate',
                                    'Winner / prize record verified',
                                    'Certificate details match student record',
                                    'Certificate illegible / unreadable',
                                    'Event / student name mismatch',
                                  ].map((tag) {
                                    return ActionChip(
                                      label: Text(tag, style: const TextStyle(fontSize: 10.5)),
                                      backgroundColor: Colors.white,
                                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                                      padding: const EdgeInsets.symmetric(horizontal: 4),
                                      onPressed: () {
                                        setModalState(() {
                                          certRemarksController.text = tag;
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: certRemarksController,
                                  maxLines: 2,
                                  decoration: InputDecoration(
                                    hintText: 'Enter feedback regarding this certificate proof...',
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                    ),
                                    contentPadding: const EdgeInsets.all(10),
                                  ),
                                ),
                                const SizedBox(height: 14),

                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () async {
                                          await widget.repository.mentorVerifyCompletionProof(
                                            odId: request.id,
                                            approve: false,
                                            remarks: certRemarksController.text.trim().isNotEmpty
                                                ? certRemarksController.text.trim()
                                                : 'Proof rejected: Details mismatch or invalid document.',
                                          );
                                          if (!ctx.mounted) return;
                                          Navigator.of(ctx).pop();
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Proof rejected. Student remains blocked from next OD.'),
                                              backgroundColor: AppColors.error,
                                            ),
                                          );
                                        },
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.error,
                                          side: const BorderSide(color: AppColors.error),
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                        child: const Text('Reject Proof'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 2,
                                      child: ElevatedButton.icon(
                                        onPressed: () async {
                                          await widget.repository.mentorVerifyCompletionProof(
                                            odId: request.id,
                                            approve: true,
                                            remarks: certRemarksController.text.trim().isNotEmpty
                                                ? certRemarksController.text.trim()
                                                : 'Verified participant / winner proof. Student unblocked.',
                                          );
                                          if (!ctx.mounted) return;
                                          Navigator.of(ctx).pop();
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Proof Verified! Student is now unblocked to apply for next OD.'),
                                              backgroundColor: AppColors.success,
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.verified_rounded, size: 16),
                                        label: const Text('Verify & Allow Next OD'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF16A34A),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 12),
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else ...[
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFFFECACA)),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'The OD concluded, but the student has not yet uploaded their participant or winner certificate. Their next OD application is currently BLOCKED.',
                                          style: TextStyle(fontSize: 11.5, color: Color(0xFF991B1B), height: 1.3),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 12),
                              const Divider(color: Color(0xFFE2E8F0)),
                              const SizedBox(height: 6),
                              if (request.isMentorUnblocked)
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle_outline_rounded, size: 15, color: Color(0xFF2563EB)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Exemption active: "${request.mentorUnblockReason ?? 'Unblocked by mentor'}"',
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        await widget.repository.mentorBlockStudentAccess(
                                          odId: request.id,
                                          reason: 'Exemption revoked by mentor.',
                                        );
                                        if (!ctx.mounted) return;
                                        Navigator.of(ctx).pop();
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Exemption revoked. Student OD access is now blocked.'),
                                            backgroundColor: AppColors.error,
                                          ),
                                        );
                                      },
                                      child: const Text('Revoke Exemption', style: TextStyle(fontSize: 11, color: AppColors.error)),
                                    ),
                                  ],
                                )
                              else
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      _showMentorUnblockDialog(context, request, () {
                                        Navigator.of(ctx).pop();
                                      });
                                    },
                                    icon: const Icon(Icons.lock_open_rounded, size: 16),
                                    label: const Text('Mentor Unblock Override (Grant Exemption)'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFD97706),
                                      side: const BorderSide(color: Color(0xFFF59E0B)),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                      const Text(
                        'Approval Audit Trail',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 10),
                      ApprovalTimeline(request: request),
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

  // ==========================================
  // TAB 2: MY MENTEES DIRECTORY
  // ==========================================
  Widget _buildMenteesTab(UserProfile mentor) {
    final filtered = _mentees.where((m) {
      if (_menteeSearchQuery.trim().isEmpty) return true;
      final q = _menteeSearchQuery.toLowerCase().trim();
      return m.name.toLowerCase().contains(q) || m.rollNumber.toLowerCase().contains(q);
    }).toList();

    final totalMentees = filtered.length;
    final totalApproved = filtered.fold<int>(0, (sum, m) => sum + m.approvedCount);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'My Mentees Roster',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${mentor.yearSection.isNotEmpty ? mentor.yearSection : "II Year - CSE Section C"} • Counselor Allocation',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 16),

                // Mentees Status Summary
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.people_rounded, size: 20, color: AppColors.primaryLight),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$totalMentees', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                const Text('Assigned Mentees', style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.verified_rounded,
                                size: 20,
                                color: AppColors.success,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$totalApproved',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.success,
                                  ),
                                ),
                                const Text(
                                  'Approved ODs',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Bulk Actions: Block All / Unblock All
                Row(
                  children: [
                    Expanded(
                      child: Material(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: _mentees.isEmpty ? null : () => _showBulkBlockDialog(isBlock: true, mentor: mentor),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFCA5A5), width: 1.2),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Icon(Icons.block_rounded, size: 16, color: Color(0xFFDC2626)),
                                SizedBox(width: 6),
                                Text(
                                  'Block All',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Material(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: _mentees.isEmpty ? null : () => _showBulkBlockDialog(isBlock: false, mentor: mentor),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFBFDBFE), width: 1.2),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Icon(Icons.lock_open_rounded, size: 16, color: Color(0xFF2563EB)),
                                SizedBox(width: 6),
                                Text(
                                  'Unblock All',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF2563EB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Mentee Search
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: TextField(
                    controller: _menteeSearchController,
                    onChanged: (val) => setState(() => _menteeSearchQuery = val),
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'Search mentee by name or register number...',
                      hintStyle: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary, size: 20),
                      suffixIcon: _menteeSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _menteeSearchController.clear();
                                setState(() => _menteeSearchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),

        // Mentees List or Loading / Empty state
        if (_isLoadingMentees && _mentees.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )
        else if (filtered.isEmpty)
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
                      child: const Icon(
                        Icons.person_search_rounded,
                        size: 40,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _menteeSearchQuery.isNotEmpty
                          ? 'No Mentees Match Search'
                          : 'No Mentees Assigned Yet',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _menteeSearchQuery.isNotEmpty
                          ? 'No mentee found matching "$_menteeSearchQuery".'
                          : 'When students select ${mentor.name} (${mentor.yearSection.isNotEmpty ? mentor.yearSection : "II Year - CSE Section C"}, Batch ${mentor.batchNumber > 0 ? mentor.batchNumber : 1}) during their academic setup, they will appear here automatically.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final student = filtered[index];

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.cardBorder),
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
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: AppColors.primaryLight,
                              child: Text(
                                student.name.isNotEmpty
                                    ? student.name.split(' ').map((s) => s.isNotEmpty ? s[0] : '').take(2).join().toUpperCase()
                                    : 'ST',
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    student.name,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.textPrimary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    '${student.rollNumber} • ${student.section}',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppColors.primaryLight.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Text(
                                'Batch ${student.batchNumber}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        Row(
                          children: [
                            const Icon(Icons.assignment_outlined, size: 14, color: AppColors.textSecondary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Applied: ${student.appliedCount} ODs • Approved: ${student.approvedCount}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Direct Mentor Block / Unblock Button
                            Builder(
                              builder: (context) {
                                final isDirectBlocked = widget.repository.isStudentDirectlyBlocked(
                                      student.email,
                                      rollNumber: student.rollNumber,
                                    ) ||
                                    student.isBlocked;
                                return InkWell(
                                  onTap: () => _toggleStudentMentorBlock(student, isDirectBlocked),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isDirectBlocked ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isDirectBlocked ? const Color(0xFFFCA5A5) : const Color(0xFFCBD5E1),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isDirectBlocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                                          size: 13,
                                          color: isDirectBlocked ? const Color(0xFFDC2626) : const Color(0xFF475569),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          isDirectBlocked ? 'Unblock' : 'Block',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDirectBlocked ? const Color(0xFFDC2626) : const Color(0xFF334155),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),

                        // Institutional OD Blocking Check & Mentor Unblock Access
                        Builder(
                          builder: (context) {
                            final isBlocked = widget.repository.isMenteeBlocked(student.email);
                            final blockingOd = widget.repository.getMenteeBlockingOd(student.email);

                            if (isBlocked && blockingOd != null) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFFECACA)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Row(
                                          children: [
                                            Icon(Icons.block_rounded, size: 15, color: Color(0xFFDC2626)),
                                            SizedBox(width: 6),
                                            Text(
                                              'OD APPLICATION ACCESS BLOCKED',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFFDC2626),
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          blockingOd.completionProofStatus == 'submitted'
                                              ? 'Student submitted proof for "${blockingOd.eventName}" — awaiting your verification.'
                                              : blockingOd.completionProofStatus == 'rejected'
                                                  ? 'Proof rejected for "${blockingOd.eventName}". Needs valid re-upload.'
                                                  : 'OD for "${blockingOd.eventName}" concluded on ${DateFormat('dd MMM').format(blockingOd.endDate)}, but participant / winner proof has not been verified.',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF7F1D1D), height: 1.3),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            if (blockingOd.completionProofStatus == 'submitted') ...[
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  onPressed: () => _openReviewModal(blockingOd),
                                                  icon: const Icon(Icons.workspace_premium_rounded, size: 14),
                                                  label: const Text('Review Proof'),
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: const Color(0xFF4F46E5),
                                                    side: const BorderSide(color: Color(0xFF6366F1)),
                                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                            ],
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                onPressed: () => _showMentorUnblockMenteeModal(context, student, blockingOd),
                                                icon: const Icon(Icons.lock_open_rounded, size: 14),
                                                label: const Text('Unblock OD Access'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color(0xFFD97706),
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            } else if (blockingOd?.isMentorUnblocked == true) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.lock_open_rounded, size: 13, color: Color(0xFF2563EB)),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          'OD Unblocked by Mentor: "${blockingOd?.mentorUnblockReason ?? 'Exemption Active'}"',
                                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF1E40AF)),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ],
                    ),
                  );
                },
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    );
  }

  // ==========================================
  // MENTOR UNBLOCK OVERRIDE DIALOGS
  // ==========================================
  void _showMentorUnblockDialog(BuildContext context, OdRequest request, VoidCallback onDone) {
    final reasonController = TextEditingController(
      text: 'Exemption granted by mentor for subsequent OD applications.',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF3C7),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_open_rounded, color: Color(0xFFD97706), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Grant OD Unblock Exemption',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        Text(
                          '${request.studentName} (${request.rollNumber})',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Event: ${request.eventName}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Allow this student to apply for subsequent ODs even if the certificate verification for this event is still pending or exempted.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFFB45309), height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Reason for Exemption *',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  'Organizers delayed certificates',
                  'Verified offline by mentor',
                  'Urgent upcoming competition',
                  'Special departmental approval',
                ].map((preset) {
                  return ActionChip(
                    label: Text(preset, style: const TextStyle(fontSize: 11)),
                    backgroundColor: const Color(0xFFF1F5F9),
                    onPressed: () => reasonController.text = preset,
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Enter justification for unblocking student...',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final reason = reasonController.text.trim().isNotEmpty
                            ? reasonController.text.trim()
                            : 'Exemption authorized by mentor.';
                        await widget.repository.mentorUnblockStudentAccess(
                          odId: request.id,
                          reason: reason,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        onDone();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('OD application access unblocked for ${request.studentName}.'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      },
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: const Text('Confirm Unblock'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _updateLocalBulkMenteeBlockState(bool isBlocked, String? reason) {
    setState(() {
      _mentees = _mentees.map((m) {
        return m.copyWith(
          isBlocked: isBlocked,
          blockReason: isBlocked ? reason : null,
        );
      }).toList();
    });
  }

  void _showBulkBlockDialog({required bool isBlock, required UserProfile mentor}) {
    if (_mentees.isEmpty) return;

    if (!isBlock) {
      // Bulk Unblock Confirmation Dialog
      bool isSaving = false;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            contentPadding: const EdgeInsets.all(22),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFF6FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_open_rounded, color: Color(0xFF2563EB), size: 36),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Unblock All Mentees',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 10),
                Text(
                  'Allow all ${_mentees.length} assigned students to apply for On-Duty (OD) again?',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                setDialogState(() => isSaving = true);
                                final res = await widget.repository.toggleMentorBlockAllStudents(
                                  mentees: _mentees,
                                  block: false,
                                  mentorEmail: mentor.email,
                                );
                                if (!dialogCtx.mounted) return;
                                Navigator.of(dialogCtx).pop();
                                _updateLocalBulkMenteeBlockState(false, null);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      res.success
                                          ? 'All ${_mentees.length} mentees have been unblocked. They can now apply for OD.'
                                          : 'Unblocked locally, but database sync failed: ${res.error ?? "Unknown error"}',
                                    ),
                                    backgroundColor: res.success ? AppColors.success : AppColors.warning,
                                  ),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Unblock All', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      // Bulk Block Confirmation Dialog
      final reasonCtrl = TextEditingController(text: 'Blocked by mentor until further notice.');
      bool isSaving = false;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            contentPadding: const EdgeInsets.all(22),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF2F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.block_rounded, color: Color(0xFFDC2626), size: 36),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    'Block All ${_mentees.length} Mentees?',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'All ${_mentees.length} students in ${mentor.yearSection.isNotEmpty ? mentor.yearSection : "your section"} will be blocked from applying for OD in single time.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500, height: 1.3),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Reason for blocking (visible to students):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonCtrl,
                  enabled: !isSaving,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Enter reason for blocking OD access...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.all(10),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                setDialogState(() => isSaving = true);
                                final r = reasonCtrl.text.trim().isNotEmpty
                                    ? reasonCtrl.text.trim()
                                    : 'Blocked by mentor until further notice.';
                                final res = await widget.repository.toggleMentorBlockAllStudents(
                                  mentees: _mentees,
                                  block: true,
                                  reason: r,
                                  mentorEmail: mentor.email,
                                );
                                if (!dialogCtx.mounted) return;
                                Navigator.of(dialogCtx).pop();
                                _updateLocalBulkMenteeBlockState(true, r);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      res.success
                                          ? 'All ${_mentees.length} mentees have been blocked from applying for OD.'
                                          : 'Blocked locally, but database sync failed: ${res.error ?? "Unknown error"}',
                                    ),
                                    backgroundColor: res.success ? AppColors.error : AppColors.warning,
                                  ),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Confirm Block All', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ).then((_) => reasonCtrl.dispose());
    }
  }

  void _updateLocalMenteeBlockState(MenteeRecord student, bool isBlocked, String? reason) {
    final targetRoll = student.rollNumber.trim().toUpperCase();
    final targetEmail = student.email.trim().toLowerCase();
    setState(() {
      _mentees = _mentees.map((m) {
        final sameRoll = targetRoll.isNotEmpty && m.rollNumber.trim().toUpperCase() == targetRoll;
        final sameEmail = targetEmail.isNotEmpty && m.email.trim().toLowerCase() == targetEmail;
        if (sameRoll || sameEmail) {
          return m.copyWith(
            isBlocked: isBlocked,
            blockReason: isBlocked ? reason : null,
          );
        }
        return m;
      }).toList();
    });
  }

  void _toggleStudentMentorBlock(MenteeRecord student, bool isCurrentlyBlocked) {
    if (isCurrentlyBlocked) {
      // Unblock confirmation
      bool isSaving = false;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            contentPadding: const EdgeInsets.all(22),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFF6FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_open_rounded, color: Color(0xFF2563EB), size: 36),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Unblock Student OD Access',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 10),
                Text(
                  'Allow ${student.name} (${student.rollNumber}) to apply for On-Duty (OD) again?',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                setDialogState(() => isSaving = true);
                                final res = await widget.repository.toggleMentorStudentBlock(
                                  studentEmail: student.email,
                                  rollNumber: student.rollNumber,
                                  studentName: student.name,
                                  mentorEmail: student.mentorEmail,
                                  year: student.year,
                                  section: student.section,
                                  batchNumber: student.batchNumber,
                                  block: false,
                                );
                                if (!dialogCtx.mounted) return;
                                Navigator.of(dialogCtx).pop();
                                _updateLocalMenteeBlockState(student, false, null);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      res.success
                                          ? '${student.name} has been unblocked. Can now apply for OD.'
                                          : 'Unblocked locally, but database sync failed: ${res.error ?? "Unknown error"}',
                                    ),
                                    backgroundColor: res.success ? AppColors.success : AppColors.warning,
                                  ),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Unblock', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      // Block dialog with optional reason
      final reasonCtrl = TextEditingController(text: 'Blocked by mentor until further notice.');
      bool isSaving = false;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            contentPadding: const EdgeInsets.all(22),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF2F2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.block_rounded, color: Color(0xFFDC2626), size: 36),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    'Block ${student.name}?',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    '${student.rollNumber} • ${student.section}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Reason for blocking (visible to student):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: reasonCtrl,
                  enabled: !isSaving,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Enter reason for blocking OD access...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.all(10),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                setDialogState(() => isSaving = true);
                                final r = reasonCtrl.text.trim().isNotEmpty
                                    ? reasonCtrl.text.trim()
                                    : 'Blocked by mentor until further notice.';
                                final res = await widget.repository.toggleMentorStudentBlock(
                                  studentEmail: student.email,
                                  rollNumber: student.rollNumber,
                                  studentName: student.name,
                                  mentorEmail: student.mentorEmail,
                                  year: student.year,
                                  section: student.section,
                                  batchNumber: student.batchNumber,
                                  block: true,
                                  reason: r,
                                );
                                if (!dialogCtx.mounted) return;
                                Navigator.of(dialogCtx).pop();
                                _updateLocalMenteeBlockState(student, true, r);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      res.success
                                          ? '${student.name} has been blocked from applying for OD.'
                                          : 'Blocked locally, but database sync failed: ${res.error ?? "Unknown error"}',
                                    ),
                                    backgroundColor: res.success ? AppColors.error : AppColors.warning,
                                  ),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Confirm Block', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ).then((_) => reasonCtrl.dispose());
    }
  }

  void _showMentorUnblockMenteeModal(BuildContext context, MenteeRecord student, OdRequest? blockingOd) {
    final reasonController = TextEditingController(
      text: 'Exemption granted by mentor for subsequent OD applications.',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFEF3C7),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_open_rounded, color: Color(0xFFD97706), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Unblock Mentee OD Access',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        Text(
                          '${student.name} (${student.rollNumber})',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Blocking Event: ${blockingOd?.eventName ?? "Past OD Event"}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF92400E)),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Granting this unblock exemption allows the student to immediately apply for their next OD even without uploading or obtaining mentor verification for this completed event.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFFB45309), height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Reason for Exemption *',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  'Organizers delayed certificates',
                  'Verified offline by mentor',
                  'Urgent upcoming competition',
                  'Special departmental approval',
                ].map((preset) {
                  return ActionChip(
                    label: Text(preset, style: const TextStyle(fontSize: 11)),
                    backgroundColor: const Color(0xFFF1F5F9),
                    onPressed: () => reasonController.text = preset,
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Enter justification for unblocking student...',
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final reason = reasonController.text.trim().isNotEmpty
                            ? reasonController.text.trim()
                            : 'Exemption authorized by mentor.';
                        await widget.repository.mentorUnblockMenteeByEmail(
                          studentEmail: student.email,
                          reason: reason,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        setState(() {});
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('OD access unblocked for ${student.name}. Next OD can now be applied.'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      },
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: const Text('Confirm Unblock'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ==========================================
  // TAB 3: FACULTY PROFILE
  // ==========================================
  Widget _buildProfileTab(UserProfile mentor, int totalProcessed, int endorsedCount) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Faculty Profile',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Department of Computer Science & Engineering',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 16),

                // Faculty Identity Card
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
                                'FACULTY MENTOR',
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
                                mentor.name.isNotEmpty
                                    ? mentor.name.split(' ').map((s) => s.isNotEmpty ? s[0] : '').take(2).join().toUpperCase()
                                    : 'DR',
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
                                    mentor.name,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    mentor.email,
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
                                  const Text('FACULTY ID', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 1),
                                  Text(
                                    mentor.rollNumber.isNotEmpty ? mentor.rollNumber : mentor.id,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFFFDE68A),
                                    ),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  const Text('OFFICE CABIN', style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 1),
                                  Text(
                                    mentor.cabin.isNotEmpty ? mentor.cabin : 'IST',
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

                // Academic Assignment Details Card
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
                          Icon(Icons.assignment_ind_rounded, size: 18, color: AppColors.primaryLight),
                          SizedBox(width: 8),
                          Text(
                            'Counselor Allocation',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildProfileInfoRow('Department', 'Computer Science & Engineering'),
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                      _buildProfileInfoRow('Assigned Batch', '${mentor.yearSection.isNotEmpty ? mentor.yearSection : "II Year - CSE C"} (Batch ${mentor.batchNumber > 0 ? mentor.batchNumber : 1})'),
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                      _buildProfileInfoRow('Student Roll Range', mentor.batchNumber == 2 ? 'Roll 46 - 90' : 'Roll 01 - 45'),
                      const Divider(height: 16, color: Color(0xFFF1F5F9)),
                      _buildProfileInfoRow('Endorsed Applications', '$endorsedCount Requests'),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Institutional Regulations Card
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
                      const Row(
                        children: [
                          Icon(Icons.policy_rounded, color: AppColors.primaryLight, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Mentor Responsibilities & SOP',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildRegulationBullet('Verify 75% attendance criterion before forwarding to HOD.'),
                      _buildRegulationBullet('Check legitimacy of attached invitation brochure/letter.'),
                      _buildRegulationBullet('Process pending requests at least 2 working days in advance.'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Sign Out Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => _confirmSignOut(),
                    icon: const Icon(Icons.logout_rounded, color: AppColors.error, size: 18),
                    label: const Text(
                      'Sign Out from Mentor Console',
                      style: TextStyle(
                        color: AppColors.error,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      backgroundColor: const Color(0xFFFEF2F2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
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

  Widget _buildProfileInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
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
          'Are you sure you want to sign out from the SRM CSE Mentor Console?',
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
