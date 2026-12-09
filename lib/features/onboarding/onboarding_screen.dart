import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/payday_picker.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../export/export_actions.dart';

/// Premier lancement : bienvenue → salaire et jour de paie → répartition.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _pageCount = 3;

  final _pages = PageController();
  final _name = TextEditingController();
  final _salary = TextEditingController();
  int _page = 0;
  int _payday = 25;
  bool _saving = false;

  int get _salaryValue => parseAmount(_salary.text);

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    _salary.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    if (_page < _pageCount - 1) {
      _pages.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _back() {
    FocusScope.of(context).unfocus();
    _pages.previousPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    final name = _name.text.trim();
    await ref
        .read(databaseProvider)
        .completeOnboarding(
          firstName: name.isEmpty ? null : name,
          monthlySalary: _salaryValue,
          payday: _payday,
        );
    if (mounted) context.go(AppRoutes.dashboard);
  }

  Future<void> _restore() async {
    final restored = await pickAndRestoreBackup(context, ref);
    if (!restored || !mounted) return;
    final profile = await ref.read(databaseProvider).getProfile();
    if (mounted && profile.onboarded) context.go(AppRoutes.dashboard);
  }

  Future<void> _pickPayday() async {
    final picked = await showPaydayPicker(context, current: _payday);
    if (picked != null) setState(() => _payday = picked);
  }

  @override
  Widget build(BuildContext context) {
    final canContinue = _page != 1 || _salaryValue > 0;
    final buttonLabel = switch (_page) {
      0 => 'Commencer',
      1 => 'Continuer',
      _ => 'C\'est parti !',
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  AnimatedOpacity(
                    opacity: _page > 0 ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: IconButton(
                      tooltip: 'Retour',
                      onPressed: _page > 0 ? _back : null,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ),
                  const Spacer(),
                  _Dots(count: _pageCount, index: _page),
                  const Spacer(),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  const _WelcomePage(),
                  _SalaryPage(
                    name: _name,
                    salary: _salary,
                    payday: _payday,
                    onChanged: () => setState(() {}),
                    onPickPayday: _pickPayday,
                  ),
                  _AllocationPage(salary: _salaryValue),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: FilledButton(
                onPressed: canContinue && !_saving ? _next : null,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(buttonLabel),
              ),
            ),
            // Nouveau téléphone : reprendre une sauvegarde existante.
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: _page == 0
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextButton.icon(
                        onPressed: _saving ? null : _restore,
                        icon: const Icon(
                          Icons.settings_backup_restore_rounded,
                          size: 20,
                        ),
                        label: const Text('J\'ai déjà une sauvegarde'),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == index ? 22 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: i == index
                ? context.colors.primary
                : context.colors.outlineVariant,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ],
  );
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: context.colors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Image.asset(
                'assets/brand/app_icon.png',
                width: 140,
                height: 140,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text('Maîtrisez\nvotre argent.', style: context.text.headlineMedium),
          const SizedBox(height: 10),
          Text(
            'Gérez vos revenus. Contrôlez vos dépenses. '
            'Construisez votre avenir.',
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 32),
          feature(
            Icons.pie_chart_rounded,
            'Répartition automatique',
            'Votre salaire réparti intelligemment entre vos postes.',
          ),
          feature(
            Icons.bolt_rounded,
            'Saisie en quelques secondes',
            'Notez chaque dépense et voyez ce qu\'il vous reste.',
          ),
          feature(
            Icons.lock_rounded,
            '100 % sur votre téléphone',
            'Vos données restent privées et fonctionnent hors connexion.',
          ),
        ],
      ),
    );
  }
}

class _SalaryPage extends StatelessWidget {
  const _SalaryPage({
    required this.name,
    required this.salary,
    required this.payday,
    required this.onChanged,
    required this.onPickPayday,
  });

  final TextEditingController name;
  final TextEditingController salary;
  final int payday;
  final VoidCallback onChanged;
  final VoidCallback onPickPayday;

  @override
  Widget build(BuildContext context) {
    final labelStyle = context.text.labelLarge;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Text('Parlons de\nvotre salaire', style: context.text.headlineMedium),
          const SizedBox(height: 10),
          Text(
            'Ces informations servent à calculer votre budget '
            'et ce qu\'il vous reste jusqu\'à la prochaine paie.',
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          Text('Votre prénom (facultatif)', style: labelStyle),
          const SizedBox(height: 8),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'Ex. : Awa'),
          ),
          const SizedBox(height: 20),
          Text('Salaire mensuel net', style: labelStyle),
          const SizedBox(height: 8),
          TextField(
            controller: salary,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsInputFormatter()],
            onChanged: (_) => onChanged(),
            style: context.text.headlineSmall,
            decoration: InputDecoration(
              hintText: '250 000',
              suffixText: 'FCFA',
              suffixStyle: context.text.titleMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Jour de paie', style: labelStyle),
          const SizedBox(height: 8),
          Material(
            color: context.colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onPickPayday,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Icon(Icons.event_rounded, color: context.colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Le $payday de chaque mois',
                        style: context.text.titleSmall,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationPage extends ConsumerWidget {
  const _AllocationPage({required this.salary});

  final int salary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = (ref.watch(categoriesProvider).valueOrNull ?? const [])
        .where((c) => c.kind == TxKind.expense && c.allocationPercent > 0)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Text('Votre répartition', style: context.text.headlineMedium),
          const SizedBox(height: 10),
          Text(
            'Voici comment nous proposons de répartir vos '
            '${formatMoney(salary)}. Chaque part devient le budget '
            'de la catégorie.',
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 14,
              child: Row(
                children: [
                  for (final c in categories)
                    Expanded(
                      flex: c.allocationPercent,
                      child: Container(color: Color(c.color)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final c in categories)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        CategoryAvatar(category: c, size: 40),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(c.name, style: context.text.titleSmall),
                        ),
                        Text(
                          '${c.allocationPercent} %',
                          style: context.text.bodySmall?.copyWith(
                            color: context.colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 96,
                          child: Text(
                            formatMoney(salary * c.allocationPercent ~/ 100),
                            textAlign: TextAlign.right,
                            style: context.text.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Vous pourrez ajuster ces pourcentages à tout moment '
            'depuis l\'onglet Budgets.',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
