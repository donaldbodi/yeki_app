// lib/features/directs/presentation/directs_du_forum.dart
//
// Bandeau des directs en tête du forum d'un cours : séance en cours
// (« Rejoindre »), séances programmées, et pour l'enseignant principal
// « Lancer un direct » (maintenant ou à une date choisie).

import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/route_names.dart';

import '../data/directs_repository.dart';

class _DirectsDuForumController extends ChangeNotifier {
  _DirectsDuForumController(this.coursId);

  final int coursId;
  final _repo = DirectsRepository();

  bool peutLancer = false;
  List<SeanceDirect> seances = const [];
  Timer? _rafraichir;
  bool _ferme = false;

  Future<void> charger() async {
    try {
      final (peut, liste) = await _repo.lister(coursId);
      if (_ferme) return;
      peutLancer = peut;
      seances = liste.where((s) => s.enCours || s.programme).toList();
      notifyListeners();
    } catch (_) {
      // Bandeau facultatif : le forum reste utilisable sans lui.
    }
    // Une séance programmée s'ouvre seule à l'heure : on revérifie.
    _rafraichir?.cancel();
    if (!_ferme) _rafraichir = Timer(const Duration(seconds: 45), charger);
  }

  /// (séance créée, message d'erreur).
  Future<(SeanceDirect?, String?)> creer(String titre, DateTime? debut) async {
    try {
      final s = await _repo.creer(coursId: coursId, titre: titre, debut: debut);
      unawaited(charger());
      return (s, null);
    } on ApiException catch (e) {
      return (null, e.message);
    } catch (_) {
      return (null, 'Le direct n’a pas pu être créé. Réessayez.');
    }
  }

  Future<void> annuler(SeanceDirect s) async {
    try {
      await _repo.terminer(s.id);
    } catch (_) {}
    await charger();
  }

  @override
  void dispose() {
    _ferme = true;
    _rafraichir?.cancel();
    super.dispose();
  }
}

class DirectsDuForum extends StatefulWidget {
  const DirectsDuForum({super.key, required this.coursId});

  final int coursId;

  @override
  State<DirectsDuForum> createState() => _DirectsDuForumState();
}

class _DirectsDuForumState extends State<DirectsDuForum> {
  late final _c = _DirectsDuForumController(widget.coursId)..charger();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _rejoindre(SeanceDirect s) async {
    await context.pushNamed(AppRoute.direct, pathParameters: {'seanceId': '${s.id}'});
    unawaited(_c.charger());
  }

