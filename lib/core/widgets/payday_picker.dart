import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Grille 1–31 pour choisir le jour de versement du salaire.
Future<int?> showPaydayPicker(BuildContext context, {required int current}) {
  return showModalBottomSheet<int>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jour de versement', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Si le mois est plus court, le dernier jour du mois sera utilisé.',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var d = 1; d <= 31; d++)
                  Material(
                    color: d == current
                        ? context.colors.primary
                        : context.colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pop(context, d),
                      child: Center(
                        child: Text(
                          '$d',
                          style: context.text.labelLarge?.copyWith(
                            color: d == current
                                ? Colors.white
                                : context.colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
