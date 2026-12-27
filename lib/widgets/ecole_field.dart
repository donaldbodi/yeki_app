// lib/widgets/ecole_field.dart
//
// Champ « École » des apprenants : ouvre une recherche dans la liste des
// écoles du Cameroun (table Ecole du serveur, noms réels — © contributeurs
// OpenStreetMap), filtrée d'office sur le secondaire ou le supérieur selon le
// niveau. Une école absente de la liste reste saisissable librement.

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/core/i18n/langue.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/repositories/auth_repository.dart';

class EcoleField extends StatelessWidget {
  const EcoleField({super.key, required this.controller, this.niveau, this.helper, this.errorText, this.onChanged});

  final TextEditingController controller;

  /// Niveau choisi (ex. « Licence 1 ») : décide du filtre secondaire /
  /// supérieur proposé à l'ouverture. Nul : niveau du profil.
  final String? Function()? niveau;
  final String? helper;
  final String? errorText;
  final VoidCallback? onChanged;

  Future<void> _ouvrir(BuildContext context) async {
    final choix = await YkSheet.show<String>(
      context: context,
      title: 'Choisir une école',
      bodyBuilder: (ctx) => _RechercheEcole(actuelle: controller.text, niveau: niveau?.call()),
    );
    if (choix == null) return;
    controller.text = choix;
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Choisir une école',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _ouvrir(context),
        child: IgnorePointer(
          child: YkTextField(
            controller: controller,
            label: 'École',
            hint: 'Rechercher votre école',
            helper: helper,
            errorText: errorText,
            prefixIcon: Icons.school_outlined,
            suffixIcon: Icons.search_rounded,
          ),
        ),
      ),
    );
  }
}

class _RechercheEcole extends StatefulWidget {
  const _RechercheEcole({required this.actuelle, required this.niveau});

  final String actuelle;
  final String? niveau;

  @override
  State<_RechercheEcole> createState() => _RechercheEcoleState();
}

class _RechercheEcoleState extends State<_RechercheEcole> {
  final _repo = AuthRepository();
  String _texte = '';
  String? _categorie;
  List<Map<String, dynamic>> _resultats = [];
  bool _chargement = true;
  bool _erreur = false;
  int _requete = 0;

  @override
  void initState() {
    super.initState();
    _chercher();
  }

  Future<void> _chercher() async {
    final numero = ++_requete;
    setState(() {
      _chargement = true;
      _erreur = false;
    });
    try {
      final r = await _repo.rechercherEcoles(texte: _texte, categorie: _categorie, niveau: widget.niveau);
      if (!mounted || numero != _requete) return;
      setState(() {
        // Première réponse : catégorie déduite du niveau par le serveur.
        _categorie ??= r.categorie.isEmpty ? null : r.categorie;
        _resultats = r.resultats;
        _chargement = false;
      });
    } catch (_) {
      if (!mounted || numero != _requete) return;
      setState(() {
        _chargement = false;
        _erreur = true;
      });
    }
  }

  void _filtrer(String categorie) {
    if (_categorie == categorie) return;
    _categorie = categorie;
    unawaited(_chercher());
  }

  String _sousTitre(BuildContext context, Map<String, dynamic> e) {
    final statut = switch (e['statut']) {
      'public' => tr(context, 'Public'),
      'prive' => tr(context, 'Privé'),
      _ => '',
    };
    return [e['ville'], e['region'], statut].where((v) => (v?.toString() ?? '').isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final secondaire = YkColors.textSecondary(context);
    final saisie = _texte.trim();
    final dejaDansLaListe = _resultats.any((e) => (e['nom']?.toString() ?? '').toLowerCase() == saisie.toLowerCase());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YkSearchBar(
          hint: 'Nom, ville ou région…',
          onQueryChanged: (v) {
            _texte = v;
            unawaited(_chercher());
          },
        ),
        SizedBox(height: YkSpacing.sm),
        Wrap(
          spacing: YkSpacing.xs,
          children: [
            YkChip(
              label: 'Secondaire',
              variant: YkChipVariant.filter,
              selected: _categorie == 'secondaire',
              onSelected: (_) => _filtrer('secondaire'),
            ),
            YkChip(
              label: 'Supérieur',
              variant: YkChipVariant.filter,
              selected: _categorie == 'superieur',
              onSelected: (_) => _filtrer('superieur'),
            ),
          ],
        ),
        SizedBox(height: YkSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 320),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (saisie.isNotEmpty && !dejaDansLaListe)
                _Ligne(
                  icone: Icons.edit_outlined,
                  titre: 'Utiliser « $saisie »',
                  sousTitre: 'Mon école n’est pas dans la liste',
                  onTap: () => Navigator.of(context).pop(saisie),
                ),
              if (_chargement)
                Padding(
                  padding: EdgeInsets.all(YkSpacing.lg),
                  child: const Center(child: YkProgress(shape: YkProgressShape.circular)),
                )
              else if (_erreur)
                YkErrorState(
                  message: 'Recherche impossible. Vérifiez votre connexion puis réessayez.',
                  onRetry: _chercher,
                )
              else if (_resultats.isEmpty)
                Padding(
                  padding: EdgeInsets.all(YkSpacing.lg),
                  child: Text(
                    'Aucune école trouvée. Saisissez son nom ci-dessus pour l’utiliser.',
                    textAlign: TextAlign.center,
                    style: YkTypography.bodySm(context).copyWith(color: secondaire),
                  ),
                )
              else
                for (final e in _resultats)
                  _Ligne(
                    icone: e['categorie'] == 'superieur' ? Icons.account_balance_outlined : Icons.school_outlined,
                    titre: e['nom']?.toString() ?? '',
                    sousTitre: _sousTitre(context, e),
                    selectionnee: e['nom'] == widget.actuelle,
                    onTap: () => Navigator.of(context).pop(e['nom']?.toString() ?? ''),
                  ),
            ],
          ),
        ),
        SizedBox(height: YkSpacing.sm),
        if (widget.actuelle.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: YkButton(
              label: 'Retirer mon école',
              icon: Icons.close_rounded,
              variant: YkButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(''),
            ),
          ),
        Text(
          'Liste des écoles : © contributeurs OpenStreetMap',
          style: YkTypography.caption(context).copyWith(color: secondaire),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({required this.icone, required this.titre, required this.sousTitre, required this.onTap, this.selectionnee = false});

  final IconData icone;
  final String titre;
  final String sousTitre;
  final VoidCallback onTap;
  final bool selectionnee;

  @override
  Widget build(BuildContext context) {
    final accent = YkColors.accent(context);
    return InkWell(
      borderRadius: BorderRadius.circular(YkRadius.md),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: YkSpacing.sm, horizontal: YkSpacing.xs),
        child: Row(
          children: [
            Icon(icone, size: 22, color: selectionnee ? accent : YkColors.textSecondary(context)),
            SizedBox(width: YkSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    style: YkTypography.bodyMd(context).copyWith(
                      color: YkColors.textPrimary(context),
                      fontWeight: selectionnee ? FontWeight.w600 : null,
                    ),
                  ),
                  if (sousTitre.isNotEmpty)
                    Text(sousTitre, style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context))),
                ],
              ),
            ),
            if (selectionnee) Icon(Icons.check_rounded, color: accent, size: 20),
          ],
        ),
      ),
    );
  }
}
