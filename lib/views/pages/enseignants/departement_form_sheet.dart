// lib/views/pages/enseignants/departement_form_sheet.dart
//
// Formulaire création/modification de département, extrait de
// `enseignant_admin_dashboard_page.dart` (P11.5, rituel P5.0) : les deux
// anciennes méthodes `_creerDepartement`/`_modifierDepartement`
// dupliquaient ~90% des mêmes champs conditionnels par type de parcours
// (prépa concours / formation métier / formation classique) — unifiées
// ici en un seul formulaire piloté par [existant] (`null` = création).

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:intl/intl.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/utils/cycles_departement.dart';
import 'package:yeki/repositories/dashboard_repository.dart';
import 'package:yeki/repositories/formation_repository.dart';

void ouvrirDepartementForm({
  required BuildContext context,
  required String typeParcours,
  required int idParcours,
  required String nomParcours,
  Map<String, dynamic>? existant,
  required VoidCallback onSuccess,
}) {
  final repo = DashboardRepository();
  final estModification = existant != null;
  final d = existant ?? const <String, dynamic>{};

  final nomCtrl = TextEditingController(text: d['nom'] ?? '');
  final descCtrl = TextEditingController(text: d['description'] ?? '');
  // `prix`/`prix_presentiel` (legacy, accès one-shot au catalogue) ne sont
  // PLUS modifiables depuis ce formulaire — analyse confirmée : ils ne
  // pilotent ni le Premium ni l'accès réel une fois `prix_mensuel`/
  // `prix_annuel` renseignés, ne servent plus qu'à l'étiquette catalogue
  // (voir `formations_pages.dart`/`concours_pages.dart`), et leur
  // présence ici laissait croire à tort qu'ils fixaient l'accès Premium.
  // Champs backend/API/données INCHANGÉS (aucune perte, règle 5) — retrait
  // du formulaire uniquement.
  // Rectification modèle économique : l'abonnement Premium est désormais
  // PROPRE À CE DÉPARTEMENT — ces 2 champs existaient déjà côté backend
  // (P9.1) mais n'avaient jusqu'ici AUCUN formulaire pour les fixer, donc
  // toujours à 0 en pratique. Tant qu'ils restent à 0, aucun apprenant ne
  // peut s'abonner à ce département (`StatutAbonnementView.disponible`).
  final prixMensuelCtrl = TextEditingController(text: (d['prix_mensuel'] ?? 0).toString());
  final prixAnnuelCtrl = TextEditingController(text: (d['prix_annuel'] ?? 0).toString());
  final nomConcoursCtrl = TextEditingController(text: d['nom_concours'] ?? '');
  final organismeCtrl = TextEditingController(text: d['organisme_concours'] ?? '');
  final dateLimiteCtrl = TextEditingController(text: d['date_limite_inscription']?.toString() ?? '');
  final dateExamenCtrl = TextEditingController(text: d['date_examen']?.toString() ?? '');
  final arreteCtrl = TextEditingController(text: d['arrete_ministeriel'] ?? '');
  final placesCtrl = TextEditingController(text: (d['places_disponibles'] ?? '').toString());
  final debouchesCtrl = TextEditingController(text: d['debouches'] ?? '');
  // Formation hybride : abonnement aux cours en présentiel, annuel et
  // mensuel, comme pour les cours en ligne. Proposé à l'apprenant seul ou
  // avec les cours en ligne ; seul le paiement en ligne débloque le contenu
  // en ligne. (La durée de la formation n'est plus saisie : c'est la
  // période du cycle.)
  final prixPresentielAnnuelCtrl = TextEditingController(text: (d['prix_presentiel_annuel'] ?? 0).toString());
  final prixPresentielMensuelCtrl = TextEditingController(text: (d['prix_presentiel_mensuel'] ?? 0).toString());
  // Forfaits cycle (en ligne et présentiel) : distincts de l'année quand le
  // cycle dure moins de 12 mois ; un cycle de 12 mois est une année.
  final prixCycleCtrl = TextEditingController(text: (d['prix_cycle'] ?? 0).toString());
  final prixPresentielCycleCtrl = TextEditingController(text: (d['prix_presentiel_cycle'] ?? 0).toString());
  final certificatCtrl = TextEditingController(text: d['certificat_delivre'] ?? '');
  final prerequisCtrl = TextEditingController(text: d['prerequis'] ?? '');
  final objectifsCtrl = TextEditingController(text: d['objectifs'] ?? '');
  final domaineCtrl = TextEditingController(text: d['domaine'] ?? '');
  final villeCtrl = TextEditingController(text: d['ville'] ?? '');

  List<String> niveauxSelectionnes = () {
    final niveaux = d['niveaux_accessibles'];
    if (niveaux is List) return List<String>.from(niveaux);
    if (niveaux is String) return niveaux.split(',').map((n) => n.trim()).where((n) => n.isNotEmpty).toList();
    return <String>[];
  }();
  // Sous-niveaux d'une formation (métier ou classique) : propres à ce
  // département ; l'apprenant en choisit un et ne voit que ses cours.
  final sousNiveaux = <String>[
    for (final s in (d['sous_niveaux'] as List? ?? const [])) s.toString(),
  ];
  final sousNiveauCtrl = TextEditingController();
  var estFormationMetier = d['est_formation_metier'] as bool? ?? false;
  var estFormationClassique = d['est_formation_classique'] as bool? ?? false;
  var accesRestreint = d['acces_restreint'] as bool? ?? false;
  var estCertifiante = d['est_certifiante'] as bool? ?? false;
  // Modèle du certificat (formation certifiante) : image déjà déposée ou
  // nouvelle image choisie, et hauteur du nom et des détails (0 = haut).
  final modeleUrl = d['modele_certificat_url'] as String?;
  Uint8List? modeleOctets;
  String? modeleNom;
  var positionNom = (d['certificat_position_nom'] as num?)?.toDouble() ?? 0.45;
  var positionDetails = (d['certificat_position_details'] as num?)?.toDouble() ?? 0.62;
  final positionsInitiales = (positionNom, positionDetails);
  var mode = d['mode'] as String? ?? 'hybride';
  // Cycles (abonnement et classement) : date de début, période du cycle en
  // mois, nombre de cycles par an (au plus 12 ÷ période) et placement. Les
  // dates de chaque cycle sont calculées (aperçu ici, référence côté
  // serveur : apps/formation/cycles.py). Le classement suit les cycles.
  final aujourdhui = DateTime.now();
  DateTime? cycleDebut = DateTime.tryParse(d['cycle_date_debut']?.toString() ?? '') ??
      (estModification ? null : DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day));
  var cycleDuree = (d['cycle_duree_mois'] as int?) ?? (d['periode'] as int?)?.clamp(1, 12).toInt() ?? 12;
  var cycleNombre = ((d['cycle_nombre'] as int?) ?? 1).clamp(1, nombreMaxCycles(cycleDuree)).toInt();
  var cyclePlacement = d['cycle_placement'] as String? ?? kPlacementSuite;
  var niveauFormation = d['niveau_formation'] as String? ?? 'debutant';
  /// `null` pendant le chargement.
  final niveauxDisponibles = ValueNotifier<List<String>?>(null);
  var niveauxFormationDisponibles = <NiveauFormation>[];
  var envoi = false;

  final titre = estModification
      ? 'Modifier le département'
      : (typeParcours == 'prepa' ? 'Créer un concours' : (typeParcours == 'formation' ? 'Créer une formation' : 'Créer un département'));

  // Tous les niveaux de la plateforme (6ème → Master 2, séries comprises) :
  // seuls les apprenants d'un niveau de cette liste verront le département.
  FormationRepository()
      .niveaux()
      .then((n) => niveauxDisponibles.value = n)
      .catchError((_) => niveauxDisponibles.value = const <String>[]);
  FormationRepository().niveauxFormation().then((n) => niveauxFormationDisponibles = n).catchError((_) => <NiveauFormation>[]);

  /// Forfaits présentiel proposés partout, sauf formation 100 % à distance.
  bool offrePresentiel() => !(typeParcours == 'formation' && mode == 'distance');

  /// Un cycle de 12 mois est une année : pas de forfait cycle distinct.
  bool cycleDistinct() => cycleDuree < 12;

  int prix(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Future<void> soumettre(BuildContext ctx, StateSetter setS) async {
    final manquants = [
      if (nomCtrl.text.trim().isEmpty) 'le nom',
      if (cycleDebut == null) 'la date de début du cycle',
      if (prixMensuelCtrl.text.trim().isEmpty) 'le prix du forfait mois en ligne',
      if (cycleDistinct() && prixCycleCtrl.text.trim().isEmpty) 'le prix du forfait cycle en ligne',
      if (prixAnnuelCtrl.text.trim().isEmpty) 'le prix du forfait année en ligne',
      if (typeParcours == 'formation' && !estFormationMetier && !estFormationClassique) 'le type de formation',
      if (typeParcours == 'formation' && estCertifiante && modeleUrl == null && modeleOctets == null)
        'le modèle du certificat',
    ];
    if (manquants.isNotEmpty) {
      YkSnack.error(context, 'Champs obligatoires manquants : ${manquants.join(', ')}.');
      return;
    }
    setS(() => envoi = true);

    final donnees = <String, dynamic>{
      'nom': nomCtrl.text.trim(),
      'description': descCtrl.text.trim(),
      'prix_mensuel': prix(prixMensuelCtrl),
      'prix_annuel': prix(prixAnnuelCtrl),
      'prix_cycle': cycleDistinct() ? prix(prixCycleCtrl) : prix(prixAnnuelCtrl),
      // Forfaits présentiel : facultatifs (0 = non proposé), ne débloquent
      // rien dans l'application.
      'prix_presentiel_mensuel': offrePresentiel() ? prix(prixPresentielMensuelCtrl) : 0,
      'prix_presentiel_cycle': !offrePresentiel()
          ? 0
          : (cycleDistinct() ? prix(prixPresentielCycleCtrl) : prix(prixPresentielAnnuelCtrl)),
      'prix_presentiel_annuel': offrePresentiel() ? prix(prixPresentielAnnuelCtrl) : 0,
      'niveaux_accessibles': niveauxSelectionnes,
      'acces_restreint': accesRestreint,
      'mode': mode,
      'cycle_date_debut': DateFormat('yyyy-MM-dd').format(cycleDebut!),
      'cycle_duree_mois': cycleDuree,
      'cycle_nombre': cycleNombre,
      'cycle_placement': cycleNombre > 1 ? cyclePlacement : kPlacementSuite,
      // Compatibilité avec un serveur pas encore à jour.
      'periode': cycleDuree,
      if (!estModification) 'parcours_id': idParcours,
      if (!estModification) 'est_prepa_concours': typeParcours == 'prepa',
    };

    if (typeParcours == 'prepa') {
      donnees['nom_concours'] = nomConcoursCtrl.text.trim();
      donnees['organisme_concours'] = organismeCtrl.text.trim();
      if (dateLimiteCtrl.text.trim().isNotEmpty) donnees['date_limite_inscription'] = dateLimiteCtrl.text.trim();
      if (dateExamenCtrl.text.trim().isNotEmpty) donnees['date_examen'] = dateExamenCtrl.text.trim();
      donnees['arrete_ministeriel'] = arreteCtrl.text.trim();
      donnees['places_disponibles'] = int.tryParse(placesCtrl.text.trim()) ?? 0;
      donnees['debouches'] = debouchesCtrl.text.trim();
    }

    if (typeParcours == 'formation') {
      donnees['est_formation_metier'] = estFormationMetier;
      donnees['est_formation_classique'] = estFormationClassique;
      if (estFormationMetier) donnees['niveau_formation'] = niveauFormation;
      // La durée affichée au catalogue est celle du cycle.
      donnees['duree_formation'] = cycleDuree == 1 ? '1 mois' : '$cycleDuree mois';
      donnees['domaine'] = domaineCtrl.text.trim();
      donnees['ville'] = villeCtrl.text.trim();
      donnees['certificat_delivre'] = certificatCtrl.text.trim();
      donnees['objectifs'] = objectifsCtrl.text.trim();
      donnees['prerequis'] = prerequisCtrl.text.trim();
      donnees['est_certifiante'] = estCertifiante;
      donnees['sous_niveaux'] = (estFormationMetier || estFormationClassique) ? sousNiveaux : <String>[];
    }

    try {
      String? avertissement;
      int? id = d['id'] as int?;
      if (estModification) {
        await repo.modifierDepartement(id!, donnees);
      } else {
        id = (await repo.creerDepartement(donnees))['id'] as int?;
      }
      final modeleAEnvoyer = typeParcours == 'formation' &&
          estCertifiante &&
          (modeleOctets != null || (positionNom, positionDetails) != positionsInitiales);
      if (modeleAEnvoyer && id != null) {
        try {
          await repo.envoyerModeleCertificat(
            id,
            octets: modeleOctets,
            nomFichier: modeleNom,
            positionNom: positionNom,
            positionDetails: positionDetails,
          );
        } on ApiException catch (e) {
          avertissement = 'Formation enregistrée, mais le modèle du certificat a été refusé : ${e.message}';
        }
      }
      if (ctx.mounted) {
        Navigator.pop(ctx);
        if (avertissement != null) {
          YkSnack.error(context, avertissement);
        } else {
          YkSnack.success(context, estModification ? 'Département modifié !' : 'Département créé avec succès !');
        }
        onSuccess();
      }
    } on ApiException catch (e) {
      if (context.mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (context.mounted) YkSnack.error(context, 'Erreur réseau.');
    } finally {
      if (ctx.mounted) setS(() => envoi = false);
    }
  }

  Widget selecteurNiveaux(BuildContext ctx, StateSetter setS) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Niveaux accessibles', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
        SizedBox(height: YkSpacing.xs),
        // Seuls les apprenants dont le niveau figure dans la liste voient ce
        // département (aucun niveau = ouvert à tous).
        ValueListenableBuilder<List<String>?>(
          valueListenable: niveauxDisponibles,
          builder: (ctx, disponibles, _) {
            final restants = (disponibles ?? const <String>[]).where((n) => !niveauxSelectionnes.contains(n)).toList();
            if (disponibles != null && disponibles.isEmpty) {
              return Text(
                'Liste des niveaux indisponible : vérifiez votre connexion puis rouvrez le formulaire.',
                style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
              );
            }
            return YkDropdown<String>(
              label: 'Ajouter un niveau',
              isLoading: disponibles == null,
              emptyMessage: 'Tous les niveaux sont déjà ajoutés',
              value: null,
              items: [for (final n in restants) YkDropdownItem(value: n, label: n)],
              onChanged: (v) {
                if (v != null) setS(() => niveauxSelectionnes.add(v));
              },
            );
          },
        ),
        if (niveauxSelectionnes.isNotEmpty) ...[
          SizedBox(height: YkSpacing.xs),
          Wrap(
            spacing: YkSpacing.xs,
            runSpacing: YkSpacing.xs,
            children: [
              for (final n in niveauxSelectionnes)
                YkChip(label: n, variant: YkChipVariant.input, onDeleted: () => setS(() => niveauxSelectionnes.remove(n))),
            ],
          ),
        ] else
          Padding(
            padding: EdgeInsets.only(top: YkSpacing.xxs),
            child: Text(
              'Aucun niveau sélectionné → accessible à tous les niveaux.',
              style: YkTypography.caption(ctx).copyWith(color: YkColors.textTertiary(ctx)),
            ),
          ),
      ],
    );
  }

  Widget titreSection(BuildContext ctx, String texte) => Padding(
    padding: EdgeInsets.only(top: YkSpacing.md, bottom: YkSpacing.xs),
    child: Text(texte, style: YkTypography.h4(ctx).copyWith(color: YkColors.textPrimary(ctx))),
  );

  // ── Cycles et abonnement ────────────────────────────────────────────
  List<Widget> champsCycles(BuildContext ctx, StateSetter setS) {
    final maximum = nombreMaxCycles(cycleDuree);
    final placement = cycleNombre > 1 ? cyclePlacement : kPlacementSuite;
    final cycles = cycleDebut == null
        ? const <CycleDepartement>[]
        : calculerCycles(debut: cycleDebut!, dureeMois: cycleDuree, nombre: cycleNombre, placement: placement);
    final libelle = libelleForfaitCycle(cycleDuree);
    final format = DateFormat('d MMM yyyy', 'fr_FR');

    return [
      titreSection(ctx, 'Cycles'),
      Text(
        'Le classement est remis à zéro à la fin de chaque cycle. Les cycles recommencent chaque année.',
        style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
      ),
      SizedBox(height: YkSpacing.sm),
      YkDateTimePicker(
        mode: YkDateTimePickerMode.date,
        label: 'Date de début du cycle *',
        value: cycleDebut,
        firstDate: DateTime(aujourdhui.year - 1),
        lastDate: DateTime(aujourdhui.year + 2, 12, 31),
        onChanged: (v) => setS(() => cycleDebut = DateTime(v.year, v.month, v.day)),
      ),
      SizedBox(height: YkSpacing.sm),
      YkDropdown<int>(
        label: 'Période du cycle *',
        value: cycleDuree,
        items: [for (var m = 1; m <= 12; m++) YkDropdownItem(value: m, label: m == 1 ? '1 mois' : '$m mois')],
        onChanged: (v) => setS(() {
          cycleDuree = v ?? cycleDuree;
          // Le nombre de cycles ne peut jamais dépasser 12 ÷ période.
          cycleNombre = cycleNombre.clamp(1, nombreMaxCycles(cycleDuree)).toInt();
        }),
      ),
      SizedBox(height: YkSpacing.sm),
      YkDropdown<int>(
        label: 'Nombre de cycles par an * (maximum $maximum)',
        value: cycleNombre,
        items: [for (var n = 1; n <= maximum; n++) YkDropdownItem(value: n, label: n == 1 ? '1 cycle' : '$n cycles')],
        onChanged: (v) => setS(() => cycleNombre = v ?? cycleNombre),
      ),
      if (cycleNombre > 1) ...[
        SizedBox(height: YkSpacing.sm),
        Text('Placement des cycles *', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
        SizedBox(height: YkSpacing.xs),
        Row(
          children: [
            Expanded(
              child: YkChip(
                label: 'À la suite',
                variant: YkChipVariant.filter,
                selected: cyclePlacement == kPlacementSuite,
                onPressed: () => setS(() => cyclePlacement = kPlacementSuite),
              ),
            ),
            SizedBox(width: YkSpacing.xs),
            Expanded(
              child: YkChip(
                label: "Répartis sur l'année",
                variant: YkChipVariant.filter,
                selected: cyclePlacement == kPlacementRepartis,
                onPressed: () => setS(() => cyclePlacement = kPlacementRepartis),
              ),
            ),
          ],
        ),
      ],
      if (cycles.isNotEmpty) ...[
        SizedBox(height: YkSpacing.sm),
        YkCard(
          variant: YkCardVariant.filled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Dates calculées', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
              SizedBox(height: YkSpacing.xs),
              for (final c in cycles)
                Padding(
                  padding: EdgeInsets.only(top: YkSpacing.xxs),
                  child: Text(
                    'Cycle ${c.numero} : du ${format.format(c.debut)} au ${format.format(c.dernierJour)}',
                    style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
                  ),
                ),
            ],
          ),
        ),
      ],
      titreSection(ctx, 'Forfaits en ligne'),
      Text(
        cycleDistinct()
            ? 'Seuls les forfaits en ligne débloquent les cours dans l’application. Le forfait cycle donne les '
                  'contenus pendant 1 an, mais le forum et les devoirs seulement jusqu’à la fin du cycle payé.'
            : 'Seuls les forfaits en ligne débloquent les cours dans l’application. Le cycle dure un an : '
                  'le forfait cycle est le forfait année.',
        style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
      ),
      SizedBox(height: YkSpacing.sm),
      YkTextField(
        controller: prixMensuelCtrl,
        label: 'Forfait mois (FCFA) *',
        type: YkTextFieldType.number,
        hint: 'Valable 30 jours · 0 = indisponible',
      ),
      if (cycleDistinct()) ...[
        SizedBox(height: YkSpacing.sm),
        YkTextField(
          controller: prixCycleCtrl,
          label: '$libelle (FCFA) *',
          type: YkTextFieldType.number,
          hint: 'Forum et devoirs jusqu’à la fin du cycle · 0 = indisponible',
        ),
      ],
      SizedBox(height: YkSpacing.sm),
      YkTextField(
        controller: prixAnnuelCtrl,
        label: 'Forfait année (FCFA) *',
        type: YkTextFieldType.number,
        hint: 'Tout pendant 1 an (365 jours) · 0 = indisponible',
      ),
      if (offrePresentiel()) ...[
        titreSection(ctx, 'Forfaits présentiel'),
        Text(
          'Facultatifs (0 = non proposé). Payables seuls ou avec un forfait en ligne (total calculé '
          'automatiquement) ; ils ne débloquent rien dans l’application.',
          style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
        ),
        SizedBox(height: YkSpacing.sm),
        YkTextField(
          controller: prixPresentielMensuelCtrl,
          label: 'Présentiel par mois (FCFA)',
          type: YkTextFieldType.number,
          hint: '0 = non proposé',
        ),
        if (cycleDistinct()) ...[
          SizedBox(height: YkSpacing.sm),
          YkTextField(
            controller: prixPresentielCycleCtrl,
            label: 'Présentiel par cycle (FCFA)',
            type: YkTextFieldType.number,
            hint: '0 = non proposé',
          ),
        ],
        SizedBox(height: YkSpacing.sm),
        YkTextField(
          controller: prixPresentielAnnuelCtrl,
          label: 'Présentiel par an (FCFA)',
          type: YkTextFieldType.number,
          hint: '0 = non proposé',
        ),
      ],
    ];
  }

  List<Widget> champsPrepa(BuildContext ctx) => [
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: nomConcoursCtrl, label: 'Nom du concours', hint: 'Ex : ENS, Polytechnique…'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: organismeCtrl, label: 'Organisme', hint: 'Ex : MINESUP, ENS…'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: dateLimiteCtrl, label: 'Date limite inscription', hint: 'AAAA-MM-JJ'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: dateExamenCtrl, label: "Date de l'examen", hint: 'AAAA-MM-JJ'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: arreteCtrl, label: 'Arrêté ministériel', hint: 'Référence'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: placesCtrl, label: 'Places disponibles', type: YkTextFieldType.number, hint: '0 = illimité'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: debouchesCtrl, label: 'Débouchés', type: YkTextFieldType.multiline, maxLines: 2),
  ];

  Future<void> choisirModele(StateSetter setS) async {
    final choix = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final fichier = choix?.files.single;
    if (fichier?.bytes == null) return;
    if (fichier!.size > 8 * 1024 * 1024) {
      if (context.mounted) YkSnack.error(context, 'Le modèle ne doit pas dépasser 8 Mo.');
      return;
    }
    setS(() {
      modeleOctets = fichier.bytes;
      modeleNom = fichier.name;
    });
  }

  /// Aperçu du modèle avec l'emplacement du nom et des détails, tels qu'ils
  /// seront écrits sur le certificat de chaque apprenant.
  List<Widget> champCertificat(BuildContext ctx, StateSetter setS) {
    final octets = modeleOctets;
    final Widget? image = octets != null
        ? Image.memory(octets, fit: BoxFit.contain)
        : (modeleUrl != null ? Image.network(modeleUrl, fit: BoxFit.contain) : null);
    Widget repere(double hauteur, String texte, TextStyle style) => Positioned.fill(
      child: Align(
        alignment: Alignment(0, hauteur * 2 - 1),
        child: YkCard(
          variant: YkCardVariant.tinted,
          padding: EdgeInsets.symmetric(horizontal: YkSpacing.xs, vertical: YkSpacing.xxs),
          child: Text(texte, style: style),
        ),
      ),
    );
    return [
      SizedBox(height: YkSpacing.sm),
      Text('Modèle du certificat *', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
      SizedBox(height: YkSpacing.xxs),
      Text(
        'Image PNG ou JPG du certificat (au moins 800 pixels de large), avec les emplacements du nom et des '
        'détails laissés vides. À la fin de la formation, Yéki y écrit le nom de l’apprenant, puis la formation, '
        'la date et un numéro unique ; l’apprenant télécharge son certificat en PDF.',
        style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
      ),
      SizedBox(height: YkSpacing.sm),
      if (image != null) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(YkRadius.sm),
          child: Stack(
            children: [
              image,
              repere(positionNom, 'Nom de l’apprenant', YkTypography.label(ctx)),
              repere(positionDetails, 'Formation · date · N°', YkTypography.caption(ctx)),
            ],
          ),
        ),
        SizedBox(height: YkSpacing.sm),
        YkSlider(
          label: 'Hauteur du nom',
          value: positionNom,
          min: 0.05,
          max: 0.95,
          step: 0.01,
          valueFormatter: (v) => '${(v * 100).round()} %',
          onChanged: (v) => setS(() => positionNom = v),
        ),
        YkSlider(
          label: 'Hauteur des détails',
          value: positionDetails,
          min: 0.05,
          max: 0.95,
          step: 0.01,
          valueFormatter: (v) => '${(v * 100).round()} %',
          onChanged: (v) => setS(() => positionDetails = v),
        ),
      ],
      YkButton(
        label: image == null ? 'Choisir l’image du modèle' : 'Remplacer l’image',
        icon: Icons.workspace_premium_rounded,
        variant: YkButtonVariant.secondary,
        onPressed: () => choisirModele(setS),
      ),
    ];
  }

  void ajouterSousNiveau(StateSetter setS) {
    final texte = sousNiveauCtrl.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    sousNiveauCtrl.clear();
    if (texte.isEmpty) return;
    if (sousNiveaux.any((s) => s.toLowerCase() == texte.toLowerCase())) {
      YkSnack.error(context, '« $texte » est déjà dans la liste.');
      return;
    }
    if (sousNiveaux.length >= 30) {
      YkSnack.error(context, '30 sous-niveaux au maximum.');
      return;
    }
    setS(() => sousNiveaux.add(texte.length > 120 ? texte.substring(0, 120) : texte));
  }

  List<Widget> champSousNiveaux(BuildContext ctx, StateSetter setS) => [
    SizedBox(height: YkSpacing.sm),
    Text('Sous-niveaux', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
    SizedBox(height: YkSpacing.xxs),
    Text(
      'Facultatif. Tapez un sous-niveau puis Entrée (ex. : Groupe A, Module débutant). '
      'L\'apprenant choisira le sien avant d\'accéder aux cours, et chaque cours sera rattaché à un sous-niveau.',
      style: YkTypography.caption(ctx).copyWith(color: YkColors.textSecondary(ctx)),
    ),
    SizedBox(height: YkSpacing.xs),
    Row(
      children: [
        Expanded(
          child: YkTextField(
            controller: sousNiveauCtrl,
            label: 'Ajouter un sous-niveau',
            hint: 'Ex : Groupe A',
            onSubmitted: (_) => ajouterSousNiveau(setS),
          ),
        ),
        SizedBox(width: YkSpacing.xs),
        YkIconButton(
          icon: Icons.add_rounded,
          label: 'Ajouter le sous-niveau',
          onPressed: () => ajouterSousNiveau(setS),
        ),
      ],
    ),
    if (sousNiveaux.isNotEmpty) ...[
      SizedBox(height: YkSpacing.xs),
      Wrap(
        spacing: YkSpacing.xs,
        runSpacing: YkSpacing.xs,
        children: [
          for (final s in sousNiveaux)
            YkChip(label: s, variant: YkChipVariant.input, onDeleted: () => setS(() => sousNiveaux.remove(s))),
        ],
      ),
    ],
  ];

  List<Widget> champsFormation(BuildContext ctx, StateSetter setS) => [
    SizedBox(height: YkSpacing.sm),
    Text('Type de formation *', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
    SizedBox(height: YkSpacing.xs),
    Row(
      children: [
        Expanded(
          child: YkChip(label: 'Métier', variant: YkChipVariant.filter, selected: estFormationMetier, onPressed: () => setS(() {
            // Une formation est soit métier, soit classique.
            estFormationMetier = true;
            estFormationClassique = false;
          })),
        ),
        SizedBox(width: YkSpacing.xs),
        Expanded(
          child: YkChip(label: 'Classique', variant: YkChipVariant.filter, selected: estFormationClassique, onPressed: () => setS(() {
            estFormationClassique = true;
            estFormationMetier = false;
          })),
        ),
      ],
    ),
    if (estFormationMetier || estFormationClassique) ...champSousNiveaux(ctx, setS),
    if (estFormationMetier) ...[
      SizedBox(height: YkSpacing.sm),
      Text('Niveau de la formation', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
      SizedBox(height: YkSpacing.xs),
      Wrap(
        spacing: YkSpacing.xs,
        children: [
          for (final n in niveauxFormationDisponibles)
            YkChip(label: n.label, variant: YkChipVariant.filter, selected: niveauFormation == n.code, onPressed: () => setS(() => niveauFormation = n.code)),
        ],
      ),
    ],
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: domaineCtrl, label: 'Domaine', hint: 'Ex : Informatique, Finance…'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: villeCtrl, label: 'Ville', hint: 'Ex : Yaoundé, Douala…'),
    SizedBox(height: YkSpacing.sm),
    Text('Mode *', style: YkTypography.label(ctx).copyWith(color: YkColors.textPrimary(ctx))),
    SizedBox(height: YkSpacing.xs),
    Wrap(
      spacing: YkSpacing.xs,
      children: [
        for (final m in const {'hybride': 'Hybride', 'presentiel': 'Présentiel', 'distance': 'À distance'}.entries)
          YkChip(label: m.value, variant: YkChipVariant.filter, selected: mode == m.key, onPressed: () => setS(() => mode = m.key)),
      ],
    ),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: certificatCtrl, label: 'Certificat délivré', hint: 'Ex : Certificat Python…'),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: objectifsCtrl, label: 'Objectifs pédagogiques', type: YkTextFieldType.multiline, maxLines: 3),
    SizedBox(height: YkSpacing.sm),
    YkTextField(controller: prerequisCtrl, label: 'Prérequis', type: YkTextFieldType.multiline, maxLines: 2),
    SizedBox(height: YkSpacing.sm),
    SwitchListTile(
      value: estCertifiante,
      onChanged: (v) => setS(() => estCertifiante = v),
      title: const Text('Formation certifiante'),
      subtitle: const Text('Délivre un certificat reconnu à la fin'),
      contentPadding: EdgeInsets.zero,
    ),
    if (estCertifiante) ...champCertificat(ctx, setS),
  ];

  YkSheet.show<void>(
    context: context,
    title: titre,
    bodyBuilder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Parcours : $nomParcours', style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx))),
          SizedBox(height: YkSpacing.md),
          Text(
            'Les champs marqués d’une étoile (*) sont obligatoires.',
            style: YkTypography.caption(ctx).copyWith(color: YkColors.textTertiary(ctx)),
          ),
          SizedBox(height: YkSpacing.sm),
          YkTextField(
            controller: nomCtrl,
            label: 'Nom *',
            hint: typeParcours == 'prepa' ? 'Ex : Concours ENS' : 'Ex : Formation Développement Web',
          ),
          SizedBox(height: YkSpacing.sm),
          YkTextField(controller: descCtrl, label: 'Description', type: YkTextFieldType.multiline, maxLines: 3),
          ...champsCycles(ctx, setS),
          titreSection(ctx, 'Accès'),
          selecteurNiveaux(ctx, setS),
          SizedBox(height: YkSpacing.sm),
          SwitchListTile(
            value: accesRestreint,
            onChanged: (v) => setS(() => accesRestreint = v),
            title: const Text('Accès restreint'),
            subtitle: const Text("Les apprenants doivent demander l'accès"),
            contentPadding: EdgeInsets.zero,
          ),
          if (typeParcours == 'prepa') ...[titreSection(ctx, 'Concours'), ...champsPrepa(ctx)],
          if (typeParcours == 'formation') ...[titreSection(ctx, 'Formation'), ...champsFormation(ctx, setS)],
        ],
      ),
    ),
    actionsBuilder: (ctx) => [
      StatefulBuilder(
        builder: (ctx, setS) => YkButton(
          label: estModification ? 'Mettre à jour' : 'Créer',
          isLoading: envoi,
          onPressed: envoi ? null : () => soumettre(ctx, setS),
        ),
      ),
    ],
  );
}
