// lib/features/comptes/presentation/changer_niveau_page.dart
//
// « Changer de niveau » (Paramètres, apprenants) : crée un NOUVEAU compte au
// niveau choisi, lié à l'actuel. Repris de l'actuel : e-mail, téléphone et
// mot de passe (partagés par tous les comptes liés). Informations de base
// modifiables ici (appliquées à tous les comptes liés) ; nom d'utilisateur
// redemandé (unique). L'ancien compte reste intact et accessible : à la
// connexion par e-mail ou téléphone, l'apprenant choisit son compte.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/repositories/formation_repository.dart';
import 'package:yeki/widgets/ecole_field.dart';

class _ChangerNiveauController extends ChangeNotifier {
  final _auth = AuthRepository();
  final _formation = FormationRepository();

  bool chargement = true;
  String? erreurChargement;
  bool envoi = false;
  Map<String, String> erreurs = {};

  String niveauActuel = '';
  String email = '';
  String telephone = '';
  DateTime? dateNaissance;

  List<ParcoursOption> parcours = [];
  List<DepartementOption> departements = [];
  List<String> niveaux = [];
  bool chargementDepartements = false;
  bool chargementNiveaux = false;

  int? parcoursId;
  int? departementId;
  String? niveau;

  final usernameCtrl = TextEditingController();
  final nomCtrl = TextEditingController();
  final villeCtrl = TextEditingController();
  final ecoleCtrl = TextEditingController();

  _ChangerNiveauController() {
    // Le bouton « Créer » dépend du nom d'utilisateur saisi.
    usernameCtrl.addListener(notifyListeners);
  }

  Future<void> charger() async {
    chargement = true;
    erreurChargement = null;
    notifyListeners();
    try {
      final profil = await _auth.getCurrentUserRaw();
      final liste = await _formation.parcours(typeParcours: 'cursus');
      niveauActuel = profil['niveau']?.toString() ?? '';
      email = profil['email']?.toString() ?? '';
      telephone = profil['phone']?.toString() ?? '';
      nomCtrl.text = '${profil['first_name'] ?? ''} ${profil['last_name'] ?? ''}'.trim();
      villeCtrl.text = profil['ville']?.toString() ?? '';
      ecoleCtrl.text = profil['ecole']?.toString() ?? '';
      dateNaissance = DateTime.tryParse(profil['date_naissance']?.toString() ?? '');
      parcours = liste;
      // Parcours actuel présélectionné (on change le plus souvent de niveau
      // dans le même cursus).
      final actuel = liste.where((p) => p.nom == profil['cursus']?.toString());
      if (actuel.isNotEmpty) await choisirParcours(actuel.first.id);
    } on ApiException catch (e) {
      erreurChargement = e.message;
    } catch (_) {
      erreurChargement = 'Erreur réseau.';
    }
    chargement = false;
    notifyListeners();
  }

  Future<void> choisirParcours(int? id) async {
    parcoursId = id;
    departementId = null;
    niveau = null;
    departements = [];
    niveaux = [];
    if (id == null) {
      notifyListeners();
      return;
    }
    chargementDepartements = true;
    notifyListeners();
    try {
      departements = await _formation.departementsForParcours(id);
    } catch (_) {
      departements = [];
    }
    chargementDepartements = false;
    notifyListeners();
  }

  Future<void> choisirDepartement(int? id) async {
    departementId = id;
    niveau = null;
    niveaux = [];
    if (id == null) {
      notifyListeners();
      return;
    }
    chargementNiveaux = true;
    notifyListeners();
    try {
      final tous = await _formation.niveauxForDepartement(id);
      // Le nouveau niveau doit être différent de l'actuel.
      niveaux = tous.where((n) => n.trim().toLowerCase() != niveauActuel.trim().toLowerCase()).toList();
    } catch (_) {
      niveaux = [];
    }
    chargementNiveaux = false;
    notifyListeners();
  }

  void choisirNiveau(String? valeur) {
    niveau = valeur;
    notifyListeners();
  }

  void choisirDate(DateTime date) {
    dateNaissance = date;
    notifyListeners();
  }

  bool get pret =>
      usernameCtrl.text.trim().isNotEmpty && parcoursId != null && departementId != null && niveau != null && !envoi;

  /// `true` si le compte a été créé.
  Future<bool> creer() async {
    erreurs = {};
    envoi = true;
    notifyListeners();
    try {
      await _auth.changerNiveau(
        username: usernameCtrl.text.trim(),
        parcoursId: parcoursId!,
        departementId: departementId!,
        niveau: niveau!,
        name: nomCtrl.text.trim(),
        dateNaissance: dateNaissance,
        ville: villeCtrl.text.trim(),
        ecole: ecoleCtrl.text.trim(),
      );
      return true;
    } on ApiException catch (e) {
      erreurs = e.fields.map(
        (cle, valeur) => MapEntry(cle, valeur is List ? valeur.join(' ') : valeur.toString()),
      );
      if (erreurs.isEmpty) erreurs = {'_': e.message};
      return false;
    } catch (_) {
      erreurs = {'_': 'Erreur réseau.'};
      return false;
    } finally {
      envoi = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    usernameCtrl.dispose();
    nomCtrl.dispose();
    villeCtrl.dispose();
    ecoleCtrl.dispose();
    super.dispose();
  }
}

class ChangerNiveauPage extends StatefulWidget {
  const ChangerNiveauPage({super.key});

  @override
  State<ChangerNiveauPage> createState() => _ChangerNiveauPageState();
}

class _ChangerNiveauPageState extends State<ChangerNiveauPage> {
  final _c = _ChangerNiveauController();

