// lib/core/design/components/inputs/yk_composer.dart
//
// Barre de saisie sur une ligne, à la manière des messageries : outils à
// gauche (icônes simples), champ arrondi qui grandit jusqu'à 5 lignes, bouton
// rond d'envoi à droite. Pendant la frappe, les outils se replient derrière
// une seule icône « + » pour laisser la place au texte. Style YÉKI plat :
// aucun dégradé, aucune ombre, aucun flou.
//
// Utilisée par la préoccupation (feuille et onglet Forum), la réponse à une
// préoccupation et Yéki IA.

import 'package:flutter/material.dart';

import '../../tokens/tokens.dart';

/// Un outil de la barre (joindre une image, un audio, un Vocapic…).
class YkComposerTool {
  const YkComposerTool({required this.icon, required this.label, required this.onTap});

  final IconData icon;

  /// Lu par les lecteurs d'écran et affiché en info-bulle.
  final String label;
  final VoidCallback? onTap;
}

class YkComposer extends StatefulWidget {
  const YkComposer({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSend,
    this.tools = const [],
    this.sending = false,
    this.hasAttachment = false,
    this.emptyAction,
    this.attachments,
    this.autofocus = false,
    this.enabled = true,
    this.sendLabel = 'Envoyer',
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onSend;
  final List<YkComposerTool> tools;

  /// Envoi en cours : le bouton d'envoi devient un indicateur.
  final bool sending;

  /// Une pièce jointe est prête : l'envoi est possible même sans texte.
  final bool hasAttachment;

  /// Action proposée à la place de l'envoi tant que rien n'est saisi
  /// (ex. le micro de Yéki IA, comme dans les messageries).
  final YkComposerTool? emptyAction;

  /// Aperçus des pièces jointes, affichés au-dessus de la ligne.
  final Widget? attachments;
  final bool autofocus;
  final bool enabled;
  final String sendLabel;

  @override
  State<YkComposer> createState() => _YkComposerState();
}

class _YkComposerState extends State<YkComposer> {
  /// Outils dépliés à la demande pendant la frappe.
  bool _outilsOuverts = false;
  bool _aDuTexte = false;

  @override
  void initState() {
    super.initState();
    _aDuTexte = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_surTexte);
  }

  @override
  void didUpdateWidget(YkComposer ancien) {
    super.didUpdateWidget(ancien);
    if (ancien.controller != widget.controller) {
      ancien.controller.removeListener(_surTexte);
      widget.controller.addListener(_surTexte);
      _aDuTexte = widget.controller.text.trim().isNotEmpty;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_surTexte);
    super.dispose();
  }

  void _surTexte() {
    final aDuTexte = widget.controller.text.trim().isNotEmpty;
    if (aDuTexte != _aDuTexte || (_outilsOuverts && aDuTexte)) {
      setState(() {
        _aDuTexte = aDuTexte;
        // Reprendre la frappe replie de nouveau les outils.
        if (aDuTexte && _outilsOuverts) _outilsOuverts = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = YkColors.accent(context);
    final peutEnvoyer = widget.enabled && !widget.sending && (_aDuTexte || widget.hasAttachment);
    final replie = _aDuTexte && !_outilsOuverts && widget.tools.length > 1;

    final outils = <Widget>[
      if (replie)
        _Outil(
          outil: YkComposerTool(
            icon: Icons.add_circle_outline_rounded,
            label: 'Joindre',
            onTap: widget.enabled ? () => setState(() => _outilsOuverts = true) : null,
          ),
        )
      else
        for (final outil in widget.tools)
          _Outil(outil: widget.enabled ? outil : YkComposerTool(icon: outil.icon, label: outil.label, onTap: null)),
    ];

    final Widget action;
    if (widget.sending) {
      action = _Rond(couleur: accent, child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: YkColors.textOnPrimary)));
    } else if (!peutEnvoyer && widget.emptyAction != null && widget.enabled) {
      final vide = widget.emptyAction!;
      action = _Rond(
        couleur: accent,
        label: vide.label,
        onTap: vide.onTap,
        child: Icon(vide.icon, color: YkColors.textOnPrimary, size: 22),
      );
    } else {
      action = _Rond(
        couleur: peutEnvoyer ? accent : YkColors.surfaceVariant(context),
        label: widget.sendLabel,
        onTap: peutEnvoyer ? widget.onSend : null,
        child: Icon(
          Icons.send_rounded,
          size: 20,
          color: peutEnvoyer ? YkColors.textOnPrimary : YkColors.textTertiary(context),
        ),
      );
    }

    final rayon = BorderRadius.circular(YkRadius.xl);
    final bordure = OutlineInputBorder(borderRadius: rayon, borderSide: BorderSide.none);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.attachments != null) widget.attachments!,
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ...outils,
            if (outils.isNotEmpty) SizedBox(width: YkSpacing.xxs),
            Expanded(
              child: TextField(
                controller: widget.controller,
                enabled: widget.enabled,
                autofocus: widget.autofocus,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: YkTypography.bodyMd(context).copyWith(color: YkColors.textPrimary(context)),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintMaxLines: 1,
                  hintStyle: YkTypography.bodyMd(context).copyWith(color: YkColors.textTertiary(context)),
                  isDense: true,
                  filled: true,
                  fillColor: YkColors.surfaceVariant(context),
                  contentPadding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.sm),
                  border: bordure,
                  enabledBorder: bordure,
                  disabledBorder: bordure,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: rayon,
                    borderSide: BorderSide(color: accent.withValues(alpha: 0.45)),
                  ),
                ),
              ),
            ),
            SizedBox(width: YkSpacing.xs),
            action,
          ],
        ),
      ],
    );
  }
}

/// Outil : icône nue de 40 px, sans fond.
class _Outil extends StatelessWidget {
  const _Outil({required this.outil});

  final YkComposerTool outil;

  @override
  Widget build(BuildContext context) {
    final actif = outil.onTap != null;
    return SizedBox(
      width: 38,
      height: 44,
      child: IconButton(
        onPressed: outil.onTap,
        tooltip: outil.label,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon: Icon(
          outil.icon,
          size: 24,
          color: actif ? YkColors.accent(context) : YkColors.textTertiary(context),
        ),
      ),
    );
  }
}

/// Bouton rond plein de 44 px (envoi, micro).
class _Rond extends StatelessWidget {
  const _Rond({required this.couleur, required this.child, this.label, this.onTap});

  final Color couleur;
  final Widget child;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: label != null,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label ?? '',
        child: Material(
          color: couleur,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Center(child: child)),
          ),
        ),
      ),
    );
  }
}
