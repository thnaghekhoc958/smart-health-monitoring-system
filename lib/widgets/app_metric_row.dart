import 'package:flutter/material.dart';
import '../theme/app_design_system.dart';

/// Responsive metric row for displaying health data
/// 
/// Usage:
/// ```dart
/// AppMetricRow(
///   label: '❤️ Nhịp tim',
///   value: '75 BPM',
///   status: 'Bình thường',
///   statusColor: Colors.green,
/// )
/// ```
class AppMetricRow extends StatelessWidget {
  final String label;
  final String value;
  final String? status;
  final Color? statusColor;
  final IconData? icon;

  const AppMetricRow({
    super.key,
    required this.label,
    required this.value,
    this.status,
    this.statusColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Padding(
      padding: ResponsiveHelper.paddingSymmetric(
        context,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: AppIconSizes.sm, color: theme.colorScheme.primary),
            SizedBox(width: ResponsiveHelper.spacing(context, SpacingSize.sm)),
          ],
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          if (status != null)
            Expanded(
              flex: 2,
              child: Text(
                status!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor ?? Colors.grey,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}
