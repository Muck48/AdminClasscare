import 'package:flutter/material.dart';

/// Unified Design System for Admin ClassCare
class AdminTheme {
  // Primary Colors
  static const Color primaryRed = Color(0xFFB23A3A);
  static const Color primaryRedDark = Color(0xFF8B2626);
  static const Color primaryRedLight = Color(0xFFFFEBEE);

  // Status Colors
  static const Color statusResolved = Color(0xFF2E7D32);
  static const Color statusClosed = Color(0xFF546E7A);
  static const Color statusPending = Color(0xFFE65100);
  static const Color statusInReview = Color(0xFF1565C0);
  static const Color statusFlagged = Color(0xFFF57F17);

  // Urgency Levels
  static const Color urgencyLow = Color(0xFF2E7D32); // Green
  static const Color urgencyMedium = Color(0xFFEF6C00); // Orange
  static const Color urgencyHigh = Color(0xFFD84315); // Deep Orange
  static const Color urgencyCritical = Color(0xFFB71C1C); // Dark Red

  // Neutral Colors
  static const Color background = Color(0xFFF8F9FB);
  static const Color surface = Colors.white;
  static const Color surfaceAlt = Color(0xFFF5F5F5);
  static const Color divider = Color(0xFFEEEEEE);
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textTertiary = Color(0xFF9CA3AF);

  // Spacing
  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 12.0;
  static const double spacingLg = 16.0;
  static const double spacingXl = 20.0;
  static const double spacing2xl = 24.0;
  static const double spacing3xl = 32.0;

  // Border Radius
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 20.0;

  // Typography
  static const TextStyle headingXl = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.bold,
    color: textPrimary,
    height: 1.2,
  );

  static const TextStyle headingLg = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.bold,
    color: textPrimary,
    height: 1.25,
  );

  static const TextStyle headingMd = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.3,
  );

  static const TextStyle headingSm = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.35,
  );

  static const TextStyle bodyLg = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.normal,
    color: textPrimary,
    height: 1.4,
  );

  static const TextStyle bodyMd = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.normal,
    color: textPrimary,
    height: 1.45,
  );

  static const TextStyle bodySm = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.normal,
    color: textSecondary,
    height: 1.5,
  );

  static const TextStyle labelLg = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: textPrimary,
    height: 1.4,
  );

  static const TextStyle labelMd = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.4,
  );

  static const TextStyle labelSm = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: textTertiary,
    height: 1.35,
  );

  // Component Sizes
  static const double buttonHeightLg = 44.0;
  static const double buttonHeightMd = 36.0;
  static const double buttonHeightSm = 32.0;

  static const double iconSizeLg = 24.0;
  static const double iconSizeMd = 20.0;
  static const double iconSizeSm = 16.0;

  static const double progressBarHeight = 6.0;
    static const double progressBarHeightSmall = 3.0;
  static const double statCardWidth = 180.0;

  // Shadows
  static const BoxShadow shadowSm = BoxShadow(
    color: Color(0x0A000000),
    blurRadius: 2,
    offset: Offset(0, 1),
  );

  static const BoxShadow shadowMd = BoxShadow(
    color: Color(0x10000000),
    blurRadius: 4,
    offset: Offset(0, 2),
  );

  static const BoxShadow shadowLg = BoxShadow(
    color: Color(0x15000000),
    blurRadius: 8,
    offset: Offset(0, 4),
  );

  // Decoration
  static BoxDecoration cardDecoration = BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(radiusLg),
    boxShadow: [shadowSm],
  );

  static BoxDecoration cardDecorationWithBorder = BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(radiusLg),
    border: Border.all(color: divider),
    boxShadow: [shadowSm],
  );

  static BoxDecoration elevatedCardDecoration = BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(radiusLg),
    boxShadow: [shadowMd],
  );

  // Get status color and label
  static Color getStatusColor(String status) {
    final normalized = status.toUpperCase().trim();
    switch (normalized) {
      case 'RESOLVED':
      case 'SUCCESS':
        return statusResolved;
      case 'CLOSED':
        return statusClosed;
      case 'IN REVIEW':
      case 'INREVIEW':
        return statusInReview;
      default:
        return statusPending;
    }
  }

  // Get urgency color and level
  static Color getUrgencyColor(double score) {
    if (score <= 1.25) return urgencyLow;
    if (score <= 2.75) return urgencyMedium;
    if (score <= 4.00) return urgencyHigh;
    return urgencyCritical;
  }

  static String getUrgencyLabel(double score) {
    if (score <= 1.25) return 'Low';
    if (score <= 2.75) return 'Medium';
    if (score <= 4.00) return 'High';
    return 'Critical';
  }

  static Color getUrgencyBackgroundColor(double score) {
    if (score <= 1.25) return const Color(0xFFE8F5E9);
    if (score <= 2.75) return const Color(0xFFFFF3E0);
    if (score <= 4.00) return const Color(0xFFFFEBEE);
    return const Color(0xFFFFCDD2);
  }
}
