// lib/views/pages/apprenants/cursus_page.dart
//
// Refondu en P11.2 (rituel P5.0) — fiche d'écart : `docs/ecarts/accueil.md`
// §1 documente déjà le partage de responsabilité avec `accueil_page.dart`
// (P11.1) : la salutation/notifications/"Continuer la lecture" migrent
// vers l'onglet Accueil, CET écran redevient un catalogue PUR (recherche +
// grille de cours), sans duplication entre les deux onglets.
//
// Bascule vers `FormationRepository.cursus()` (plus de `http`/
// `SharedPreferences` bruts) et les tokens/composants `Yk*` (plus de
// `YekiColors`/`YekiTextStyles`/`YekiButton`/glassmorphism codée en dur).

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:yeki/core/network/api_client.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/repositories/formation_repository.dart';
import 'package:yeki/views/pages/apprenants/carte_cours_apprenant.dart';
import 'package:yeki/views/pages/apprenants/formations_models.dart' show CoursItem;

class CursusPage extends StatefulWidget {
  const CursusPage({super.key});

  @override
  State<CursusPage> createState() => _CursusPageState();
}

class _CursusPageState extends State<CursusPage> {
  final _repo = FormationRepository();

  bool _loading = true;
  bool _enErreur = false;
  List<CoursItem> _cours = const [];
  String _recherche = '';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _loading = true;
      _enErreur = false;
    });
    try {
      final cours = await _repo.cursus();
      if (!mounted) return;
      setState(() {
        _cours = cours;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _enErreur = true;
          _loading = false;
        });
      }
    }
  }

  List<CoursItem> get _coursFiltres {
    if (_recherche.trim().isEmpty) return _cours;
    final q = _recherche.toLowerCase();
    return _cours
        .where(
          (c) => c.title.toLowerCase().contains(q) || c.enseignantPrincipal.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      body: SafeArea(
        child: _loading
            ? Padding(padding: EdgeInsets.all(YkSpacing.md), child: YkSkeleton.list(itemCount: 4, itemHeight: 140))
            : _enErreur
            ? YkEmptyState(
                icon: Icons.wifi_off_rounded,
                title: 'Impossible de charger vos programmes',
                message: 'Vérifiez votre connexion puis réessayez.',
                actionLabel: 'Réessayer',
                onAction: _charger,
              )
            : RefreshIndicator(
                onRefresh: () => ApiClient.depuisReseau(_charger),
                child: ListView(
                  padding: EdgeInsets.all(YkSpacing.md),
                  children: [
                    YkTextField(
                      type: YkTextFieldType.search,
                      hint: 'Rechercher un cours, un enseignant…',
                      onChanged: (v) => setState(() => _recherche = v),
                    ),
                    SizedBox(height: YkSpacing.md),
                    Row(
                      children: [
                        Text(
                          'Vos programmes',
                          style: YkTypography.h4(context).copyWith(color: YkColors.textPrimary(context)),
                        ),
                        const Spacer(),
                        if (_cours.isNotEmpty)
                          Text(
                            '${_coursFiltres.length} cours',
                            style: YkTypography.caption(
                              context,
                            ).copyWith(color: YkColors.textSecondary(context)),
                          ),
                      ],
                    ),
                    SizedBox(height: YkSpacing.sm),
                    if (_coursFiltres.isEmpty)
                      YkEmptyState(
                        icon: Icons.school_outlined,
                        title: 'Aucun cours',
                        message: _recherche.isEmpty
                            ? "Vous n'avez pas encore accès à un cours de ce cursus."
                            : 'Aucun cours ne correspond à « $_recherche ».',
                      )
                    else
                      for (final cours in _coursFiltres)
                        CarteCoursApprenant(cours: cours, estAccessible: cours.estAccessible),
                  ],
                ),
              ),
      ),
    );
  }
}
