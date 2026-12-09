import 'package:flutter/material.dart';

import '../../data/database/app_database.dart';
import '../theme/app_theme.dart';

const categoryIcons = <String, IconData>{
  'home': Icons.home_rounded,
  'food': Icons.shopping_basket_rounded,
  'transport': Icons.directions_bus_rounded,
  'savings': Icons.savings_rounded,
  'leisure': Icons.celebration_rounded,
  'emergency': Icons.health_and_safety_rounded,
  'salary': Icons.work_rounded,
  'bonus': Icons.card_giftcard_rounded,
  'side': Icons.storefront_rounded,
  'exceptional': Icons.auto_awesome_rounded,
  'other': Icons.category_rounded,
  // Choix supplémentaires pour les catégories et objectifs personnalisés.
  'bills': Icons.receipt_long_rounded,
  'energy': Icons.bolt_rounded,
  'water': Icons.water_drop_rounded,
  'phone': Icons.smartphone_rounded,
  'internet': Icons.wifi_rounded,
  'health': Icons.local_hospital_rounded,
  'school': Icons.school_rounded,
  'family': Icons.family_restroom_rounded,
  'clothes': Icons.checkroom_rounded,
  'restaurant': Icons.restaurant_rounded,
  'sport': Icons.sports_soccer_rounded,
  'gift': Icons.redeem_rounded,
  'donation': Icons.volunteer_activism_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'car': Icons.directions_car_rounded,
  'moto': Icons.two_wheeler_rounded,
  'house': Icons.house_rounded,
  'travel': Icons.flight_takeoff_rounded,
  'shield': Icons.shield_rounded,
  'business': Icons.business_center_rounded,
  'ring': Icons.favorite_rounded,
  'laptop': Icons.laptop_mac_rounded,
  'flag': Icons.flag_rounded,
};

/// Icônes proposées pour une catégorie de dépense personnalisée.
const categoryIconChoices = [
  'bills',
  'energy',
  'water',
  'phone',
  'internet',
  'health',
  'school',
  'family',
  'clothes',
  'restaurant',
  'food',
  'transport',
  'leisure',
  'sport',
  'gift',
  'donation',
  'home',
  'car',
  'wallet',
  'other',
];

/// Icônes proposées pour un objectif d'épargne.
const goalIconChoices = [
  'moto',
  'house',
  'travel',
  'shield',
  'car',
  'school',
  'business',
  'ring',
  'laptop',
  'phone',
  'family',
  'gift',
  'savings',
  'flag',
];

/// Palette proposée pour les catégories et objectifs.
const pickerColors = <int>[
  0xFF2584E8,
  0xFF6366F1,
  0xFF8B5CF6,
  0xFFEC4899,
  0xFFEF4444,
  0xFFF97316,
  0xFFF59E0B,
  0xFF10B981,
  0xFF14B8A6,
  0xFF0EA5E9,
  0xFF64748B,
  0xFF84CC16,
];

IconData iconFor(String key) => categoryIcons[key] ?? Icons.category_rounded;

/// Surface arrondie utilisée pour regrouper les contenus.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: context.isDark
            ? Border.all(color: context.colors.outlineVariant)
            : null,
        boxShadow: context.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0F101828),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: Material(
        color: context.colors.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 44});

  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = category == null
        ? context.colors.onSurfaceVariant
        : Color(category!.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: context.isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        iconFor(category?.iconKey ?? 'other'),
        color: color,
        size: size * 0.5,
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10, top: 6),
      child: Row(
        children: [
          Expanded(child: Text(title, style: context.text.titleMedium)),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 56.0 : 88.0;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 12 : 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.blue.withValues(alpha: 0.16),
                  AppColors.violet.withValues(alpha: 0.16),
                ],
              ),
            ),
            child: Icon(icon, size: size * 0.45, color: context.colors.primary),
          ),
          SizedBox(height: compact ? 12 : 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: compact ? context.text.titleSmall : context.text.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
