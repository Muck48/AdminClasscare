import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:admin_classcare/services/ai_service.dart';
import 'package:admin_classcare/theme/admin_theme.dart';

String urgencyLevelLabel(double score) {
  return AdminTheme.getUrgencyLabel(score);
}

Color urgencyLevelColor(double score) {
  return AdminTheme.getUrgencyColor(score);
}

void showReportDetail(BuildContext context, Map<String, dynamic> report) {
  final isMobile = MediaQuery.of(context).size.width < 1000;
  if (isMobile) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ReportDetailModal(report: report, isMobile: true),
    );
  } else {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, anim1, anim2) =>
          ReportDetailModal(report: report, isMobile: false),
      transitionBuilder: (context, anim1, anim2, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: anim1, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: anim1, child: child),
        );
      },
    );
  }
}

class ReportDetailModal extends StatefulWidget {
  final Map<String, dynamic> report;
  final bool isMobile;
  const ReportDetailModal({
    super.key,
    required this.report,
    required this.isMobile,
  });

  @override
  State<ReportDetailModal> createState() => _ReportDetailModalState();
}

class _ReportDetailModalState extends State<ReportDetailModal> {
  late String _selectedStatus;
  late double _selectedUrgencyScore;
  bool _isSaving = false;
  bool _isSaved = false;
  bool _isAnalyzing = false;
  bool _hasTriggeredAutoAnalyze = false;
  final supabase = Supabase.instance.client;

  // Comment state
  late TextEditingController _commentController;
  String _selectedReason = 'Other';
  List<Map<String, dynamic>> _comments = [];
  int? _editingCommentIndex;
  Timer? _newCommentBadgeTimer;

  // AI Recommendations state
  bool _isLoadingRecommendations = false;
  String? _aiRecommendations;

  /// Normalize DB status (PENDING/SUBMITTED/uppercase) → chip label
  String _normalizeStatus(dynamic rawStatus) {
    final s = (rawStatus ?? '').toString().toUpperCase().trim();
    if (s == 'PENDING' || s == 'SUBMITTED' || s == '') return 'Submitted';
    if (s == 'IN REVIEW' || s == 'INREVIEW') return 'In Review';
    if (s == 'RESOLVED' || s == 'SUCCESS' || s == 'DONE') return 'Resolved';
    if (s == 'CLOSED') return 'Closed';
    return 'Submitted';
  }

  /// Map chip label → DB value
  String _statusToDb(String label) {
    switch (label) {
      case 'In Review':
        return 'IN REVIEW';
      case 'Resolved':
        return 'RESOLVED';
      case 'Closed':
        return 'CLOSED';
      default:
        return 'PENDING';
    }
  }

  bool _isCompleted(String label) => label == 'Resolved' || label == 'Closed';

