import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../data/database/app_database.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.category,
    this.showDate = true,
    this.onTap,
  });

  final MoneyTransaction transaction;
  final Category? category;
  final bool showDate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isIncome = transaction.kind == TxKind.income;
    final note = transaction.note?.trim();
    final categoryName = category?.name ?? 'Sans catégorie';
    final title = (note == null || note.isEmpty) ? categoryName : note;
    final subtitle = [
      if (title != categoryName) categoryName,
      if (showDate) relativeDayLabel(transaction.date),
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            CategoryAvatar(category: category),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatMoney(
                isIncome ? transaction.amount : -transaction.amount,
                signed: true,
              ),
              style: context.text.titleSmall?.copyWith(
                color: isIncome ? AppColors.success : context.colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
