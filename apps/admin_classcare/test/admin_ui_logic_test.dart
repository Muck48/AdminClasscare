import 'package:admin_classcare/admin/new_reports.dart';
import 'package:admin_classcare/admin/report_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Report status badge mapping', () {
    test('maps pending/submitted to Pending badge', () {
      final pending = resolveReportStatusBadgeStyle('PENDING');
      final submitted = resolveReportStatusBadgeStyle('SUBMITTED');

      expect(pending.label, 'Pending');
      expect(submitted.label, 'Pending');
      expect(pending.textColor, const Color(0xFFE65100));
    });

    test('maps in review variants to In Review badge', () {
      final valueA = resolveReportStatusBadgeStyle('IN REVIEW');
      final valueB = resolveReportStatusBadgeStyle('INREVIEW');

      expect(valueA.label, 'In Review');
      expect(valueB.label, 'In Review');
      expect(valueA.backgroundColor, const Color(0xFFE3F2FD));
    });

    test('maps resolved and closed badges separately', () {
      final closed = resolveReportStatusBadgeStyle('CLOSED');
      final resolved = resolveReportStatusBadgeStyle('RESOLVED');

      expect(closed.label, 'Closed');
      expect(resolved.label, 'Resolved');
      expect(closed.textColor, const Color(0xFF546E7A));
      expect(resolved.textColor, const Color(0xFF2E7D32));
    });
  });

  group('Urgency score labeling', () {
    test('uses boundary thresholds correctly', () {
      expect(urgencyLevelLabel(1.20), 'Low');
      expect(urgencyLevelLabel(2.00), 'Medium');
      expect(urgencyLevelLabel(3.90), 'High');
      expect(urgencyLevelLabel(4.60), 'Critical');
    });

    test('maps urgency colors consistently', () {
      expect(urgencyLevelColor(1.00), const Color(0xFF2E7D32));
      expect(urgencyLevelColor(2.20), const Color(0xFFEF6C00));
      expect(urgencyLevelColor(3.50), const Color(0xFFD84315));
      expect(urgencyLevelColor(4.90), const Color(0xFFB71C1C));
    });
  });
}
