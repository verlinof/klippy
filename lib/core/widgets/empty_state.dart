import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Clean Graphite empty state card with optional primary and secondary actions.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.primaryLabel,
    this.primaryIcon,
    this.onPrimaryTap,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondaryTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimaryTap;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.elevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(icon, color: AppColors.textSecondary, size: 26),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall,
              ),
            ),
            if (primaryLabel != null && onPrimaryTap != null) ...[
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: onPrimaryTap,
                    icon: Icon(primaryIcon ?? Icons.add, size: 18),
                    label: Text(primaryLabel!),
                  ),
                  if (secondaryLabel != null && onSecondaryTap != null)
                    OutlinedButton.icon(
                      onPressed: onSecondaryTap,
                      icon: Icon(
                        secondaryIcon ?? Icons.edit_outlined,
                        size: 18,
                      ),
                      label: Text(secondaryLabel!),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
