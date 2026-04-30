import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';

class ModerationResult {
  final String decision;
  final String? trackingId;
  final String? aiSummary;
  final bool isFlagged;
  final double urgencyScore;
  final String? message;

  const ModerationResult({
    required this.decision,
    this.trackingId,
    this.aiSummary,
    required this.isFlagged,
    required this.urgencyScore,
    this.message,
  });

  bool get isAccepted => decision == 'ACCEPT' || decision == 'FLAG';
  bool get isRejected => decision == 'REJECT';

  factory ModerationResult.fromJson(Map<String, dynamic> json) {
    return ModerationResult(
      decision: json['decision']?.toString() ?? 'ERROR',
      trackingId: json['tracking_id']?.toString(),
      aiSummary: json['ai_summary']?.toString(),
      isFlagged: json['is_flagged'] == true,
      urgencyScore:
          double.tryParse(json['urgency_score']?.toString() ?? '0.0') ?? 0.0,
      message: json['message']?.toString(),
    );
  }
}

class AIService {
  static dynamic _decodeResponseData(dynamic raw) {
    if (raw is String) {
      return json.decode(raw);
    }
    return raw;
  }

  static Future<ModerationResult> submitReport({
    required String description,
    required String location,
    required String category,
  }) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'moderate-report',
        body: {
          'description': description,
          'location': location,
          'category': category,
        },
      );

      if (response.status != 200) {
        throw Exception('Error from AI service: ${response.data}');
      }

      final data = _decodeResponseData(response.data);
      if (data == null || data['urgency_score'] == null) {
        throw Exception('Invalid response: Missing urgency score');
      }

      return ModerationResult.fromJson(data);
    } catch (e) {
      return ModerationResult(
        decision: 'ERROR',
        isFlagged: false,
        urgencyScore: 0.0,
        message: e.toString(),
      );
    }
  }

  static Future<ModerationResult> reanalyzeReport({
    required dynamic reportId,
    required String description,
    required String location,
    required String category,
  }) async {
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'moderate-report',
        body: {
          'mode': 'reanalyze',
          'report_id': reportId,
          'description': description,
          'location': location,
          'category': category,
        },
      );

      if (response.status != 200) {
        throw Exception('Error from AI service: ${response.data}');
      }

      final data = _decodeResponseData(response.data);
      if (data == null || data['urgency_score'] == null) {
        throw Exception('Invalid response: Missing urgency score');
      }

      return ModerationResult.fromJson(data);
    } catch (e) {
      return ModerationResult(
        decision: 'ERROR',
        isFlagged: false,
        urgencyScore: 0.0,
        message: e.toString(),
      );
    }
  }
}
