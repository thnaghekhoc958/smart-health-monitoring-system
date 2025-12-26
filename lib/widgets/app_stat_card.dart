import 'package:flutter/material.dart';
import '../theme/app_design_system.dart';

/// Standardized stat card for displaying metrics
/// 
/// Usage:
/// ```dart
/// AppStatCard(
///   icon: Icons.favorite,
///   label: 'Nhịp tim TB',
///   value: '75',
///   unit: 'BPM',
///   color: Colors.red,
/// )
/// ```
class AppStatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final Color color;
  final bool isCompact;

  const AppStatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    required this.color,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Container(
      padding: ResponsiveHelper.padding(context, isCompact ? PaddingSize.sm : PaddingSize.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: color,
            size: isCompact ? AppIconSizes.sm : AppIconSizes.md,
          ),
          SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.sm)),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              text: value,
              style: theme.textTheme.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: isCompact ? 18 : 22,
              ),
              children: unit != null
                  ? [
                      TextSpan(
                        text: ' $unit',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color.withOpacity(0.7),
                        ),
                      ),
                    ]
                  : [],
            ),
          ),
          SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.xs)),
          Text(
            label,
            style: theme.textTheme.labelSmall,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Grid of stat cards that adapts to screen size
class AppStatCardGrid extends StatelessWidget {
  final List<AppStatCard> cards;
  final int? maxColumns;

  const AppStatCardGrid({
    super.key,
    required this.cards,
    this.maxColumns,
  });

  @override
  Widget build(BuildContext context) {
    final columns = ResponsiveHelper.gridColumns(context, maxColumns: maxColumns ?? 4);
    
    return LayoutBuilder(
      builder: (context, constraints) {
        return Wrap(
          spacing: ResponsiveHelper.spacing(context, SpacingSize.sm),
          runSpacing: ResponsiveHelper.spacing(context, SpacingSize.sm),
          children: cards.map((card) {
            final width = (constraints.maxWidth - (ResponsiveHelper.spacing(context, SpacingSize.sm) * (columns - 1))) / columns;
            return SizedBox(
              width: width,
              child: card,
            );
          }).toList(),
        );
      },
    );
  }
}
