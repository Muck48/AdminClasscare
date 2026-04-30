import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:admin_classcare/admin/report_detail_modal.dart';
import 'package:admin_classcare/theme/admin_theme.dart';

class ReportStatusBadgeStyle {
  const ReportStatusBadgeStyle({
    required this.label,
    required this.textColor,
    required this.backgroundColor,
    required this.accentColor,
  });

  final String label;
  final Color textColor;
  final Color backgroundColor;
  final Color accentColor;
}

ReportStatusBadgeStyle resolveReportStatusBadgeStyle(String? rawStatus) {
  final normalized = (rawStatus ?? '').toUpperCase().trim();
  if (normalized == 'RESOLVED') {
    return const ReportStatusBadgeStyle(
      label: 'Resolved',
      textColor: Color(0xFF2E7D32),
      backgroundColor: Color(0xFFE8F5E9),
      accentColor: Color(0xFF2E7D32),
    );
  }
  if (normalized == 'CLOSED' || normalized == 'SUCCESS') {
    return const ReportStatusBadgeStyle(
      label: 'Closed',
      textColor: Color(0xFF546E7A),
      backgroundColor: Color(0xFFECEFF1),
      accentColor: Color(0xFF546E7A),
    );
  }
  if (normalized == 'IN REVIEW' || normalized == 'INREVIEW') {
    return const ReportStatusBadgeStyle(
      label: 'In Review',
      textColor: Color(0xFF1565C0),
      backgroundColor: Color(0xFFE3F2FD),
      accentColor: Color(0xFF1565C0),
    );
  }
  return const ReportStatusBadgeStyle(
    label: 'Pending',
    textColor: Color(0xFFE65100),
    backgroundColor: Color(0xFFFFF3E0),
    accentColor: Color(0xFFE65100),
  );
}

const ReportStatusBadgeStyle aiCriticalBadgeStyle = ReportStatusBadgeStyle(
  label: 'AI Critical',
  textColor: Color(0xFFF57F17),
  backgroundColor: Color(0xFFFFF8E1),
  accentColor: Color(0xFFF57F17),
);

class NewReportsPage extends StatefulWidget {
  const NewReportsPage({super.key});
  @override
  State<NewReportsPage> createState() => _NewReportsPageState();
}

