import 'package:flutter/material.dart';
import '../theme/app_design_system.dart';

/// Standard card widget with consistent styling
/// 
/// Usage:
/// ```dart
/// AppCard(
///   child: Text('Content'),
///   elevation: AppElevations.medium,
/// )
/// ```
class AppCard extends StatelessWidget {
  final Widget child;
  final double? elevation;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final double? borderRadius;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.elevation,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Card(
      elevation: elevation ?? AppElevations.low,
      color: color,
      margin: margin ?? const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius ?? AppBorderRadius.md),
      ),
      child: Padding(
        padding: padding ?? ResponsiveHelper.padding(context, PaddingSize.md),
        child: child,
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius ?? AppBorderRadius.md),
        child: card,
      );
    }

    return card;
  }
}
