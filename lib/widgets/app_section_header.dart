import 'package:flutter/material.dart';
import '../theme/app_design_system.dart';

/// Standardized section header with icon and optional action
/// 
/// Usage:
/// ```dart
/// AppSectionHeader(
///   icon: Icons.favorite,
///   title: 'Chỉ số sức khỏe',
///   subtitle: 'Dữ liệu từ cảm biến',
///   action: TextButton(child: Text('Xem thêm'), onPressed: () {}),
/// )
/// ```
class AppSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  final Color? iconColor;

  const AppSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.iconColor,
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
          Icon(
            icon,
            color: iconColor ?? theme.colorScheme.primary,
            size: AppIconSizes.md,
          ),
          SizedBox(width: ResponsiveHelper.spacing(context, SpacingSize.sm)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}