  Future<void> _nouveau() async {
    final aLancer = await YkSheet.show<SeanceDirect>(
      context: context,
      title: 'Lancer un direct',
      bodyBuilder: (ctx) => _FormulaireDirect(onValider: _c.creer),
    );
    // « Maintenant » : l'enseignant entre tout de suite dans le direct.
    if (aLancer != null && mounted) await _rejoindre(aLancer);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (_c.seances.isEmpty && !_c.peutLancer) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.fromLTRB(YkSpacing.md, YkSpacing.sm, YkSpacing.md, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final s in _c.seances) ...[
                _CarteSeance(
                  seance: s,
                  peutAnnuler: _c.peutLancer,
                  onRejoindre: () => _rejoindre(s),
                  onAnnuler: () => _c.annuler(s),
                ),
                SizedBox(height: YkSpacing.xs),
              ],
              if (_c.peutLancer && !_c.seances.any((s) => s.enCours))
                YkButton(
                  label: 'Lancer ou programmer un direct',
                  icon: Icons.videocam_rounded,
                  variant: YkButtonVariant.secondary,
                  onPressed: _nouveau,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CarteSeance extends StatelessWidget {
  const _CarteSeance({required this.seance, required this.peutAnnuler, required this.onRejoindre, required this.onAnnuler});

  final SeanceDirect seance;
  final bool peutAnnuler;
  final VoidCallback onRejoindre;
  final VoidCallback onAnnuler;

  @override
  Widget build(BuildContext context) {
    final enCours = seance.enCours;
    final quand = DateFormat("EEEE d MMMM 'à' HH'h'mm", 'fr_FR').format(seance.debutPrevu);
    return YkCard(
      variant: enCours ? YkCardVariant.tinted : YkCardVariant.outlined,
      padding: EdgeInsets.all(YkSpacing.sm),
      child: Row(
        children: [
          Icon(enCours ? Icons.sensors_rounded : Icons.event_rounded, color: enCours ? YkColors.error : YkColors.accent(context)),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (enCours) ...[
                      YkBadge(variant: YkBadgeVariant.label, label: 'EN DIRECT', color: YkColors.error),
                      SizedBox(width: YkSpacing.xs),
                    ],
                    Expanded(
                      child: Text(seance.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: YkTypography.label(context)),
                    ),
                  ],
                ),
                SizedBox(height: YkSpacing.xxs),
                Text(
                  enCours ? 'Avec ${seance.animateur.nom}' : 'Programmé $quand',
                  style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          SizedBox(width: YkSpacing.xs),
          if (enCours || seance.estAnimateur)
            YkButton(
              label: enCours ? 'Rejoindre' : 'Démarrer',
              size: YkButtonSize.sm,
              color: enCours ? YkColors.error : null,
              onPressed: onRejoindre,
            ),
          if (!enCours && peutAnnuler)
            YkIconButton(icon: Icons.close_rounded, label: 'Annuler ce direct', variant: YkIconButtonVariant.ghost, onPressed: onAnnuler),
        ],
      ),
    );
  }
}

/// État local de la feuille (pas de `setState` sous lib/features).
class _FormulaireEtat extends ChangeNotifier {
  bool maintenant = true;
  DateTime debut = DateTime.now().add(const Duration(hours: 1));
  bool enCours = false;
  String? erreur;

  void maj(VoidCallback f) {
    f();
    notifyListeners();
  }
}

class _FormulaireDirect extends StatefulWidget {
  const _FormulaireDirect({required this.onValider});

  final Future<(SeanceDirect?, String?)> Function(String titre, DateTime? debut) onValider;

  @override
  State<_FormulaireDirect> createState() => _FormulaireDirectState();
}

class _FormulaireDirectState extends State<_FormulaireDirect> {
  final _titre = TextEditingController();
  final _etat = _FormulaireEtat();

  @override
  void dispose() {
    _titre.dispose();
    _etat.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    final titre = _titre.text.trim();
    if (titre.isEmpty) {
      _etat.maj(() => _etat.erreur = 'Donnez un titre au direct.');
      return;
    }
    if (!_etat.maintenant && _etat.debut.isBefore(DateTime.now())) {
      _etat.maj(() => _etat.erreur = 'Choisissez une date à venir.');
      return;
    }
    _etat.maj(() {
      _etat.enCours = true;
      _etat.erreur = null;
    });
    final (seance, erreur) = await widget.onValider(titre, _etat.maintenant ? null : _etat.debut);
    if (!mounted) return;
    if (erreur != null || seance == null) {
      _etat.maj(() {
        _etat.enCours = false;
        _etat.erreur = erreur;
      });
      return;
    }
    if (_etat.maintenant) {
      Navigator.of(context).pop(seance);
      return;
    }
    Navigator.of(context).pop();
    YkSnack.success(context, 'Direct programmé : il s’ouvrira à l’heure et les apprenants seront prévenus.');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _etat,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YkTextField(controller: _titre, label: 'Titre', hint: 'Ex. : Révision du chapitre 3'),
          SizedBox(height: YkSpacing.md),
          YkSegmented<bool>(
            segments: const [
              YkSegment(value: true, label: 'Maintenant', icon: Icons.sensors_rounded),
              YkSegment(value: false, label: 'Programmer', icon: Icons.event_rounded),
            ],
            selected: _etat.maintenant,
            onChanged: (v) => _etat.maj(() => _etat.maintenant = v),
          ),
          if (!_etat.maintenant) ...[
            SizedBox(height: YkSpacing.md),
            YkDateTimePicker(
              mode: YkDateTimePickerMode.dateTime,
              label: 'Date et heure',
              value: _etat.debut,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 90)),
              onChanged: (d) => _etat.maj(() => _etat.debut = d),
            ),
            SizedBox(height: YkSpacing.xs),
            Text(
              'Le direct s’ouvrira automatiquement à l’heure prévue et les apprenants du cours seront notifiés.',
              style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
            ),
          ],
          if (_etat.erreur != null) ...[
            SizedBox(height: YkSpacing.sm),
            Text(_etat.erreur!, style: YkTypography.bodySm(context).copyWith(color: YkColors.error)),
          ],
          SizedBox(height: YkSpacing.lg),
          YkButton(
            label: _etat.maintenant ? 'Créer le direct' : 'Programmer',
            icon: Icons.check_rounded,
            isLoading: _etat.enCours,
            onPressed: _valider,
          ),
        ],
      ),
    );
  }
}