class _NewReportsPageState extends State<NewReportsPage>
    with SingleTickerProviderStateMixin {
  final SupabaseClient supabase = Supabase.instance.client;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  late AnimationController _animationController;
  late Animation<double> _contentFadeAnimation;
  String _searchQuery = '';
  String _statusFilter = 'all';
  bool _flaggedOnly = false;
  final Set<String> _selectedReportKeys = <String>{};
  Timer? _searchDebounce;
  Timer? _clockTimer;
  Timer? _refreshTimer;
  DateTime _now = DateTime.now();
  late final String _adminEmail;
  String? _hoveredReportKey;

  List<Map<String, dynamic>> _reports = [];
  bool _isLoadingReports = true;
  String? _reportsError;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _contentFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _animationController.forward();
    _adminEmail = supabase.auth.currentUser?.email?.trim().isNotEmpty == true
        ? supabase.auth.currentUser!.email!.trim()
        : 'admin@classcare.com';
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
    _fetchReports();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _fetchReports();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _fetchReports() async {
    try {
      final rows = await supabase
          .from('reports')
          .select('*')
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _reports = (rows as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        _reportsError = null;
        _isLoadingReports = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reportsError = e.toString();
        _isLoadingReports = false;
      });
    }
  }

  List<Map<String, dynamic>> _applyFilters(List<Map<String, dynamic>> reports) {
    final query = _searchQuery.trim().toLowerCase();
    return reports.where((r) {
      final status = r['status']?.toString().toUpperCase().trim() ?? '';
      final trackingId =
          r['tracking_id']?.toString().toLowerCase().trim() ?? '';
      final description =
          r['description']?.toString().toLowerCase().trim() ?? '';
      final location = _reportLocation(r).toLowerCase();
      final isFlagged = r['is_flagged'] == true;

      if (_flaggedOnly && !isFlagged) return false;
      if (_statusFilter == 'pending' &&
          !(status == 'PENDING' || status == 'SUBMITTED' || status.isEmpty)) {
        return false;
      }
      if (_statusFilter == 'in-review' &&
          !(status == 'IN REVIEW' || status == 'INREVIEW')) {
        return false;
      }
      if (query.isEmpty) return true;
      return trackingId.contains(query) ||
          description.contains(query) ||
          location.contains(query);
    }).toList();
  }

  String _reportLocation(Map<String, dynamic> report) {
    final location = report['location']?.toString().trim();
    if (location != null && location.isNotEmpty) return location;

    final address = report['address']?.toString().trim();
    if (address != null && address.isNotEmpty) return address;

    final campus = report['campus']?.toString().trim();
    if (campus != null && campus.isNotEmpty) return campus;

    return 'Not specified';
  }

  String _reportKey(Map<String, dynamic> report) {
    final trackingId = report['tracking_id']?.toString().trim();
    if (trackingId != null && trackingId.isNotEmpty) {
      return 'tracking:$trackingId';
    }

    final id =
        report['id']?.toString().trim() ??
        report['ID']?.toString().trim() ??
        '';
    if (id.isNotEmpty) return 'id:$id';

    return 'unknown:${report.hashCode}';
  }

  bool _isSelected(Map<String, dynamic> report) {
    return _selectedReportKeys.contains(_reportKey(report));
  }

  void _toggleSelected(Map<String, dynamic> report) {
    final key = _reportKey(report);
    setState(() {
      if (!_selectedReportKeys.add(key)) {
        _selectedReportKeys.remove(key);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedReportKeys.clear();
    });
  }

  Future<void> _bulkUpdateStatus(
    List<Map<String, dynamic>> reports,
    String newStatus,
  ) async {
    final selectedReports = reports.where(_isSelected).toList();
    if (selectedReports.isEmpty) return;

    final ids = selectedReports
        .map((report) => report['id'] ?? report['ID'])
        .where((id) => id != null)
        .toList();

    if (ids.isEmpty) return;

    try {
      await supabase
          .from('reports')
          .update({'status': newStatus})
          .inFilter('id', ids);
      if (!mounted) return;
      setState(() {
        _selectedReportKeys.clear();
      });
      await _fetchReports();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Bulk update failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  List<Map<String, dynamic>> _dedupeReports(List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final r in rows) {
      final key = (r['tracking_id']?.toString().trim().isNotEmpty ?? false)
          ? 'tracking:${r['tracking_id']}'
          : 'id:${r['id'] ?? r['ID'] ?? ''}';
      if (key.endsWith(':')) continue;
      if (seen.add(key)) {
        result.add(r);
      }
    }
    return result;
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() {
        _searchQuery = value;
      });
    });
  }

  String _shortHeadline(Map<String, dynamic> report) {
    final description = report['description']?.toString().trim() ?? '';
    final category = report['category']?.toString().trim() ?? '';
    var headline = description.isNotEmpty ? description : category;
    if (headline.isEmpty) return 'No topic';

    headline = headline.replaceAll(RegExp(r'\s+'), ' ');
    if (headline.length > 52) {
      return '${headline.substring(0, 52)}...';
    }
    return headline;
  }

  String? _extractCloseReason(Map<String, dynamic> report) {
    final explicitReason = report['close_reason']?.toString().trim();
    if (explicitReason != null && explicitReason.isNotEmpty) {
      return explicitReason;
    }

    final aiSummary = report['ai_summary']?.toString();
    if (aiSummary == null || aiSummary.isEmpty) return null;

    const markers = ['ปิดอัตโนมัติ:', 'Auto closed:', 'Auto-close reason:'];
    for (final marker in markers) {
      final markerIndex = aiSummary.indexOf(marker);
      if (markerIndex >= 0) {
        return aiSummary.substring(markerIndex).trim();
      }
    }
    return null;
  }

  Future<void> _logout() async {
    try {
      await supabase.auth.signOut();
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/login');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to logout: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isMobile = MediaQuery.of(context).size.width < 1100;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AdminTheme.background,
      drawer: isMobile ? _buildSidebar(true) : null,
      body: FadeTransition(
        opacity: _contentFadeAnimation,
        child: Row(
          children: [
            if (!isMobile) _buildSidebar(false),
            Expanded(
              child: Column(
                children: [
                  _buildHeader(isMobile),
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        if (_reportsError != null) {
                          return _buildErrorState();
                        }
                        if (_isLoadingReports) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final allReports = _dedupeReports(_reports);
                        final dedupedReports = _applyFilters(allReports);

                        final actionRequired = dedupedReports.where((r) {
                          final s = r['status']?.toString().toUpperCase() ?? '';
                          return s == 'PENDING' || s == 'SUBMITTED' || s == '';
                        }).toList();

                        final inReview = dedupedReports.where((r) {
                          final s = r['status']?.toString().toUpperCase() ?? '';
                          return s == 'IN REVIEW' || s == 'INREVIEW';
                        }).toList();

                        final resolved = allReports
                            .where(
                              (r) =>
                                  r['status']?.toString().toUpperCase() ==
                                  'RESOLVED',
                            )
                            .length;
                        final closed = allReports.where((r) {
                          final s = r['status']?.toString().toUpperCase() ?? '';
                          return s == 'CLOSED' || s == 'SUCCESS';
                        }).length;

                        final aiFlaggedCount = [
                          ...actionRequired,
                          ...inReview,
                        ].where((r) => r['is_flagged'] == true).length;
                        final selectedCount = dedupedReports
                            .where(_isSelected)
                            .length;

                        return Stack(
                          children: [
                            SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(
                                35,
                                35,
                                35,
                                selectedCount > 0 ? 140 : 35,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildSearchAndFilterBar(),
                                  const SizedBox(height: 20),
                                  _buildInfoCards(
                                    total: allReports.length,
                                    pending: actionRequired.length,
                                    inReview: inReview.length,
                                    flagged: aiFlaggedCount,
                                    resolved: resolved,
                                    closed: closed,
                                  ),
                                  const SizedBox(height: 25),
                                  if (aiFlaggedCount > 0)
                                    _buildWarningBanner(aiFlaggedCount),
                                  const SizedBox(height: 25),
                                  _buildSectionHeader(
                                    icon: Icons.inbox_rounded,
                                    title: 'Action Required',
                                    color: const Color(0xFFB23A3A),
                                    count: actionRequired.length,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildReportsTable(actionRequired, 'action'),
                                  const SizedBox(height: 35),
                                  _buildSectionHeader(
                                    icon: Icons.manage_search_rounded,
                                    title: 'In Review',
                                    color: Colors.amber.shade700,
                                    count: inReview.length,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildReportsTable(inReview, 'review'),
                                  const SizedBox(height: 35),
                                ],
                              ),
                            ),
                            _buildFloatingBulkAction(
                              dedupedReports,
                              selectedCount,
                            ),
                          ],
                        );
                      },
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

  // --- Widgets ---

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Unable to load reports: $_reportsError',
              style: const TextStyle(color: Colors.redAccent),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _fetchReports,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingBulkAction(
    List<Map<String, dynamic>> dedupedReports,
    int selectedCount,
  ) {
    return Positioned(
      left: 20,
      right: 20,
      bottom: 16,
      child: SafeArea(
        top: false,
        child: IgnorePointer(
          ignoring: selectedCount == 0,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            offset: selectedCount > 0 ? Offset.zero : const Offset(0, 0.25),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: selectedCount > 0 ? 1 : 0,
              child: selectedCount > 0
                  ? _buildBulkActionBar(dedupedReports, selectedCount)
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReportsTable(
    List<Map<String, dynamic>> reports,
    String section,
  ) {
    return Container(
      decoration: AdminTheme.cardDecoration,
      child: Column(
        children: [
          if (reports.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AdminTheme.spacing3xl),
              child: _buildEmptyState(section),
            )
          else
            ...reports.asMap().entries.map((entry) {
              final index = entry.key;
              final report = entry.value;
              final rowKey = _reportKey(report);
              final statusStyle = resolveReportStatusBadgeStyle(
                report['status']?.toString(),
              );
              final isFlagged = report['is_flagged'] == true;
              final isHovered = _hoveredReportKey == rowKey;
              final urgencyRaw =
                  double.tryParse(report['urgency_score']?.toString() ?? '0') ??
                  0;
              final urgency = urgencyRaw.clamp(0, 5) / 5;

              return TweenAnimationBuilder<double>(
                duration: Duration(milliseconds: 220 + (index * 55)),
                curve: Curves.easeOutCubic,
                tween: Tween(begin: 0, end: 1),
                builder: (context, value, child) {
                  return Transform.translate(
                    offset: Offset(0, (1 - value) * 12),
                    child: Opacity(opacity: value, child: child),
                  );
                },
                child: MouseRegion(
                  onEnter: (_) {
                    if (mounted) setState(() => _hoveredReportKey = rowKey);
                  },
                  onExit: (_) {
                    if (mounted && _hoveredReportKey == rowKey) {
                      setState(() => _hoveredReportKey = null);
                    }
                  },
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 760;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        margin: const EdgeInsets.symmetric(
                          horizontal: AdminTheme.spacingMd,
                          vertical: AdminTheme.spacingSm,
                        ),
                        decoration: BoxDecoration(
                          color: isHovered
                              ? const Color(0xFFFDF6F6)
                              : (isFlagged
                                    ? aiCriticalBadgeStyle.backgroundColor
                                          .withOpacity(0.28)
                                    : Colors.white),
                          borderRadius: BorderRadius.circular(
                            AdminTheme.radiusMd,
                          ),
                          border: Border.all(color: const Color(0xFFF1F1F1)),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            children: [
                              Container(
                                width: 4,
                                decoration: BoxDecoration(
                                  color: statusStyle.accentColor,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(14),
                                    bottomLeft: Radius.circular(14),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    AdminTheme.spacingLg,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Checkbox(
                                            value: _isSelected(report),
                                            onChanged: (_) =>
                                                _toggleSelected(report),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          Expanded(
                                            child: Text(
                                              report['tracking_id']
                                                      ?.toString() ??
                                                  'N/A',
                                              style: AdminTheme.labelLg
                                                  .copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          Text(
                                            _formatRelativeTime(
                                              report['created_at']?.toString(),
                                            ),
                                            style: AdminTheme.labelSm.copyWith(
                                              color: AdminTheme.textSecondary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(
                                        height: AdminTheme.spacingSm,
                                      ),
                                      Text(
                                        _shortHeadline(report),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AdminTheme.bodyMd.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: AdminTheme.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(
                                        height: AdminTheme.spacingSm,
                                      ),
                                      Wrap(
                                        spacing: AdminTheme.spacingSm,
                                        children: [
                                          _buildStatusChip(
                                            report['status']?.toString(),
                                          ),
                                          if (isFlagged)
                                            _buildStatusChip(
                                              aiCriticalBadgeStyle.label,
                                              overrideStyle:
                                                  aiCriticalBadgeStyle,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(
                                        height: AdminTheme.spacingMd,
                                      ),
                                      Text(
                                        'Location: ${_reportLocation(report)}',
                                        style: AdminTheme.bodySm,
                                      ),
                                      const SizedBox(
                                        height: AdminTheme.spacingMd,
                                      ),
                                      _buildUrgencyRow(
                                        urgency,
                                        statusStyle.accentColor,
                                        report,
                                        isCompact,
                                      ),
                                      if (_extractCloseReason(report) !=
                                          null) ...[
                                        const SizedBox(
                                          height: AdminTheme.spacingSm,
                                        ),
                                        Text(
                                          _extractCloseReason(report)!,
                                          style: AdminTheme.labelSm.copyWith(
                                            color: const Color(0xFF8B2626),
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildUrgencyRow(
    double urgency,
    Color color,
    Map<String, dynamic> report,
    bool isCompact,
  ) {
    final score = urgency * 5;
    final urgencyColor = AdminTheme.getUrgencyColor(score);
    final bgColor = AdminTheme.getUrgencyBackgroundColor(score);

    final progressBar = Expanded(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AdminTheme.radiusSm),
        child: LinearProgressIndicator(
          value: urgency,
          minHeight: AdminTheme.progressBarHeight,
          backgroundColor: bgColor,
          valueColor: AlwaysStoppedAnimation(urgencyColor),
        ),
      ),
    );

    final actionBtn = ElevatedButton.icon(
      onPressed: () => showReportDetail(context, report),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        elevation: 4,
        padding: const EdgeInsets.symmetric(
          horizontal: AdminTheme.spacingXl,
          vertical: AdminTheme.spacingLg,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        ),
      ),
      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
      label: const Text(
        'Process',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    );

    if (isCompact) {
      return Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 72,
                child: Text('Urgency', style: AdminTheme.labelMd),
              ),
              progressBar,
              const SizedBox(width: AdminTheme.spacingSm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AdminTheme.spacingMd,
                  vertical: AdminTheme.spacingSm,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(AdminTheme.radiusSm),
                ),
                child: Text(
                  '${score.toStringAsFixed(1)}/5',
                  style: AdminTheme.labelMd.copyWith(
                    color: urgencyColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AdminTheme.spacingMd),
          SizedBox(width: double.infinity, child: actionBtn),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(width: 72, child: Text('Urgency', style: AdminTheme.labelMd)),
        progressBar,
        const SizedBox(width: AdminTheme.spacingSm),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AdminTheme.spacingMd,
            vertical: AdminTheme.spacingSm,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AdminTheme.radiusSm),
          ),
          child: Text(
            '${score.toStringAsFixed(1)}/5',
            style: AdminTheme.labelMd.copyWith(
              color: urgencyColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AdminTheme.spacingMd),
        actionBtn,
      ],
    );
  }

  // --- Other Helper Widgets ---

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required Color color,
    required int count,
  }) {
    return Row(
      children: [
        Icon(icon, color: color, size: AdminTheme.iconSizeSm),
        const SizedBox(width: AdminTheme.spacingMd),
        Text(
          title,
          style: AdminTheme.labelLg.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(width: AdminTheme.spacingMd),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AdminTheme.spacingSm,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: AdminTheme.labelSm.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(bool isMobile) {
    final dateText =
        '${_now.day.toString().padLeft(2, '0')}/${_now.month.toString().padLeft(2, '0')}/${_now.year} ${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}';
    return Container(
      height: 84,
      padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingLg),
      decoration: const BoxDecoration(
        color: AdminTheme.surface,
        border: Border(bottom: BorderSide(color: AdminTheme.divider)),
      ),
      child: Row(
        children: [
          if (isMobile)
            IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
          const Icon(
            Icons.grid_view_rounded,
            color: AdminTheme.primaryRed,
            size: AdminTheme.iconSizeMd,
          ),
          const SizedBox(width: AdminTheme.spacingMd),
          Text(
            'Dashboard / New Reports',
            style: AdminTheme.labelLg.copyWith(fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AdminTheme.spacingMd,
              vertical: AdminTheme.spacingSm,
            ),
            decoration: BoxDecoration(
              color: AdminTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
            ),
            child: Text(
              dateText,
              style: AdminTheme.labelMd.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: AdminTheme.spacingMd),
          _buildAdminAvatar(),
        ],
      ),
    );
  }

  Widget _buildAdminAvatar() {
    return PopupMenuButton<String>(
      onSelected: (v) {
        if (v == 'logout') _logout();
      },
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
      ),
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 18, color: Colors.red),
              SizedBox(width: 8),
              Text('Logout'),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AdminTheme.spacingMd,
          vertical: AdminTheme.spacingSm,
        ),
        decoration: BoxDecoration(
          color: AdminTheme.surfaceAlt,
          borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.account_circle,
              size: 20,
              color: AdminTheme.primaryRed,
            ),
            const SizedBox(width: AdminTheme.spacingSm),
            Text(
              _adminEmail.split('@')[0],
              style: AdminTheme.labelMd.copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchAndFilterBar() => Container(
    padding: const EdgeInsets.all(AdminTheme.spacingLg),
    decoration: AdminTheme.cardDecoration,
    child: Column(
      children: [
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search by tracking ID or description',
            filled: true,
            fillColor: AdminTheme.surfaceAlt,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: AdminTheme.spacingMd),
        Wrap(
          spacing: AdminTheme.spacingSm,
          runSpacing: AdminTheme.spacingSm,
          children: [
            _filterChip('All', 'all'),
            _filterChip('Pending', 'pending'),
            _filterChip('In Review', 'in-review'),
            FilterChip(
              label: const Text('Flagged Only'),
              selected: _flaggedOnly,
              onSelected: (s) => setState(() => _flaggedOnly = s),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _filterChip(String label, String value) => ChoiceChip(
    label: Text(label),
    selected: _statusFilter == value,
    onSelected: (_) => setState(() => _statusFilter = value),
    selectedColor: AdminTheme.primaryRedLight,
    labelStyle: TextStyle(
      color: _statusFilter == value ? AdminTheme.primaryRed : Colors.black87,
      fontWeight: _statusFilter == value ? FontWeight.w700 : FontWeight.w500,
    ),
  );

  Widget _buildInfoCards({
    required int total,
    required int pending,
    required int inReview,
    required int flagged,
    required int resolved,
    required int closed,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 1280;
        final cardWidth = isCompact
            ? (constraints.maxWidth - AdminTheme.spacingLg) / 2
            : AdminTheme.statCardWidth;
        return Column(
          children: [
            Wrap(
              spacing: AdminTheme.spacingLg,
              runSpacing: AdminTheme.spacingLg,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'TOTAL',
                    total,
                    Icons.analytics,
                    color: AdminTheme.primaryRed,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'PENDING',
                    pending,
                    Icons.pending_actions_outlined,
                    color: AdminTheme.statusPending,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'IN REVIEW',
                    inReview,
                    Icons.manage_search_rounded,
                    color: AdminTheme.statusInReview,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'FLAGGED',
                    flagged,
                    Icons.warning_amber_rounded,
                    color: Colors.orange,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'RESOLVED',
                    resolved,
                    Icons.verified_user,
                    color: AdminTheme.statusResolved,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _infoCard(
                    'CLOSED',
                    closed,
                    Icons.lock_outline,
                    color: AdminTheme.statusClosed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AdminTheme.spacingLg),
            _buildChartContainer(
              isCompact,
              pending,
              inReview,
              resolved,
              closed,
            ),
          ],
        );
      },
    );
  }

  Widget _buildChartContainer(
    bool isCompact,
    int pending,
    int inReview,
    int resolved,
    int closed,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AdminTheme.spacingLg),
      decoration: AdminTheme.cardDecoration,
      child: isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Case Distribution',
                  style: AdminTheme.labelLg.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AdminTheme.spacingMd),
                SizedBox(
                  height: 180,
                  child: _buildDonutChart(
                    pending: pending,
                    inReview: inReview,
                    resolved: resolved,
                    closed: closed,
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Text(
                  'Case Distribution',
                  style: AdminTheme.labelLg.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 220,
                  height: 140,
                  child: _buildDonutChart(
                    pending: pending,
                    inReview: inReview,
                    resolved: resolved,
                    closed: closed,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDonutChart({
    required int pending,
    required int inReview,
    required int resolved,
    required int closed,
  }) {
    final sections = [
      (pending.toDouble(), const Color(0xFFE65100), 'Pending'),
      (inReview.toDouble(), const Color(0xFF1565C0), 'In Review'),
      (resolved.toDouble(), const Color(0xFF2E7D32), 'Resolved'),
      (closed.toDouble(), const Color(0xFF546E7A), 'Closed'),
    ];
    final nonZero = sections.where((s) => s.$1 > 0).toList();
    if (nonZero.isEmpty)
      return const Center(
        child: Text(
          'No chart data',
          style: TextStyle(color: Colors.black45, fontSize: 12),
        ),
      );
    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 26,
              sections: nonZero
                  .map(
                    (s) => PieChartSectionData(
                      value: s.$1,
                      color: s.$2,
                      radius: 24,
                      title: '',
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: nonZero
              .map(
                (s) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: s.$2,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${s.$3} (${s.$1.toInt()})',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _infoCard(
    String label,
    int value,
    IconData icon, {
    required Color color,
  }) {
    return SizedBox(
      width: AdminTheme.statCardWidth,
      child: Container(
        padding: const EdgeInsets.all(AdminTheme.spacingLg),
        decoration: AdminTheme.cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: AdminTheme.iconSizeLg),
            const SizedBox(height: AdminTheme.spacingMd),
            Text(label, style: AdminTheme.labelMd),
            const SizedBox(height: AdminTheme.spacingSm),
            _AnimatedCounter(
              value: value,
              style: AdminTheme.headingLg.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWarningBanner(int count) => Container(
    margin: const EdgeInsets.only(bottom: AdminTheme.spacingSm),
    padding: const EdgeInsets.all(AdminTheme.spacingMd),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF7ED),
      borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
      border: Border.all(color: Colors.orange.withOpacity(0.2)),
    ),
    child: Row(
      children: [
        const Icon(Icons.auto_awesome, color: Colors.orange, size: 20),
        const SizedBox(width: AdminTheme.spacingMd),
        Text(
          'AI detected $count critical cases.',
          style: AdminTheme.labelLg.copyWith(
            fontWeight: FontWeight.w700,
            color: Colors.brown,
          ),
        ),
      ],
    ),
  );

  Widget _buildBulkActionBar(
    List<Map<String, dynamic>> reports,
    int selectedCount,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF0D1D1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$selectedCount selected',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => _bulkUpdateStatus(reports, 'IN REVIEW'),
            icon: const Icon(Icons.manage_search_rounded, size: 18),
            label: const Text('Mark as In Review'),
          ),
          OutlinedButton.icon(
            onPressed: () => _bulkUpdateStatus(reports, 'CLOSED'),
            icon: const Icon(Icons.lock_clock_rounded, size: 18),
            label: const Text('Mark as Closed'),
          ),
          TextButton(
            onPressed: _clearSelection,
            child: const Text('Clear selection'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String section) {
    final icon = section == 'review'
        ? Icons.rule_folder_outlined
        : section == 'closed'
        ? Icons.task_alt_rounded
        : Icons.inbox_rounded;
    return Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [const Color(0xFFFFF2F2), Colors.grey.shade100],
            ),
          ),
          child: Icon(icon, color: const Color(0xFFB23A3A), size: 42),
        ),
        const SizedBox(height: 12),
        const Text(
          'All clear!',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: Color(0xFF374151),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'No cases found in this section.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.grey.shade500,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _fetchReports,
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: const Text('Refresh'),
        ),
      ],
    );
  }

  String _formatRelativeTime(String? iso) {
    final p = DateTime.tryParse(iso ?? '');
    if (p == null) return 'now';
    final d = DateTime.now().difference(p);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${p.day}/${p.month}/${p.year}';
  }

  Widget _buildStatusChip(
    String? raw, {
    ReportStatusBadgeStyle? overrideStyle,
  }) {
    final style = overrideStyle ?? resolveReportStatusBadgeStyle(raw);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: style.backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        style.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: style.textColor,
        ),
      ),
    );
  }

  Widget _buildSidebar(bool isDrawer) => Container(
    width: 260,
    color: AdminTheme.surface,
    child: Column(
      children: [
        const SizedBox(height: AdminTheme.spacing2xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingMd),
          child: Image.asset(
            'assets/images/classcare_logo.png',
            height: 70,
            width: 70,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const Icon(
                Icons.shield_rounded,
                color: AdminTheme.primaryRed,
                size: AdminTheme.iconSizeLg,
              );
            },
          ),
        ),
        const SizedBox(height: AdminTheme.spacingXl),
        _sidebarItem(
          Icons.grid_view_rounded,
          'Dashboard',
          false,
          () => Navigator.pushReplacementNamed(context, '/dashboard'),
        ),
        _sidebarItem(Icons.mail_outline_rounded, 'New Reports', true, () {}),
        const Spacer(),
        _buildSidebarFooter(),
      ],
    ),
  );

  Widget _sidebarItem(
    IconData icon,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AdminTheme.spacingMd,
        vertical: 4,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        child: Container(
          decoration: BoxDecoration(
            color: active ? AdminTheme.primaryRedLight : null,
            borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 42,
                color: active ? AdminTheme.primaryRed : Colors.transparent,
              ),
              const SizedBox(width: AdminTheme.spacingMd),
              Icon(
                icon,
                color: active ? AdminTheme.primaryRed : Colors.black54,
                size: AdminTheme.iconSizeMd,
              ),
              const SizedBox(width: AdminTheme.spacingMd),
              Text(
                label,
                style: TextStyle(
                  color: active ? AdminTheme.primaryRed : Colors.black87,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarFooter() {
    return Container(
      padding: const EdgeInsets.all(AdminTheme.spacingMd),
      margin: const EdgeInsets.all(AdminTheme.spacingMd),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        border: Border.all(color: AdminTheme.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_circle,
                size: 24,
                color: AdminTheme.primaryRed,
              ),
              const SizedBox(width: AdminTheme.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Signed in as', style: AdminTheme.labelSm),
                    Text(
                      _adminEmail,
                      style: AdminTheme.labelMd.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AdminTheme.spacingMd),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Logout'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminTheme.primaryRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  vertical: AdminTheme.spacingSm,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedCounter extends StatelessWidget {
  const _AnimatedCounter({required this.value, required this.style});
  final int value;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      builder: (context, v, _) => Text(v.round().toString(), style: style),
    );
  }
}
