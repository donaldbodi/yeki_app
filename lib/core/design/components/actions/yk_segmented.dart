import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/core/i18n/langue.dart';

/// Un segment de [YkSegmented].
class YkSegment<T> {
  const YkSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Bascule à 2-5 segments — CDC_DESIGN §5.3.1. Remplace les rangées de
/// boutons faites main dans les filtres (ex. exercices/devoirs par
/// difficulté ou par tri).
class YkSegmented<T> extends StatelessWidget {
  const YkSegmented({super.key, required this.segments, required this.selected, required this.onChanged})
    : assert(
        segments.length >= 2 && segments.length <= 5,
        'YkSegmented accepte de 2 à 5 segments (CDC_DESIGN §5.3.1).',
      );

  final List<YkSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<T>(
      segments: [
        for (final s in segments)
          ButtonSegment<T>(
            value: s.value,
            // Libellé sur une ligne, tronqué si la place manque (jamais
            // réduit : la taille du texte reste constante).
            label: Text(tr(context, s.label), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
            icon: s.icon != null ? Icon(s.icon) : null,
          ),
      ],
      selected: {selected},
      onSelectionChanged: (values) => onChanged(values.first),
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
      ),
    );
  }
}
