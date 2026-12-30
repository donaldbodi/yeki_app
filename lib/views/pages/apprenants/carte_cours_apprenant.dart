// lib/views/pages/apprenants/carte_cours_apprenant.dart
//
// Carte d'un cours côté apprenant — extraite de `cursus_page.dart` pour être
// partagée par Cursus et par la page des modules d'une formation / d'une
// prépa concours (même présentation partout).

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/core/utils/nom_court.dart';
import 'package:yeki/utils/cours_icons.dart';
import 'package:yeki/views/pages/apprenants/formations_models.dart' show CoursItem;

class CarteCoursApprenant extends StatelessWidget {
  const CarteCoursApprenant({super.key, required this.cours, required this.estAccessible});

  final CoursItem cours;

  /// Accès réel au département du cours (`isPremium` de la page du cours).
  final bool estAccessible;

  Color _parseColor(BuildContext context, String hex) {
    try {
      return Color(int.parse(hex.replaceAll('#', 'FF'), radix: 16));
    } catch (_) {
      return YkColors.accent(context);
    }
  }

  /// 2 initiales de repli pour l'avatar de l'enseignant principal.
  String _initialesEnseignant(String nom) {
    final mots = nom.trim().split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
    if (mots.isEmpty) return '?';
    if (mots.length == 1) return mots.first.substring(0, 1).toUpperCase();
    return (mots.first.substring(0, 1) + mots.last.substring(0, 1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final couleur = _parseColor(context, cours.color);
    final initiales = YkGradientBackground(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [couleur, couleur.withValues(alpha: 0.7)],
      ),
      child: Center(
        child: Text(
          _initialesEnseignant(cours.enseignantPrincipal),
          style: YkTypography.caption(context).copyWith(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: YkSpacing.sm),
      child: YkCard(
        accentColor: couleur,
        onTap: () => context.pushNamed(
          AppRoute.coursDetail,
          pathParameters: {'coursId': cours.id.toString()},
          queryParameters: {
            'titre': cours.title,
            'coursColor': couleur.toARGB32().toString(),
            'isPremium': estAccessible.toString(),
          },
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(YkRadius.md),
              child: Container(
                width: 50,
                height: 50,
                color: couleur.withValues(alpha: 0.12),
                alignment: Alignment.center,
                child: Icon(iconePourNom(cours.icon), color: couleur, size: 24),
              ),
            ),
            SizedBox(width: YkSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          cours.title,
                          style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: YkSpacing.xs),
                      if (_badgeProgression(context, cours) case final badge?) badge,
                    ],
                  ),
                  if (cours.description.isNotEmpty) ...[
                    SizedBox(height: YkSpacing.xxs),
                    Text(
                      cours.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                    ),
                  ],
                  SizedBox(height: YkSpacing.xs),
                  Row(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: (cours.enseignantAvatarUrl?.isNotEmpty ?? false)
                              ? Image.network(
                                  cours.enseignantAvatarUrl!,
                                  cacheWidth: 96,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => initiales,
                                )
                              : initiales,
                        ),
                      ),
                      SizedBox(width: YkSpacing.xs),
                      // Nom de l'enseignant réduit à deux noms et seul à céder la
                      // place : les leçons et la progression restent visibles.
                      Flexible(
                        child: Text(
                          nomCourt(cours.enseignantPrincipal),
                          maxLines: 1,
                          style: YkTypography.caption(context).copyWith(color: YkColors.textTertiary(context)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ' · ${cours.lessons} leçons · ${cours.progression.toStringAsFixed(0)}%',
                        maxLines: 1,
                        style: YkTypography.caption(context).copyWith(color: YkColors.textTertiary(context)),
                      ),
                    ],
                  ),
                  SizedBox(height: YkSpacing.xs),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(YkRadius.full),
                    child: LinearProgressIndicator(
                      value: cours.progression / 100,
                      minHeight: 6,
                      backgroundColor: YkColors.border(context),
                      valueColor: AlwaysStoppedAnimation(couleur),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// « Terminé », « En cours », ou « Nouveau » seulement pendant les 3 jours
  /// qui suivent la création du cours (aucun badge ensuite).
  Widget? _badgeProgression(BuildContext context, CoursItem cours) {
    final progression = cours.progression;
    String texte;
    Color couleur;
    if (progression >= 100) {
      texte = 'TERMINÉ';
      couleur = YkColors.success;
    } else if (progression > 0) {
      texte = 'EN COURS';
      couleur = YkColors.warning;
    } else if (cours.estNouveau()) {
      texte = 'NOUVEAU';
      couleur = YkColors.accent(context);
    } else {
      return null;
    }
    return YkBadge(variant: YkBadgeVariant.label, label: texte, color: couleur);
  }
}
