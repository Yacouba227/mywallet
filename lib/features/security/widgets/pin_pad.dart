import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/security/security_service.dart';

/// Points de saisie + pavé numérique pour un code à 4 chiffres.
///
/// [onCompleted] reçoit le code saisi ; s'il renvoie `false`, les points
/// tremblent et la saisie est effacée.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onCompleted,
    this.onGradient = false,
    this.enabled = true,
    this.extraKey,
  });

  final Future<bool> Function(String pin) onCompleted;

  /// Style clair sur le fond dégradé de l'écran de verrouillage.
  final bool onGradient;
  final bool enabled;

  /// Touche en bas à gauche (ex. biométrie).
  final Widget? extraKey;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _busy = false;
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _onDigit(String digit) async {
    if (_busy || !widget.enabled || _pin.length >= SecurityService.pinLength) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _pin += digit);
    if (_pin.length < SecurityService.pinLength) return;

    setState(() => _busy = true);
    // Laisse le 4e point s'afficher avant la vérification.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final ok = await widget.onCompleted(_pin);
    if (!mounted) return;
    if (!ok) {
      HapticFeedback.heavyImpact();
      await _shake.forward(from: 0);
    }
    if (mounted) {
      setState(() {
        _pin = '';
        _busy = false;
      });
    }
  }

  void _onBackspace() {
    if (_busy || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.onGradient ? Colors.white : context.colors.onSurface;
    final dotEmpty = widget.onGradient
        ? Colors.white.withValues(alpha: 0.3)
        : context.colors.outlineVariant;
    final dotFull = widget.onGradient ? Colors.white : context.colors.primary;
    final keyColor = widget.onGradient
        ? Colors.white.withValues(alpha: 0.12)
        : context.colors.surfaceContainerHighest.withValues(alpha: 0.7);

    Widget key({required Widget child, VoidCallback? onTap, String? label}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: AspectRatio(
              aspectRatio: 1.35,
              child: Semantics(
                button: true,
                label: label,
                child: Material(
                  color: onTap == null ? Colors.transparent : keyColor,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.enabled ? onTap : null,
                    child: Center(child: child),
                  ),
                ),
              ),
            ),
          ),
        );

    Widget digit(String d) => key(
      label: d,
      onTap: () => _onDigit(d),
      child: Text(
        d,
        style: context.text.headlineSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(
            offset: Offset(
              math.sin(_shake.value * math.pi * 6) * 14 * (1 - _shake.value),
              0,
            ),
            child: child,
          ),
          child: Semantics(
            label:
                '${_pin.length} chiffres saisis sur '
                '${SecurityService.pinLength}',
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < SecurityService.pinLength; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? dotFull : Colors.transparent,
                      border: Border.all(
                        color: i < _pin.length ? dotFull : dotEmpty,
                        width: 2,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 36),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            children: [
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(children: [for (final d in row) digit(d)]),
              Row(
                children: [
                  widget.extraKey == null
                      ? key(child: const SizedBox.shrink())
                      : Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: AspectRatio(
                              aspectRatio: 1.35,
                              child: Center(child: widget.extraKey),
                            ),
                          ),
                        ),
                  digit('0'),
                  key(
                    label: 'Effacer',
                    onTap: _onBackspace,
                    child: Icon(Icons.backspace_outlined, color: fg),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
