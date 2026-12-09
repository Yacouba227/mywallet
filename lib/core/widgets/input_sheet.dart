import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Ouvre une feuille avec un champ texte et renvoie la valeur validée
/// (ou `null` si l'utilisateur ferme la feuille).
///
/// Le contrôleur appartient à la feuille elle-même : il reste valide
/// pendant toute l'animation de fermeture.
Future<String?> showTextInputSheet(
  BuildContext context, {
  required String title,
  String? initialValue,
  String? hint,
  String? description,
  String? suffixText,
  String confirmLabel = 'Valider',
  int? maxLength,
  TextInputType keyboardType = TextInputType.text,
  TextCapitalization capitalization = TextCapitalization.sentences,
  List<TextInputFormatter>? inputFormatters,
  String? Function(String value)? validator,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TextInputSheet(
      title: title,
      initialValue: initialValue,
      hint: hint,
      description: description,
      suffixText: suffixText,
      confirmLabel: confirmLabel,
      maxLength: maxLength,
      keyboardType: keyboardType,
      capitalization: capitalization,
      inputFormatters: inputFormatters,
      validator: validator,
    ),
  );
}

class _TextInputSheet extends StatefulWidget {
  const _TextInputSheet({
    required this.title,
    required this.initialValue,
    required this.hint,
    required this.description,
    required this.suffixText,
    required this.confirmLabel,
    required this.maxLength,
    required this.keyboardType,
    required this.capitalization,
    required this.inputFormatters,
    required this.validator,
  });

  final String title;
  final String? initialValue;
  final String? hint;
  final String? description;
  final String? suffixText;
  final String confirmLabel;
  final int? maxLength;
  final TextInputType keyboardType;
  final TextCapitalization capitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String value)? validator;

  @override
  State<_TextInputSheet> createState() => _TextInputSheetState();
}

class _TextInputSheetState extends State<_TextInputSheet> {
  late final _controller = TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text;
    final error = widget.validator?.call(value);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: context.text.titleLarge),
          if (widget.description != null) ...[
            const SizedBox(height: 4),
            Text(
              widget.description!,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: widget.maxLength,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.capitalization,
            inputFormatters: widget.inputFormatters,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: widget.hint,
              counterText: '',
              suffixText: widget.suffixText,
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
        ],
      ),
    );
  }
}
