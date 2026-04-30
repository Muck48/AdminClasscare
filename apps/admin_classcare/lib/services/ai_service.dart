import 'package:supabase_flutter/supabase_flutter.dart';

class AIReanalysisResult {
  final String decision;
  final double urgencyScore;
  final bool isFlagged;
  final bool isRejected;
  final String? aiSummary;
  final String? adminAction;
  final String? closeReason;
  final String? message;

  const AIReanalysisResult({
    required this.decision,
    required this.urgencyScore,
    required this.isFlagged,
    required this.isRejected,
    this.aiSummary,
    this.adminAction,
    this.closeReason,
    this.message,
  });
}

class AIService {
  static final SupabaseClient _supabase = Supabase.instance.client;

  static const List<_SeverityRule> _severityRules = [
    _SeverityRule(
      scoreFloor: 4.25,
      keywords: [
        // เพศ/อนาจาร
        'อนาจาร',
        'ลามก',
        'ล่อแหลม',
        'เปลือย',
        'นู้ด',
        'คลิปโป๊',
        'รูปโป๊',
        'โชว์ของลับ',
        'แต๊ะอั๋ง',
        'ล่วงละเมิดทางเพศ',
        'คุกคามทางเพศ',
        'sexual harassment',
        'sexual assault',
        'rape',
        'porn',
        'pornography',
        'obscene',
        'indecent',
        'expose',
        'nudity',
      ],
    ),
    _SeverityRule(
      scoreFloor: 4.5,
      keywords: [
        // เด็ก/เยาวชน/การละเมิดรุนแรง
        'เด็ก',
        'เยาวชน',
        'minor',
        'underage',
        'child exploitation',
        'abuse',
        'assault',
        'stalking',
        'ละเมิดเด็ก',
        'อนาจารเด็ก',
        'ล่วงละเมิดเด็ก',
      ],
    ),
    _SeverityRule(
      scoreFloor: 4.75,
      keywords: [
        // ความรุนแรงทางกาย
        'ข่มขืน',
        'ข่มขืนกระทำชำเรา',
        'ทำร้ายร่างกาย',
        'ชกต่อย',
        'ตบตี',
        'ใช้กำลัง',
        'อาวุธ',
        'มีด',
        'ปืน',
        'ยิง',
        'แทง',
        'sexual assault',
        'rape',
        'forced',
        'coerce',
      ],
    ),
    _SeverityRule(
      scoreFloor: 4.25,
      keywords: [
        // ยาเสพติด/อาวุธ
        'ยาเสพติด',
        'เสพยา',
        'ค้ายา',
        'ขายยา',
        'กัญชา',
        'ไอซ์',
        'ยาบ้า',
        'เฮโรอีน',
        'โคเคน',
        'พกอาวุธ',
        'พกมีด',
        'พกปืน',
        'อาวุธปืน',
        'ระเบิด',
      ],
    ),
    _SeverityRule(
      scoreFloor: 3.75,
      keywords: [
        // การกลั่นแกล้ง/คุกคาม
        'กลั่นแกล้ง',
        'บูลลี่',
        'bully',
        'bullying',
        'คุกคาม',
        'ข่มขู่',
        'แอบถ่าย',
        'สะกดรอย',
        'harassment',
        'threat',
      ],
    ),
  ];

  static Future<AIReanalysisResult> reanalyzeReport({
    required dynamic reportId,
    String reportIdColumn = 'id',
    required String description,
    required String location,
    required String category,
    String? urgencyLevel = 'medium',
    String? previousDecision = 'PENDING',
    Map<String, dynamic>? additionalContext = const {},
  }) async {
    try {
      final severityHint = _buildSeverityHint(description: description, category: category, context: additionalContext);

      // ✅ เรียก Edge Function แทน keyword
      final response = await _supabase.functions.invoke(
        'moderate-report',
        body: {
          'description': description,
          'location': location,
          'category': category,
          'mode': 'reanalyze',
          'report_id': reportId,
          'report_id_column': reportIdColumn,
          'urgency_level': urgencyLevel,
          'previous_decision': previousDecision,
          'additional_context': additionalContext,
          'severity_hint': severityHint,
        },
      );

      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
        final modelScore = (data['urgency_score'] as num?)?.toDouble() ?? 1.0;
        final floorScore = severityHint['score_floor'] is num
          ? (severityHint['score_floor'] as num).toDouble()
          : 0.0;
        final urgencyScore = modelScore < floorScore ? floorScore : modelScore;
      final isFlagged = data['is_flagged'] as bool? ?? false;
        final aiSummary = data['ai_summary']?.toString() ?? '';
        final adminAction = (data['admin_action'] ?? data['admin_guidance'])
          ?.toString();
      final decision = data['decision']?.toString() ?? 'OK';
      final closeReason = data['close_reason']?.toString();

      if (decision == 'ERROR') {
        return AIReanalysisResult(
          decision: 'ERROR',
          urgencyScore: 0,
          isFlagged: false,
          isRejected: true,
          closeReason: closeReason,
          message: data['message']?.toString() ?? 'AI analysis failed.',
        );
      }

      return AIReanalysisResult(
        decision: decision,
        urgencyScore: urgencyScore,
        isFlagged: isFlagged,
        isRejected: false,
        aiSummary: aiSummary,
        adminAction: adminAction,
        closeReason: closeReason,
      );
    } catch (e) {
      return AIReanalysisResult(
        decision: 'ERROR',
        urgencyScore: 0,
        isFlagged: false,
        isRejected: true,
        message: e.toString(),
      );
    }
  }

  static Map<String, dynamic> _buildSeverityHint({
    required String description,
    required String category,
    required Map<String, dynamic>? context,
  }) {
    final haystack = [
      description,
      category,
      context?['reason']?.toString() ?? '',
    ].join(' ').toLowerCase();

    for (final rule in _severityRules) {
      if (rule.matches(haystack)) {
        return {
          'matched_keywords': rule.matchedKeywords(haystack),
          'score_floor': rule.scoreFloor,
          'severity_level': rule.severityLevel,
          'force_review': rule.scoreFloor >= 4.25,
        };
      }
    }

    return {
      'matched_keywords': <String>[],
      'score_floor': 0.0,
      'severity_level': 'normal',
      'force_review': false,
    };
  }
}

class _SeverityRule {
  final double scoreFloor;
  final List<String> keywords;

  const _SeverityRule({
    required this.scoreFloor,
    required this.keywords,
  });

  String get severityLevel {
    if (scoreFloor >= 4.75) return 'critical';
    if (scoreFloor >= 4.25) return 'high';
    return 'medium';
  }

  bool matches(String haystack) {
    return keywords.any((keyword) => haystack.contains(keyword.toLowerCase()));
  }

  List<String> matchedKeywords(String haystack) {
    return keywords.where((keyword) => haystack.contains(keyword.toLowerCase())).toList();
  }
}