  @override
  void initState() {
    super.initState();
    _c.charger();

  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Créer le compte « ${_c.niveau} »',
      message: 'Un nouveau compte va être créé à ce niveau. Votre compte actuel '
          '(${_c.niveauActuel}) est conservé avec toute sa progression.\n\n'
          'Vous serez ensuite redirigé vers la connexion : avec votre e-mail ou '
          'votre téléphone, vous choisirez le compte à utiliser.',
      confirmLabel: 'Créer le compte',
    );
    if (confirme != true || !mounted) return;
    if (!await _c.creer() || !mounted) return;
    await YkDialog.alert(
      context: context,
      title: 'Compte créé',
      message: 'Votre compte de niveau « ${_c.niveau} » est prêt. Connectez-vous et '
          'choisissez-le dans la liste de vos comptes.',
    );
    await authState.logout();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: const YkGradientAppBar(title: 'Changer de niveau'),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          if (_c.chargement) return const Center(child: CircularProgressIndicator());
          if (_c.erreurChargement != null) {
            return YkErrorState(message: _c.erreurChargement!, onRetry: _c.charger);
          }
          return _formulaire(context);
        },
      ),
    );
  }

  Widget _formulaire(BuildContext context) {
    final secondaire = YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context));
    return ListView(
      padding: EdgeInsets.all(YkSpacing.md),
      children: [
        YkCard(
          variant: YkCardVariant.tinted,
          child: Text(
            'Niveau actuel : ${_c.niveauActuel.isEmpty ? 'non défini' : _c.niveauActuel}. '
            'Le nouveau compte garde votre e-mail, votre téléphone et votre mot de '
            'passe ; vos informations personnelles restent les mêmes sur tous vos comptes.',
            style: secondaire,
          ),
        ),
        SizedBox(height: YkSpacing.lg),
        YkSection(
          title: 'Nouveau niveau',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YkDropdown<int>(
                label: 'Parcours',
                value: _c.parcoursId,
                items: [for (final p in _c.parcours) YkDropdownItem(value: p.id, label: p.nom)],
                onChanged: _c.choisirParcours,
              ),
              SizedBox(height: YkSpacing.sm),
              YkDropdown<int>(
                label: 'Département',
                value: _c.departementId,
                isLoading: _c.chargementDepartements,
                emptyMessage: 'Choisissez d’abord un parcours',
                items: [for (final d in _c.departements) YkDropdownItem(value: d.id, label: d.nom)],
                onChanged: _c.choisirDepartement,
              ),
              SizedBox(height: YkSpacing.sm),
              YkDropdown<String>(
                label: 'Niveau',
                value: _c.niveau,
                isLoading: _c.chargementNiveaux,
                emptyMessage: 'Aucun autre niveau dans ce département',
                items: [for (final n in _c.niveaux) YkDropdownItem(value: n, label: n)],
                onChanged: _c.choisirNiveau,
              ),
              if (_c.erreurs['niveau'] != null || _c.erreurs['departement'] != null) ...[
                SizedBox(height: YkSpacing.xs),
                Text(
                  _c.erreurs['niveau'] ?? _c.erreurs['departement']!,
                  style: YkTypography.caption(context).copyWith(color: YkColors.error),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: YkSpacing.lg),
        YkSection(
          title: 'Nouveau compte',
          subtitle: 'Le nom d’utilisateur doit être unique.',
          child: YkTextField(
            controller: _c.usernameCtrl,
            label: "Nom d'utilisateur",
            prefixIcon: Icons.alternate_email_rounded,
            errorText: _c.erreurs['username'],
          ),
        ),
        SizedBox(height: YkSpacing.lg),
        YkSection(
          title: 'Informations de base',
          subtitle: 'Modifiables ; appliquées à tous vos comptes, sauf l’école.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YkTextField(
                controller: _c.nomCtrl,
                label: 'Nom complet',
                prefixIcon: Icons.person_outline_rounded,
                errorText: _c.erreurs['name'],
              ),
              SizedBox(height: YkSpacing.sm),
              YkDateTimePicker(
                mode: YkDateTimePickerMode.date,
                label: 'Date de naissance',
                value: _c.dateNaissance,
                lastDate: DateTime.now(),
                onChanged: _c.choisirDate,
              ),
              SizedBox(height: YkSpacing.sm),
              YkTextField(controller: _c.villeCtrl, label: 'Ville', prefixIcon: Icons.location_on_outlined),
              SizedBox(height: YkSpacing.sm),
              EcoleField(
                controller: _c.ecoleCtrl,
                niveau: () => _c.niveau,
                helper: 'Propre à ce nouveau compte.',
                errorText: _c.erreurs['ecole'],
              ),
              SizedBox(height: YkSpacing.sm),
              Text(
                [
                  if (_c.email.isNotEmpty) 'E-mail : ${_c.email}',
                  if (_c.telephone.isNotEmpty) 'Téléphone : ${_c.telephone}',
                ].join('\n'),
                style: secondaire,
              ),
            ],
          ),
        ),
        if (_c.erreurs['_'] != null) ...[
          SizedBox(height: YkSpacing.md),
          Text(_c.erreurs['_']!, style: YkTypography.bodySm(context).copyWith(color: YkColors.error)),
        ],
        SizedBox(height: YkSpacing.lg),
        YkButton(
          label: 'Créer mon compte de ce niveau',
          icon: Icons.check_rounded,
          isLoading: _c.envoi,
          isEnabled: _c.pret,
          onPressed: _valider,
        ),
        SizedBox(height: YkSpacing.lg),
      ],
    );
  }
}
