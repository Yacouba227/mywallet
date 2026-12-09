import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../data/backup/backup_service.dart';
import '../../data/providers.dart';
import '../reports/reports_data.dart';
import 'cycle_pdf.dart';

void _toast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.danger : null,
      ),
    );
}

Future<File> _tempFile(String name) async {
  final dir = await getTemporaryDirectory();
  return File('${dir.path}/$name');
}

/// Crée le fichier de sauvegarde et ouvre le partage (Drive, WhatsApp,
/// e-mail, Fichiers…).
Future<void> shareBackup(BuildContext context, WidgetRef ref) async {
  try {
    final now = DateTime.now();
    final json = await BackupService(
      ref.read(databaseProvider),
    ).exportJson(now: now);
    final file = await _tempFile(
      'MyWallet-sauvegarde-${DateFormat('y-MM-dd').format(now)}.json',
    );
    await file.writeAsString(json);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Sauvegarde My Wallet',
        text:
            'Sauvegarde My Wallet du ${DateFormat('d MMMM y', 'fr_FR').format(now)}',
      ),
    );
  } catch (e) {
    if (context.mounted) {
      _toast(context, 'La sauvegarde a échoué : $e', error: true);
    }
  }
}

/// Choisit un fichier de sauvegarde puis, après confirmation, remplace
/// toutes les données. Renvoie `true` si la restauration a eu lieu.
Future<bool> pickAndRestoreBackup(BuildContext context, WidgetRef ref) async {
  final BackupData data;
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Choisir une sauvegarde My Wallet',
    );
    if (files.isEmpty) return false;
    final picked = files.first;
    final content = utf8.decode(await picked.readAsBytes());
    data = BackupService.parse(content);
  } on FormatException catch (e) {
    if (context.mounted) _toast(context, e.message, error: true);
    return false;
  } catch (e) {
    if (context.mounted) {
      _toast(context, 'Impossible de lire le fichier : $e', error: true);
    }
    return false;
  }
  if (!context.mounted) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.settings_backup_restore_rounded, size: 36),
      title: const Text('Restaurer cette sauvegarde ?'),
      content: Text(
        'Sauvegarde du '
        '${DateFormat('d MMMM y à HH:mm', 'fr_FR').format(data.exportedAt)}\n'
        '${data.transactions.length} opérations · '
        '${data.goals.length} objectif${data.goals.length > 1 ? 's' : ''}\n\n'
        'Les données actuelles de ce téléphone seront remplacées.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            minimumSize: const Size(0, 44),
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Restaurer'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  await BackupService(ref.read(databaseProvider)).restore(data);
  if (context.mounted) _toast(context, 'Données restaurées');
  return true;
}

/// Génère le relevé PDF d'un cycle et ouvre le partage.
Future<void> shareCyclePdf(
  BuildContext context,
  WidgetRef ref,
  CycleReport report,
) async {
  try {
    final profile = await ref.read(databaseProvider).getProfile();
    final bytes = await buildCyclePdf(
      report: report,
      categories: ref.read(categoriesByIdProvider),
      profile: profile,
      now: DateTime.now(),
    );
    final file = await _tempFile(
      'MyWallet-releve-'
      '${DateFormat('y-MM').format(report.cycle.start)}.pdf',
    );
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Relevé My Wallet',
      ),
    );
  } catch (e) {
    if (context.mounted) {
      _toast(context, 'Le relevé n\'a pas pu être créé : $e', error: true);
    }
  }
}
