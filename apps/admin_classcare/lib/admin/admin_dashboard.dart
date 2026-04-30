import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:admin_classcare/admin/report_detail_modal.dart';
import 'package:admin_classcare/theme/admin_theme.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with SingleTickerProviderStateMixin {
  final SupabaseClient supabase = Supabase.instance.client;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late AnimationController _controller;
  late Animation<double> _opacityAnimation;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  late final String _adminEmail;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 800));
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    _controller.forward();
    
    _adminEmail = supabase.auth.currentUser?.email?.trim().isNotEmpty == true
        ? supabase.auth.currentUser!.email!.trim()
        : 'admin@classcare.com';
    
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    await supabase.auth.signOut();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  Future<Map<String, int>> _fetchStats() async {
    try {
      final response = await supabase
          .from('reports')
          .select('status, is_flagged, ai_summary, created_at');
      final List data = response as List;

      final total = data.length;
      final resolved = data.where((item) {
        final s = item['status']?.toString().toUpperCase() ?? '';
        return s == 'SUCCESS' || s == 'RESOLVED';
      }).length;
      final closed = data.where((item) {
        final s = item['status']?.toString().toUpperCase() ?? '';
        return s == 'CLOSED';
      }).length;
      final flaggedOpen = data.where((item) {
        final s = item['status']?.toString().toUpperCase() ?? '';
        final closed = s == 'SUCCESS' || s == 'CLOSED' || s == 'RESOLVED';
        return item['is_flagged'] == true && !closed;
      }).length;
      final autoClosedByAi = data.where((item) {
        final s = item['status']?.toString().toUpperCase() ?? '';
        final summary = item['ai_summary']?.toString() ?? '';
        return s == 'CLOSED' && summary.contains('ปิดอัตโนมัติ:');
      }).length;

      return {
        'total': total,
        'resolved': resolved,
        'closed': closed,
        'flagged_open': flaggedOpen,
        'auto_closed': autoClosedByAi,
      };
    } catch (e) {
      return {
        'total': 0,
        'resolved': 0,
        'closed': 0,
        'flagged_open': 0,
        'auto_closed': 0,
      };
    }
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

  @override
  Widget build(BuildContext context) {
    final bool isMobile = MediaQuery.of(context).size.width < 1100;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AdminTheme.background,
      drawer: isMobile ? _buildSidebar(true) : null,
      body: FadeTransition(
        opacity: _opacityAnimation,
        child: Row(
          children: [
            if (!isMobile) _buildSidebar(false),
            Expanded(
              child: Column(
                children: [
                  _buildTopBar(isMobile),
                  Expanded(
                    child: FutureBuilder<Map<String, int>>(
                      future: _fetchStats(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Unable to load dashboard stats: ${snapshot.error}',
                                style: const TextStyle(color: Colors.redAccent),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          );
                        }

                        final stats = snapshot.data ??
                            {
                              'total': 0,
                              'resolved': 0,
                              'closed': 0,
                              'flagged_open': 0,
                              'auto_closed': 0,
                            };
                        return StreamBuilder<List<Map<String, dynamic>>>(
                          stream: supabase
                              .from('reports')
                              .stream(primaryKey: ['id']).order('created_at',
                                  ascending: false),
                          builder: (context, reportSnapshot) {
                            if (reportSnapshot.hasError) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    'Unable to load case history: ${reportSnapshot.error}',
                                    style: const TextStyle(color: Colors.redAccent),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              );
                            }

                            if (!reportSnapshot.hasData) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }

                            final resolvedReports = reportSnapshot.data!.where((r) {
                              final s = r['status']?.toString().toUpperCase() ?? '';
                              return s == 'SUCCESS' || s == 'RESOLVED';
                            }).toList();

                            final closedReports = reportSnapshot.data!.where((r) {
                              final s = r['status']?.toString().toUpperCase() ?? '';
                              return s == 'CLOSED';
                            }).toList();

                            final autoClosedReports = closedReports.where((r) {
                              final summary = r['ai_summary']?.toString() ?? '';
                              return summary.contains('ปิดอัตโนมัติ:');
                            }).toList();

                            final manualClosedReports = closedReports.where((r) {
                              final summary = r['ai_summary']?.toString() ?? '';
                              return !summary.contains('ปิดอัตโนมัติ:');
                            }).toList();

                            return SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildStatCards(stats),
                                  const SizedBox(height: 30),
                                  const Text("Completed Cases Overview",
                                      style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 15),
                                  if (resolvedReports.isEmpty &&
                                      manualClosedReports.isEmpty &&
                                      autoClosedReports.isEmpty)
                                    const Center(
                                        child: Padding(
                                            padding: EdgeInsets.all(50),
                                            child: Text("No records found.")))
                                  else ...[
                                    _buildHistorySection(
                                      title: 'Resolved (แก้ไขแล้ว)',
                                      color: Colors.green,
                                      icon: Icons.verified_user,
                                      reports: resolvedReports,
                                    ),
                                    const SizedBox(height: 18),
                                    _buildHistorySection(
                                      title: 'Closed (ปิดแล้ว)',
                                      color: const Color(0xFF546E7A),
                                      icon: Icons.lock_outline,
                                      reports: manualClosedReports,
                                    ),
                                    const SizedBox(height: 18),
                                    _buildHistorySection(
                                      title: 'Auto Closed by AI',
                                      color: const Color(0xFF8B2626),
                                      icon: Icons.lock_clock_rounded,
                                      reports: autoClosedReports,
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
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

  Widget _buildTopBar(bool isMobile) {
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
            'Dashboard',
            style: AdminTheme.labelLg.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingMd, vertical: AdminTheme.spacingSm),
            decoration: BoxDecoration(
              color: AdminTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
            ),
            child: Text(
              dateText,
              style: AdminTheme.labelMd.copyWith(
                fontWeight: FontWeight.w600,
              ),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AdminTheme.radiusMd)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingMd, vertical: AdminTheme.spacingSm),
        decoration: BoxDecoration(
          color: AdminTheme.surfaceAlt,
          borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        ),
        child: Row(
          children: [
            const Icon(Icons.account_circle, size: 20, color: AdminTheme.primaryRed),
            const SizedBox(width: AdminTheme.spacingSm),
            Text(
              _adminEmail.split('@')[0],
              style: AdminTheme.labelMd.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

    Widget _buildStatCards(Map<String, int> stats) => Wrap(
      spacing: AdminTheme.spacingLg,
      runSpacing: AdminTheme.spacingLg,
      children: [
        _statCard("Total Registered", (stats['total'] ?? 0).toString(),
          AdminTheme.primaryRed, Icons.analytics),
        _statCard("Resolved", (stats['resolved'] ?? 0).toString(),
          AdminTheme.statusResolved, Icons.verified_user),
        _statCard("Closed", (stats['closed'] ?? 0).toString(),
          AdminTheme.statusClosed, Icons.lock_outline),
        _statCard("Flagged Open", (stats['flagged_open'] ?? 0).toString(),
          Colors.orange, Icons.warning_amber_rounded),
        _statCard("Auto Closed by AI", (stats['auto_closed'] ?? 0).toString(),
          AdminTheme.primaryRedDark, Icons.lock_clock_rounded),
      ],
      );

  Widget _statCard(String label, String value, Color color, IconData icon) =>
      SizedBox(
        width: AdminTheme.statCardWidth,
        child: Container(
          padding: const EdgeInsets.all(AdminTheme.spacingLg),
          decoration: AdminTheme.cardDecoration,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: AdminTheme.iconSizeLg),
            const SizedBox(height: AdminTheme.spacingMd),
            Text(label, style: AdminTheme.labelMd),
            const SizedBox(height: AdminTheme.spacingSm),
            Text(value, style: AdminTheme.headingLg.copyWith(color: color)),
          ]),
        ),
      );

  Widget _buildHistorySection({
    required String title,
    required Color color,
    required IconData icon,
    required List<Map<String, dynamic>> reports,
  }) => Container(
        padding: const EdgeInsets.all(AdminTheme.spacingMd),
        decoration: AdminTheme.cardDecoration,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingMd, vertical: AdminTheme.spacingSm),
            child: Row(
              children: [
                Icon(icon, color: color, size: AdminTheme.iconSizeSm),
                const SizedBox(width: AdminTheme.spacingMd),
                Text(
                  '$title (${reports.length})',
                  style: AdminTheme.labelLg.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (reports.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AdminTheme.spacingMd),
              child: Text('No records in this section.', style: AdminTheme.bodySm),
            )
          else
            ...reports.map(
              (r) => ListTile(
                leading: Icon(icon, color: color, size: AdminTheme.iconSizeSm),
                title: Text(
                  r['tracking_id']?.toString() ?? 'N/A',
                  style: AdminTheme.labelLg.copyWith(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'หัวเรื่อง: ${_shortHeadline(r)}\nสถานะ: ${r['status'] ?? 'Unknown'}',
                  style: AdminTheme.bodySm,
                ),
                isThreeLine: true,
                onTap: () => showReportDetail(context, r),
              ),
            ),
        ]),
      );

  Widget _buildSidebar(bool isDrawer) => Container(
        width: 260,
        color: AdminTheme.surface,
        child: Column(children: [
          const SizedBox(height: AdminTheme.spacing2xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AdminTheme.spacingMd),
            child: Image.asset(
              'assets/images/classcare_logo.png',
              height: 70,
              width: 70,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return Icon(
                  Icons.shield_rounded,
                  color: AdminTheme.primaryRed,
                  size: AdminTheme.iconSizeLg,
                );
              },
            ),
          ),
          const SizedBox(height: AdminTheme.spacingXl),
          _sideItem(Icons.grid_view_rounded, "Dashboard", true, () {}),
          _sideItem(Icons.mail_outline_rounded, "New Reports", false,
              () => Navigator.pushReplacementNamed(context, '/new-reports')),
          const Spacer(),
          _buildSidebarFooter(),
        ]),
      );

  Widget _buildSidebarFooter() {
    return Container(
      padding: const EdgeInsets.all(AdminTheme.spacingMd),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        border: Border.all(color: AdminTheme.divider),
      ),
      margin: const EdgeInsets.all(AdminTheme.spacingMd),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_circle, size: 24, color: AdminTheme.primaryRed),
              const SizedBox(width: AdminTheme.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Signed in as',
                      style: AdminTheme.labelSm,
                    ),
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
                padding: const EdgeInsets.symmetric(vertical: AdminTheme.spacingSm),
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

  Widget _sideItem(
          IconData icon, String label, bool active, VoidCallback onTap) =>
      ListTile(
        leading:
            Icon(icon, color: active ? AdminTheme.primaryRed : AdminTheme.textSecondary),
        title: Text(label,
            style: TextStyle(
                color: active ? AdminTheme.primaryRed : AdminTheme.textPrimary,
                fontWeight: active ? FontWeight.w600 : FontWeight.normal)),
        onTap: onTap,
      );
}