  bool _isMissingAdminCommentsColumnError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('admin_comments') &&
        (msg.contains('pgrst204') ||
            msg.contains('42703') ||
            msg.contains('column') ||
            msg.contains('could not find'));
  }

  String _reportIdColumn() {
    if (widget.report['id'] != null) return 'id';
    if (widget.report['ID'] != null) return 'ID';
    if (widget.report.containsKey('id')) return 'id';
    return 'ID';
  }

  List<String> _resolveReportImageUrls() {
    final raw = widget.report['image_url'];
    if (raw == null) return [];

    List<String> urlList = [];

    // ถ้าเป็น List โดยตรง (Supabase client แปลงมาให้แล้ว)
    if (raw is List) {
      urlList = raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } else {
      final str = raw.toString().trim();
      if (str.isEmpty) return [];

      if (str.startsWith('{') && str.endsWith('}')) {
        // Postgres array format: {"url1","url2"}
        final inner = str.substring(1, str.length - 1);
        urlList = inner
            .split(',')
            .map((e) => e.trim().replaceAll('"', ''))
            .where((e) => e.isNotEmpty)
            .toList();
      } else if (str.startsWith('[') && str.endsWith(']')) {
        // JSON array format: ["url1","url2"]
        try {
          final decoded = jsonDecode(str) as List;
          urlList = decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
        } catch (_) {
          urlList = [str];
        }
      } else {
        // Single URL
        urlList = [str];
      }
    }

    // Resolve path → public URL ถ้าจำเป็น
    return urlList.map((url) {
      if (url.startsWith('http://') || url.startsWith('https://')) return url;
      final path = url.startsWith('/') ? url.substring(1) : url;
      return supabase.storage.from('report-images').getPublicUrl(path);
    }).toList();
  }

  String? _extractCloseReasonFromSummary(String? aiSummary) {
    if (aiSummary == null || aiSummary.isEmpty) return null;
    final marker = 'ปิดอัตโนมัติ:';
    final markerIndex = aiSummary.indexOf(marker);
    if (markerIndex < 0) return null;
    return aiSummary.substring(markerIndex).trim();
  }

  String? _currentCloseReason() {
    final explicitReason = widget.report['close_reason']?.toString().trim();
    if (explicitReason != null && explicitReason.isNotEmpty)
      return explicitReason;
    return _extractCloseReasonFromSummary(
      widget.report['ai_summary']?.toString(),
    );
  }

  bool _isAutoClosedByAi() {
    final status =
        widget.report['status']?.toString().toUpperCase().trim() ?? '';
    return status == 'CLOSED' && _currentCloseReason() != null;
  }

  String _displayLocation() {
    final location = widget.report['location']?.toString().trim();
    if (location != null && location.isNotEmpty) return location;
    return 'Not specified';
  }

  String _urgencyLabel(double score) {
    return urgencyLevelLabel(score);
  }

  Color _urgencyColor(double score) {
    return urgencyLevelColor(score);
  }

  ({double lat, double lng})? _extractLatLngFromLocation() {
    final source = widget.report['location']?.toString().trim() ?? '';
    if (source.isEmpty) return null;

    ({double lat, double lng})? parseAndValidate(String latStr, String lngStr) {
      final lat = double.tryParse(latStr);
      final lng = double.tryParse(lngStr);
      if (lat == null || lng == null) return null;
      if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
      return (lat: lat, lng: lng);
    }

    final labeled = RegExp(
      r'lat\s*[:=]?\s*(-?\d+(?:\.\d+)?)\s*[,;/\s]+\s*lng\s*[:=]?\s*(-?\d+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(source);
    if (labeled != null) {
      final parsed = parseAndValidate(labeled.group(1)!, labeled.group(2)!);
      if (parsed != null) return parsed;
    }

    final googleAt = RegExp(
      r'@(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch(source);
    if (googleAt != null) {
      final parsed = parseAndValidate(googleAt.group(1)!, googleAt.group(2)!);
      if (parsed != null) return parsed;
    }

    final queryPair = RegExp(
      r'[?&](?:q|query|ll)=(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(source);
    if (queryPair != null) {
      final parsed = parseAndValidate(queryPair.group(1)!, queryPair.group(2)!);
      if (parsed != null) return parsed;
    }

    final plainPair = RegExp(
      r'(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch(source);
    if (plainPair != null) {
      final parsed = parseAndValidate(plainPair.group(1)!, plainPair.group(2)!);
      if (parsed != null) return parsed;
    }

    return null;
  }

  @override
  void initState() {
    super.initState();
    _selectedStatus = _normalizeStatus(widget.report['status']);
    _selectedUrgencyScore =
        double.tryParse(widget.report['urgency_score']?.toString() ?? '0') ??
        0.0;
    _commentController = TextEditingController();
    _loadComments();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoAnalyzeIfNeeded();
    });
  }

  void _loadComments() {
    final raw = widget.report['admin_comments']?.toString().trim() ?? '[]';
    try {
      final jsonStr = raw.replaceAll("'", '"');
      final decoded = jsonDecode(jsonStr) as List;
      _comments = decoded.cast<Map<String, dynamic>>();
    } catch (_) {
      _comments = [];
    }
    _scheduleNewCommentRefresh();
  }

  bool _isCommentNew(Map<String, dynamic> comment) {
    final timestampRaw = comment['timestamp']?.toString();
    if (timestampRaw == null || timestampRaw.isEmpty) return true;

    final createdAt = DateTime.tryParse(timestampRaw);
    if (createdAt == null) return true;

    final age = DateTime.now().difference(createdAt);
    return !age.isNegative && age <= const Duration(minutes: 3);
  }

  void _scheduleNewCommentRefresh() {
    _newCommentBadgeTimer?.cancel();

    Duration? nearestExpiry;
    final now = DateTime.now();

    for (final comment in _comments) {
      final timestampRaw = comment['timestamp']?.toString();
      if (timestampRaw == null || timestampRaw.isEmpty) continue;

      final createdAt = DateTime.tryParse(timestampRaw);
      if (createdAt == null) continue;

      final age = now.difference(createdAt);
      if (age.isNegative || age >= const Duration(minutes: 1)) continue;

      final remaining = const Duration(minutes: 1) - age;
      if (nearestExpiry == null || remaining < nearestExpiry) {
        nearestExpiry = remaining;
      }
    }

    if (nearestExpiry == null) nearestExpiry = const Duration(minutes: 3);

    _newCommentBadgeTimer = Timer(
      nearestExpiry + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        setState(() {});
        _scheduleNewCommentRefresh();
      },
    );
  }

  @override
  void dispose() {
    _newCommentBadgeTimer?.cancel();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _autoAnalyzeIfNeeded() async {
    if (!mounted || _hasTriggeredAutoAnalyze || _isAnalyzing) return;

    _hasTriggeredAutoAnalyze = true;
    await _reanalyzeWithAI(showSnackBar: false);
  }

  Future<void> _saveChanges() async {
    if (!mounted) return;

    final reportId = widget.report['id'] ?? widget.report['ID'];
    final reportIdColumn = _reportIdColumn();
    if (reportId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error: Report ID not found'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      var commentPersistSkipped = false;

      // Prepare update data
      final updateData = {
        'status': _statusToDb(_selectedStatus),
        'urgency_score': _selectedUrgencyScore,
      };

      // Handle comment: add/update/nothing
      if (_commentController.text.isNotEmpty) {
        if (_editingCommentIndex != null) {
          // Update existing comment
          _comments[_editingCommentIndex!] = {
            'timestamp':
                _comments[_editingCommentIndex!]['timestamp'] ??
                DateTime.now().toIso8601String(),
            'reason': _selectedReason,
            'text': _commentController.text,
          };
          _editingCommentIndex = null;
        } else if (_isCompleted(_selectedStatus)) {
          // Add new comment when closing
          _comments.add({
            'timestamp': DateTime.now().toIso8601String(),
            'reason': _selectedReason,
            'text': _commentController.text,
          });
        }
      }

      if (_comments.isNotEmpty) {
        updateData['admin_comments'] = jsonEncode(_comments);
      }

      // Save the human-readable status mapped back to DB value
      try {
        await supabase
            .from('reports')
            .update(updateData)
            .eq(reportIdColumn, reportId);
      } catch (e) {
        if (updateData.containsKey('admin_comments') &&
            _isMissingAdminCommentsColumnError(e)) {
          final fallbackData = Map<String, dynamic>.from(updateData)
            ..remove('admin_comments');

          await supabase
              .from('reports')
              .update(fallbackData)
              .eq(reportIdColumn, reportId);

          commentPersistSkipped = true;
        } else {
          rethrow;
        }
      }

      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _isSaved = true;
        _commentController.clear();
        _selectedReason = 'Other';
      });
      _scheduleNewCommentRefresh();

      if (commentPersistSkipped) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Status updated. Comment not saved because admin_comments column is missing in DB.',
            ),
            backgroundColor: Color(0xFFEF6C00),
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 1200));
      if (!mounted) return;

      // If Resolved or Closed → navigate to Dashboard
      // If In Review → just pop modal (stays on New Reports page)
      if (_isCompleted(_selectedStatus)) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        Navigator.pushReplacementNamed(context, '/dashboard');
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _reanalyzeWithAI({bool showSnackBar = true}) async {
    if (!mounted || _isAnalyzing) return;

    final reportId = widget.report['id'] ?? widget.report['ID'];
    final reportIdColumn = _reportIdColumn();
    if (reportId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error: Report ID not found'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final description = widget.report['description']?.toString().trim() ?? '';
    final location = widget.report['location']?.toString().trim() ?? '';
    final category = widget.report['category']?.toString().trim() ?? 'General';

    if (description.isEmpty) {
      if (showSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cannot analyze: report description is empty.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    setState(() => _isAnalyzing = true);
    final result = await AIService.reanalyzeReport(
      reportId: reportId,
      reportIdColumn: reportIdColumn,
      description: description,
      location: location,
      category: category,
      urgencyLevel: _selectedStatus.toLowerCase(),
      previousDecision: _selectedStatus,
      additionalContext: {
        'reason': _selectedReason,
        'comments_count': _comments.length,
        'flagged': widget.report['is_flagged'] ?? false,
        'current_score': _selectedUrgencyScore,
      },
    );

    if (!mounted) return;
    setState(() {
      _isAnalyzing = false;
      if (!result.isRejected) {
        _selectedUrgencyScore = result.urgencyScore;
        widget.report['urgency_score'] = result.urgencyScore;
        if (result.aiSummary != null && result.aiSummary!.isNotEmpty) {
          widget.report['ai_summary'] = result.aiSummary;
        }
        if (result.adminAction != null && result.adminAction!.isNotEmpty) {
          widget.report['admin_action'] = result.adminAction;
        }
        widget.report['is_flagged'] = result.isFlagged;
        if (result.closeReason != null &&
            result.closeReason!.trim().isNotEmpty) {
          widget.report['close_reason'] = result.closeReason;
        }
        if (result.decision.toUpperCase() == 'CLOSED') {
          _selectedStatus = 'Closed';
          widget.report['status'] = 'CLOSED';
        }
      }
    });

    if (result.isRejected || result.decision == 'ERROR') {
      if (showSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message ?? 'AI analysis failed.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (showSnackBar) {
      if (result.decision.toUpperCase() == 'CLOSED') {
        final reason = result.closeReason?.trim().isNotEmpty == true
            ? result.closeReason!.trim()
            : _extractCloseReasonFromSummary(result.aiSummary) ??
                  'เข้าข่ายสแปมหรือไม่มีข้อมูลที่เป็นประโยชน์';
        _showAutoCloseDialog(reason);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'AI updated urgency to ${result.urgencyScore.toStringAsFixed(1)} / 5.0',
            ),
            backgroundColor: const Color(0xFF2E7D32),
          ),
        );
      }
    }
  }

  Future<void> _showAutoCloseDialog(String reason) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Case Auto-Closed by AI'),
        content: Text(reason),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: widget.isMobile
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 40, horizontal: 100),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.isMobile
            ? const BorderRadius.vertical(top: Radius.circular(30))
            : BorderRadius.circular(25),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTrackingCard(),
                    const SizedBox(height: 25),
                    _buildInfoGrid(),
                    const SizedBox(height: 25),
                    _buildReportImageSection(),
                    const SizedBox(height: 20),
                    const Text(
                      'REPORT DESCRIPTION',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildDescriptionBox(),
                    if (widget.report['is_flagged'] == true)
                      _buildAIFlagBanner(),
                    const SizedBox(height: 20),
                    _buildAISummaryBox(),
                    if (_isAutoClosedByAi()) _buildAutoClosedReasonBox(),
                    const SizedBox(height: 20),
                    _buildAdminActionBox(),
                    const SizedBox(height: 30),
                    _buildQuickActionButtons(),
                    const SizedBox(height: 24),
                    const Text(
                      'UPDATE STATUS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildStatusHint(),
                    const SizedBox(height: 12),
                    _buildStatusSelector(),
                    const SizedBox(height: 24),
                    _buildUrgencySlider(),
                    const SizedBox(height: 30),
                    if (_isCompleted(_selectedStatus)) _buildCommentSection(),
                  ],
                ),
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(25),
      child: Row(
        children: [
          const Text(
            'Case Details',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const Spacer(),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackingCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tracking ID',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                Text(
                  widget.report['tracking_id']?.toString() ?? 'N/A',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          _statusBadge(_selectedStatus),
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    final textColor = AdminTheme.getStatusColor(status);
    final backgroundColor = _getStatusBackgroundColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AdminTheme.spacingMd,
        vertical: AdminTheme.spacingSm,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AdminTheme.radiusSm),
      ),
      child: Text(
        status,
        style: AdminTheme.labelMd.copyWith(
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _getStatusBackgroundColor(String status) {
    switch (status) {
      case 'Resolved':
        return const Color(0xFFE8F5E9);
      case 'Closed':
        return const Color(0xFFECEFF1);
      case 'In Review':
        return const Color(0xFFE3F2FD);
      default:
        return const Color(0xFFFFF3E0);
    }
  }

  Widget _buildInfoGrid() {
    final coords = _extractLatLngFromLocation();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _infoItem(
                'Category',
                widget.report['category']?.toString() ?? 'General',
              ),
            ),
            const SizedBox(width: AdminTheme.spacing2xl),
            Expanded(child: _buildUrgencyScoreWidget()),
          ],
        ),
        const SizedBox(height: AdminTheme.spacingLg),
        _infoItem('Location', _displayLocation()),
        if (coords != null) ...[
          const SizedBox(height: AdminTheme.spacingMd),
          _buildLocationMapPreview(coords.lat, coords.lng),
        ],
      ],
    );
  }

  Widget _buildUrgencyScoreWidget() {
    final score = _selectedUrgencyScore;
    final color = AdminTheme.getUrgencyColor(score);
    final bgColor = AdminTheme.getUrgencyBackgroundColor(score);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Urgency Score', style: AdminTheme.labelMd),
        const SizedBox(height: AdminTheme.spacingSm),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AdminTheme.radiusSm),
                child: LinearProgressIndicator(
                  value: score / 5.0,
                  minHeight: AdminTheme.progressBarHeightSmall,
                  backgroundColor: bgColor,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
            const SizedBox(width: AdminTheme.spacingMd),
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
                textAlign: TextAlign.center,
                style: AdminTheme.labelSm.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLocationMapPreview(double lat, double lng) {
    final center = LatLng(lat, lng);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: const Color(0xFFF8F9FA),
            child: Text(
              'Map Preview (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
          ),
          SizedBox(
            height: 200,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: center,
                initialZoom: 16,
                minZoom: 4,
                maxZoom: 19,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'admin_classcare',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: center,
                      width: 44,
                      height: 44,
                      child: const Icon(
                        Icons.location_on_rounded,
                        size: 40,
                        color: Color(0xFFB23A3A),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: Colors.grey.shade50,
            child: const Text(
              'Map data: OpenStreetMap',
              style: TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoItem(String label, String value, {bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AdminTheme.labelMd),
        const SizedBox(height: AdminTheme.spacingSm),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: isHighlight ? AdminTheme.primaryRed : AdminTheme.textPrimary,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildAISummaryBox() {
    final aiSummary = widget.report['ai_summary']?.toString() ?? '';
    if (aiSummary.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.auto_awesome,
              size: 14,
              color: AdminTheme.statusFlagged,
            ),
            const SizedBox(width: AdminTheme.spacingSm),
            Text(
              'AI SUMMARY',
              style: AdminTheme.labelMd.copyWith(
                color: AdminTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: AdminTheme.spacingMd),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AdminTheme.spacingLg),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF9E6),
            borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
            border: Border.all(color: const Color(0xFFE4BC64).withOpacity(0.5)),
          ),
          child: Text(
            aiSummary,
            style: AdminTheme.bodyMd.copyWith(
              fontStyle: FontStyle.italic,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: AdminTheme.spacing2xl),
      ],
    );
  }

  Widget _buildAdminActionBox() {
    final guidance = widget.report['admin_action']?.toString().trim() ?? '';
    if (guidance.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.rule_rounded,
              size: 14,
              color: AdminTheme.primaryRed,
            ),
            const SizedBox(width: AdminTheme.spacingSm),
            Text(
              'แนวทางปฏิบัติสำหรับผู้ดูแลระบบ',
              style: AdminTheme.labelMd.copyWith(
                color: AdminTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: AdminTheme.spacingMd),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AdminTheme.spacingLg),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3E8),
            borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
            border: Border.all(color: const Color(0xFFE3A36A).withOpacity(0.45)),
          ),
          child: Text(
            guidance,
            style: AdminTheme.bodyMd.copyWith(height: 1.5),
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AdminTheme.spacingLg),
      decoration: BoxDecoration(
        color: AdminTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(AdminTheme.radiusLg),
        border: Border.all(color: AdminTheme.divider),
      ),
      child: Text(
        widget.report['description']?.toString() ?? 'No details provided.',
        style: AdminTheme.bodyMd.copyWith(height: 1.6),
      ),
    );
  }

  Widget _buildQuickActionButtons() {
    final actions =
        <({String label, String status, Color color, IconData icon})>[
          (
            label: 'In Review',
            status: 'In Review',
            color: Colors.amber,
            icon: Icons.manage_search_rounded,
          ),
          (
            label: 'Resolved',
            status: 'Resolved',
            color: Colors.green,
            icon: Icons.verified_rounded,
          ),
          (
            label: 'Closed',
            status: 'Closed',
            color: AdminTheme.primaryRedDark,
            icon: Icons.lock_clock_rounded,
          ),
        ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'QUICK ACTIONS',
          style: AdminTheme.labelMd.copyWith(
            color: AdminTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AdminTheme.spacingMd),
        Wrap(
          spacing: AdminTheme.spacingMd,
          runSpacing: AdminTheme.spacingMd,
          children: [
            ...actions.map((action) {
              final isSelected = _selectedStatus == action.status;
              return OutlinedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () {
                        setState(() => _selectedStatus = action.status);
                        _saveChanges();
                      },
                icon: Icon(action.icon, size: 18),
                label: Text(action.label, style: AdminTheme.bodyMd),
                style: OutlinedButton.styleFrom(
                  foregroundColor: action.color,
                  side: BorderSide(
                    color: isSelected ? action.color : AdminTheme.divider,
                  ),
                  backgroundColor: isSelected
                      ? action.color.withValues(alpha: 0.08)
                      : AdminTheme.surface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AdminTheme.spacingMd,
                    vertical: AdminTheme.spacingMd,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
                  ),
                ),
              );
            }),
            ElevatedButton.icon(
              onPressed: _isAnalyzing
                  ? null
                  : () => _reanalyzeWithAI(showSnackBar: true),
              icon: _isAnalyzing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text(
                'Re-analyze AI',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminTheme.primaryRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: AdminTheme.spacingLg,
                  vertical: AdminTheme.spacingMd,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReportImageSection() {
    final imageUrls = _resolveReportImageUrls();
    if (imageUrls.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'REPORT IMAGES',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.0,
          ),
          itemCount: imageUrls.length,
          itemBuilder: (context, index) {
            return _buildImageCard(imageUrls[index]);
          },
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildImageCard(String imageUrl) {
    return GestureDetector(
      onTap: () => _openFullscreenImage(imageUrl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: Colors.grey.shade100,
          child: Image.network(
            imageUrl,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const Center(child: CircularProgressIndicator());
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                alignment: Alignment.center,
                color: Colors.grey.shade200,
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.image_not_supported, color: Colors.grey),
                    SizedBox(height: 8),
                    Text(
                      'Failed to load',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _openFullscreenImage(String imageUrl) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, __, ___) => _FullscreenImageViewer(imageUrl: imageUrl),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  Widget _buildAIFlagBanner() {
    return Container(
      margin: const EdgeInsets.only(top: 15),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: const Row(
        children: [
          Icon(Icons.report_problem_rounded, color: Colors.orange),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'High Priority Case Detected',
              style: TextStyle(color: Colors.brown, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoClosedReasonBox() {
    final closeReason = _currentCloseReason();
    if (closeReason == null || closeReason.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(
        top: AdminTheme.spacingMd,
        bottom: AdminTheme.spacingSm,
      ),
      width: double.infinity,
      padding: const EdgeInsets.all(AdminTheme.spacingMd),
      decoration: BoxDecoration(
        color: AdminTheme.primaryRedLight,
        borderRadius: BorderRadius.circular(AdminTheme.radiusMd),
        border: Border.all(color: AdminTheme.primaryRed.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.gpp_maybe_rounded,
            color: AdminTheme.primaryRed,
            size: 18,
          ),
          const SizedBox(width: AdminTheme.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-Close Reason',
                  style: AdminTheme.labelMd.copyWith(
                    color: AdminTheme.primaryRedDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AdminTheme.spacingSm),
                Text(
                  closeReason,
                  style: AdminTheme.bodySm.copyWith(
                    color: AdminTheme.primaryRedDark.withOpacity(0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Small hint text explaining what each status transition does
  Widget _buildStatusHint() {
    String hint = '';
    Color hintColor = Colors.grey;
    if (_selectedStatus == 'In Review') {
      hint = '→ Case stays in New Reports for further review.';
      hintColor = Colors.amber.shade700;
    } else if (_selectedStatus == 'Resolved' || _selectedStatus == 'Closed') {
      hint = '→ Case will be moved to Dashboard history.';
      hintColor = Colors.green.shade700;
    }
    if (hint.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(Icons.info_outline, size: 13, color: hintColor),
        const SizedBox(width: 6),
        Text(
          hint,
          style: TextStyle(
            fontSize: 12,
            color: hintColor,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSelector() {
    final statuses = ['Submitted', 'In Review', 'Resolved', 'Closed'];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: statuses.map((status) {
        final isSelected = _selectedStatus == status;
        return AnimatedScale(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          scale: isSelected ? 1.06 : 1,
          child: ChoiceChip(
            label: Text(status),
            selected: isSelected,
            onSelected: (val) {
              if (val) setState(() => _selectedStatus = status);
            },
            selectedColor: const Color(0xFFFFEBEE),
            labelStyle: TextStyle(
              color: isSelected ? const Color(0xFFB23A3A) : Colors.black87,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isSelected
                    ? const Color(0xFFB23A3A)
                    : Colors.grey.shade300,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildUrgencySlider() {
    final label = _urgencyLabel(_selectedUrgencyScore);
    final color = _urgencyColor(_selectedUrgencyScore);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'URGENCY SCORE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$label (${_selectedUrgencyScore.toStringAsFixed(1)})',
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Slider(
            min: 0,
            max: 5,
            divisions: 10,
            activeColor: color,
            value: _selectedUrgencyScore.clamp(0, 5),
            onChanged: (value) {
              setState(() {
                _selectedUrgencyScore = value;
              });
            },
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Low',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
              Text(
                'Medium',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
              Text(
                'High',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
              Text(
                'Critical',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCommentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ADMIN COMMENTS',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 12),
        if (_comments.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _comments.asMap().entries.map((entry) {
                int idx = entry.key;
                Map<String, dynamic> comment = entry.value;
                final timestamp = comment['timestamp']?.toString() ?? '';
                final reason = comment['reason']?.toString() ?? 'Other';
                final text = comment['text']?.toString() ?? '';
                final dateStr = timestamp.isNotEmpty
                    ? DateTime.parse(timestamp).toString().split('.')[0]
                    : '';
                return Container(
                  margin: EdgeInsets.only(top: idx > 0 ? 10 : 0),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                reason,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFB23A3A),
                                ),
                              ),
                              if (_isCommentNew(comment)) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'ข้อความใหม่',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: Color(0xFF2E7D32),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(text, style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          GestureDetector(
                            onTap: () => _editComment(idx),
                            child: const Text(
                              'Edit',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.blue,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          GestureDetector(
                            onTap: () => _deleteComment(idx),
                            child: const Text(
                              'Delete',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.red,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'Add Comment',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['Spam', 'Resolved', 'Other'].map((reason) {
            final isSelected = _selectedReason == reason;
            return ChoiceChip(
              label: Text(reason),
              selected: isSelected,
              selectedColor: const Color(0xFFFFEBEE),
              onSelected: (_) => setState(() => _selectedReason = reason),
              side: BorderSide(
                color: isSelected
                    ? const Color(0xFFB23A3A)
                    : Colors.grey.shade300,
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? const Color(0xFFB23A3A) : Colors.black87,
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _commentController,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Write your comment here...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),
      ],
    );
  }

  void _editComment(int index) {
    final comment = _comments[index];
    _commentController.text = comment['text']?.toString() ?? '';
    _selectedReason = comment['reason']?.toString() ?? 'Other';
    _editingCommentIndex = index;

    setState(() {});

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Editing comment. Update and save.'),
        action: SnackBarAction(
          label: 'Cancel',
          onPressed: () {
            _commentController.clear();
            _selectedReason = 'Other';
            _editingCommentIndex = null;
            setState(() {});
          },
        ),
      ),
    );
  }

  void _deleteComment(int index) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Comment?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              setState(() => _comments.removeAt(index));
              _scheduleNewCommentRefresh();
              Navigator.pop(context);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Comment deleted.')));
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey.shade100)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          const SizedBox(width: 15),
          SizedBox(
            width: 160,
            height: 48,
            child: TweenAnimationBuilder<Color?>(
              duration: const Duration(milliseconds: 320),
              tween: ColorTween(
                begin: const Color(0xFFB23A3A),
                end: _isSaved ? Colors.green : const Color(0xFFB23A3A),
              ),
              builder: (context, color, _) {
                return ElevatedButton(
                  onPressed: (_isSaving || _isSaved) ? null : _saveChanges,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    disabledBackgroundColor: _isSaved
                        ? Colors.green
                        : Colors.grey,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, animation) {
                      return ScaleTransition(scale: animation, child: child);
                    },
                    child: _isSaved
                        ? const Row(
                            key: ValueKey('saved'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: Colors.white,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Saved!',
                                style: TextStyle(color: Colors.white),
                              ),
                            ],
                          )
                        : _isSaving
                        ? const SizedBox(
                            key: ValueKey('loading'),
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            key: ValueKey('idle'),
                            'Save Changes',
                            style: TextStyle(color: Colors.white),
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FullscreenImageViewer extends StatelessWidget {
  const _FullscreenImageViewer({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5.0,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Text(
                      'Unable to load image',
                      style: TextStyle(color: Colors.white70),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
