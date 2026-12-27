// lib/views/pages/apprenants/settings_page.dart
//
// Refondu en P11.8 (rituel P5.0) : bascule vers `AuthRepository` (plus de
// `http` brut) et les tokens/composants `Yk*` — `YkDialog.confirm`
// remplace 2 `AlertDialog` quasi identiques faits main.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/i18n/langue.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/core/router/route_names.dart';
import 'package:yeki/features/comptes/presentation/comptes_lies_actions.dart';
import 'package:yeki/repositories/auth_repository.dart';
import 'package:yeki/services/securite_connexion.dart';
import 'package:yeki/widgets/documents_legaux.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _repo = AuthRepository();
  bool _notifEnabled = true;
  bool _biometry = false;
  bool _bioDisponible = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _chargerParametres();
  }

  Future<void> _chargerParametres() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _notifEnabled = prefs.getBool('notifications_enabled') ?? true;
    });
    final active = await SecuriteConnexion.biometrieActivee();
    final disponible = await SecuriteConnexion.biometrieDisponible();
    if (mounted) setState(() { _biometry = active; _bioDisponible = disponible; });
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {}
  }

  Future<void> _sauvegarderParametres() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', _notifEnabled);
  }

  /// Active la connexion par empreinte : empreinte reconnue, puis mot de
  /// passe vérifié auprès du serveur et gardé dans le stockage chiffré.
  Future<void> _basculerBiometrie(bool activer) async {
    if (!activer) {
      await SecuriteConnexion.desactiverBiometrie();
      if (mounted) setState(() => _biometry = false);
      return;
    }
    if (!_bioDisponible) {
      YkSnack.error(context, 'Aucune empreinte ni aucun visage enregistré sur ce téléphone.');
      return;
    }
    if (!await SecuriteConnexion.authentifier('Activez la connexion par empreinte') || !mounted) return;
    final mdpCtrl = TextEditingController();
    final valide = await YkSheet.show<bool>(
      context: context,
      title: 'Confirmer votre mot de passe',
      bodyBuilder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Votre mot de passe sera gardé chiffré sur ce téléphone et utilisé seulement après votre empreinte.',
            style: YkTypography.bodySm(ctx).copyWith(color: YkColors.textSecondary(ctx)),
          ),
          SizedBox(height: YkSpacing.sm),
          YkTextField(controller: mdpCtrl, label: 'Mot de passe', type: YkTextFieldType.password, autofocus: true),
        ],
      ),
      actionsBuilder: (ctx) => [YkButton(label: 'Activer', onPressed: () => Navigator.pop(ctx, true))],
    );
    final motDePasse = mdpCtrl.text;
    mdpCtrl.dispose();
    if (valide != true || motDePasse.isEmpty || !mounted) return;
    try {
      final username = (await _repo.getCurrentUser()).username;
      await _repo.login(identifiant: username, password: motDePasse);
      await SecuriteConnexion.activerBiometrie(username, motDePasse);
      if (!mounted) return;
      setState(() => _biometry = true);
      YkSnack.success(context, 'Connexion par empreinte activée.');
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.statusCode == 400 ? 'Mot de passe incorrect.' : e.message);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'Erreur réseau.');
    }
  }

  Future<void> _choisirLangue() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: YkColors.surface(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(YkRadius.xl))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(YkSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr(ctx, 'Choisir la langue'), style: YkTypography.h4(ctx).copyWith(color: YkColors.textPrimary(ctx))),
              SizedBox(height: YkSpacing.sm),
              for (final code in LangueApp.codes)
                Padding(
                  padding: EdgeInsets.only(bottom: YkSpacing.xs),
                  child: YkCard(
                    onTap: () => Navigator.of(ctx).pop(code),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            LangueApp.nom(code),
                            style: YkTypography.bodyMd(ctx).copyWith(color: YkColors.textPrimary(ctx), fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (code == LangueApp.courante.value) Icon(Icons.check_rounded, color: YkColors.accent(ctx)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (choix != null) await LangueApp.choisir(choix);
  }

  Future<void> _confirmerDeconnexion() async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Déconnexion',
      message: 'Souhaitez-vous vraiment vous déconnecter ?',
      confirmLabel: 'Se déconnecter',
      variant: YkDialogVariant.destructive,
    );
    if (confirme == true) await authState.logout();
  }

  Future<void> _confirmerSuppression() async {
    final confirme = await YkDialog.confirm(
      context: context,
      title: 'Supprimer le compte',
      message: 'Cette action est irréversible. Toutes vos données seront perdues.',
      confirmLabel: 'Supprimer',
      variant: YkDialogVariant.destructive,
    );
    if (confirme != true) return;

    try {
      await _repo.deleteAccount();
      await SecuriteConnexion.desactiverBiometrie();
      if (mounted) await authState.clearSession();
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'Erreur réseau.');
    }
  }

  Future<void> _changerMotDePasse(String ancien, String nouveau, String confirmation) async {
    if (nouveau != confirmation) {
      YkSnack.error(context, 'Les mots de passe ne correspondent pas.');
      return;
    }
    if (nouveau.length < 8) {
      YkSnack.error(context, 'Le mot de passe doit contenir au moins 8 caractères.');
      return;
    }
    try {
      // Connexion par empreinte : nom d'utilisateur lu AVANT le changement
      // (l'ancien jeton est ensuite révoqué), mot de passe gardé mis à jour.
      String? username;
      if (await SecuriteConnexion.biometrieActivee()) {
        try {
          username = (await _repo.getCurrentUser()).username;
        } catch (_) {}
      }
      final nouveauToken = await _repo.changePassword(oldPassword: ancien, newPassword: nouveau);
      if (username != null) await SecuriteConnexion.enregistrerIdentifiants(username, nouveau);
      if (!mounted) return;
      YkSnack.success(context, 'Mot de passe modifié avec succès !');
      if (nouveauToken != null) {
        // Ancien token révoqué par le serveur : la session locale (stockage
        // sécurisé compris) passe sur le nouveau.
        await authState.login(token: nouveauToken, role: authState.value.role ?? '');
      }
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    } catch (_) {
      if (mounted) YkSnack.error(context, 'Erreur réseau.');
    }
  }

  void _ouvrirChangerMdpSheet() {
    final ancienCtrl = TextEditingController();
    final nouveauCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    YkSheet.show<void>(
      context: context,
      title: 'Changer le mot de passe',
      bodyBuilder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          YkTextField(controller: ancienCtrl, label: 'Ancien mot de passe', type: YkTextFieldType.password),
          SizedBox(height: YkSpacing.sm),
          YkTextField(controller: nouveauCtrl, label: 'Nouveau mot de passe', type: YkTextFieldType.password),
          SizedBox(height: YkSpacing.sm),
          YkTextField(controller: confirmCtrl, label: 'Confirmer le nouveau', type: YkTextFieldType.password),
        ],
      ),
      actionsBuilder: (ctx) => [
        YkButton(
          label: 'Confirmer',
          onPressed: () => _changerMotDePasse(ancienCtrl.text, nouveauCtrl.text, confirmCtrl.text),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: const YkGradientAppBar(title: 'Paramètres'),
      body: ListView(
        padding: EdgeInsets.all(YkSpacing.md),
        children: [
          YkSection(
            title: 'Sécurité',
            child: _tuile(context, icon: Icons.lock_reset_rounded, titre: 'Changer le mot de passe', onTap: _ouvrirChangerMdpSheet),
          ),
          if (authState.value.role == 'apprenant') ...[
            SizedBox(height: YkSpacing.md),
            YkSection(
              title: 'Mon cursus',
              child: Column(
                children: [
                  _tuile(context, icon: Icons.account_tree_rounded, titre: 'Mes départements du cursus', onTap: () => context.pushNamed(AppRoute.monCursus)),
                  SizedBox(height: YkSpacing.xs),
                  _tuile(context, icon: Icons.trending_up_rounded, titre: 'Changer de niveau', onTap: () => context.pushNamed(AppRoute.changerNiveau)),
                  SizedBox(height: YkSpacing.xs),
                  _tuile(context, icon: Icons.switch_account_rounded, titre: 'Changer de compte', onTap: () => ouvrirChangementDeCompte(context)),
                ],
              ),
            ),
          ],
          if ((authState.value.role ?? '').startsWith('enseignant') || authState.value.role == 'admin') ...[
            SizedBox(height: YkSpacing.md),
            YkSection(
              title: 'Mes profils',
              child: Column(
                children: [
                  _tuile(context, icon: Icons.switch_account_rounded, titre: 'Changer de profil', onTap: () => ouvrirChangementDeCompte(context, enseignant: true)),
                  SizedBox(height: YkSpacing.xs),
                  _tuile(context, icon: Icons.person_add_alt_1_outlined, titre: 'Ajouter un profil enseignant', onTap: () => ajouterProfilEnseignant(context)),
                ],
              ),
            ),
          ],
          SizedBox(height: YkSpacing.md),
          YkSection(
            title: 'Notifications',
            child: _tuileInterrupteur(
              context,
              icon: Icons.notifications_rounded,
              titre: 'Notifications push',
              sousTitre: "Recevoir les alertes de l'app",
              valeur: _notifEnabled,
              onChanged: (v) {
                setState(() => _notifEnabled = v);
                _sauvegarderParametres();
              },
            ),
          ),
          SizedBox(height: YkSpacing.md),
          YkSection(
            title: 'Préférences',
            child: Column(
              children: [
                _tuile(context, icon: Icons.language_rounded, titre: 'Langue', trailing: Text(LangueApp.nom(LangueApp.courante.value), style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context))), onTap: _choisirLangue),
                // Pas de capteur d'empreinte sur la version web.
                if (!kIsWeb) ...[
                  SizedBox(height: YkSpacing.xs),
                  _tuileInterrupteur(
                    context,
                    icon: Icons.fingerprint_rounded,
                    titre: 'Biométrie',
                    sousTitre: _bioDisponible
                        ? 'Connexion par empreinte / Face ID'
                        : 'Aucune empreinte enregistrée sur ce téléphone',
                    valeur: _biometry,
                    onChanged: _basculerBiometrie,
                  ),
                ],
                SizedBox(height: YkSpacing.xs),
                _tuile(context, icon: Icons.replay_rounded, titre: "Revoir l'introduction", onTap: () => context.goNamed(AppRoute.onboarding)),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.md),
          YkSection(
            title: 'Informations légales',
            child: Column(
              children: [
                _tuile(context, icon: Icons.gavel_rounded, titre: "Conditions d'utilisation", onTap: () => DocumentsLegaux.ouvrir(context, DocumentsLegaux.conditions)),
                SizedBox(height: YkSpacing.xs),
                _tuile(context, icon: Icons.privacy_tip_rounded, titre: 'Politique de confidentialité', onTap: () => DocumentsLegaux.ouvrir(context, DocumentsLegaux.confidentialite)),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.md),
          YkSection(
            title: 'Compte',
            child: Column(
              children: [
                _tuile(context, icon: Icons.logout_rounded, titre: 'Se déconnecter', onTap: _confirmerDeconnexion),
                SizedBox(height: YkSpacing.xs),
                _tuile(context, icon: Icons.delete_forever_rounded, titre: 'Supprimer mon compte', couleurTitre: YkColors.error, onTap: _confirmerSuppression),
              ],
            ),
          ),
          SizedBox(height: YkSpacing.lg),
          Center(child: Text(_version.isEmpty ? 'Yéki' : 'Yéki v$_version', style: YkTypography.caption(context).copyWith(color: YkColors.textTertiary(context)))),
        ],
      ),
    );
  }

  Widget _tuile(BuildContext context, {required IconData icon, required String titre, Color? couleurTitre, Widget? trailing, required VoidCallback onTap}) {
    return YkCard(
      onTap: onTap,
      child: Row(
        children: [
          YkIconTile(icon: icon, color: YkColors.accent(context)),
          SizedBox(width: YkSpacing.sm),
          Expanded(child: Text(tr(context, titre), maxLines: 2, overflow: TextOverflow.ellipsis, style: YkTypography.bodyMd(context).copyWith(color: couleurTitre ?? YkColors.textPrimary(context), fontWeight: FontWeight.w600))),
          trailing ?? Icon(Icons.chevron_right_rounded, size: 18, color: YkColors.textTertiary(context)),
        ],
      ),
    );
  }

  Widget _tuileInterrupteur(BuildContext context, {required IconData icon, required String titre, required String sousTitre, required bool valeur, required ValueChanged<bool> onChanged}) {
    return YkCard(
      child: Row(
        children: [
          YkIconTile(icon: icon, color: YkColors.accent(context)),
          SizedBox(width: YkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(context, titre), style: YkTypography.bodyMd(context).copyWith(color: YkColors.textPrimary(context), fontWeight: FontWeight.w600)),
                Text(tr(context, sousTitre), style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context))),
              ],
            ),
          ),
          Switch(value: valeur, onChanged: onChanged, activeTrackColor: YkColors.accent(context)),
        ],
      ),
    );
  }
}
