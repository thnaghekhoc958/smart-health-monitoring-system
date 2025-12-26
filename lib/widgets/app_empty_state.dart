import 'package:flutter/material.dart';
import '../theme/app_design_system.dart';

/// Standard empty state widget
/// 
/// Usage:
/// ```dart
/// AppEmptyState(
///   icon: Icons.inbox,
///   title: 'Không có dữ liệu',
///   subtitle: 'Chưa có bản ghi nào',
///   action: ElevatedButton(...),
/// )
/// ```
class AppEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  final Color? iconColor;

  const AppEmptyState({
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
    
    return Center(
      child: Padding(
        padding: ResponsiveHelper.padding(context, PaddingSize.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: ResponsiveHelper.isTablet(context) 
                  ? AppIconSizes.xxl * 1.5 
                  : AppIconSizes.xxl,
              color: iconColor ?? theme.colorScheme.onSurface.withOpacity(0.3),
            ),
            SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.lg)),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.7),
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.sm)),
              Text(
                subtitle!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.5),
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[
              SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.lg)),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
