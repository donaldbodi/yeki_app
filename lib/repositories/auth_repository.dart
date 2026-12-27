import 'package:dio/dio.dart' show FormData, MultipartFile, Options;

import 'package:yeki/core/design/components/inputs/yk_file_upload.dart' show YkPickedFile;
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/models/auth_result.dart';
import 'package:yeki/models/compte_lie.dart';
import 'package:yeki/models/user_profile.dart';

/// Authentification. Tranche initiale volontairement non-exhaustive —
/// changePassword attend la migration de son écran.
class AuthRepository {
  final ApiClient _api;

  AuthRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  /// [compteId] : compte choisi quand l'identifiant (e-mail, téléphone)
  /// correspond à plusieurs comptes liés — voir `AuthResult.choixCompte`.
  Future<AuthResult> login({
    required String identifiant,
    required String password,
    int? compteId,
  }) async {
    final data = await _api.post(AccountsEndpoints.authLogin, data: {
      'identifier': identifiant,
      'password': password,
      if (compteId != null) 'compte_id': compteId,
    });
    return AuthResult.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Inscription (P5.4). `parcours`/`departementId`/`niveau` obligatoires
  /// côté backend pour `userType == 'apprenant'` (CDC_BACKEND §13.2) — non
  /// envoyés pour un enseignant. Réutilise `AuthResult` (même forme de
  /// réponse `{token, role}` que login) : le token n'est pas utilisé pour
  /// une auto-connexion (décision actée, voir docs/ecarts/register.md), le
  /// flux redirige vers /login après création du compte.
  Future<AuthResult> register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String userType,
    required String phone,
    required DateTime dateNaissance,
    int? parcoursId,
    int? departementId,
    String? niveau,
  }) async {
    final data = await _api.post(AccountsEndpoints.authRegister, data: {
      'name': name,
      'username': username,
      'email': email,
      'password': password,
      'user_type': userType,
      'phone': phone,
      'date_naissance': dateNaissance.toIso8601String().split('T').first,
      if (parcoursId != null) 'parcours': parcoursId,
      if (departementId != null) 'departement': departementId,
      if (niveau != null) 'niveau': niveau,
    });
    return AuthResult.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Étape 1/3 du flux mot de passe oublié (P5.5). Réponse générique côté
  /// backend qu'un compte existe ou non pour cet email (anti-énumération) —
  /// `debug_code` n'est présent qu'en mode `DEBUG` quand l'envoi d'email a
  /// échoué (voir docs/ecarts/forgot_password.md).
  Future<String?> forgotPassword({required String email}) async {
    final data = await _api.post(AccountsEndpoints.authForgotPassword, data: {
      'email': email,
    });
    return Map<String, dynamic>.from(data as Map)['debug_code'] as String?;
  }

  /// Étape 2/3 : vérifie le code à 6 chiffres, renvoie le jeton à usage
  /// unique nécessaire à `resetPassword`.
  Future<String> verifyOtp({required String email, required String code}) async {
    final data = await _api.post(AccountsEndpoints.authVerifyOtp, data: {
      'email': email,
      'code': code,
    });
    return Map<String, dynamic>.from(data as Map)['reset_token'] as String;
  }

  /// Étape 3/3 : applique le nouveau mot de passe. Le backend révoque tous
  /// les tokens existants de l'utilisateur — une reconnexion est requise
  /// après succès.
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _api.post(AccountsEndpoints.authResetPassword, data: {
      'email': email,
      'reset_token': resetToken,
      'new_password': newPassword,
      'confirm_password': confirmPassword,
    });
  }

  /// [options] : permet de révoquer un jeton précis après que la session
  /// locale a déjà été effacée (voir `AuthStateNotifier.logout`).
  Future<void> logout({Options? options}) async {
    await _api.post(AccountsEndpoints.authLogout, options: options);
  }

  Future<UserProfile> getCurrentUser() async {
    final data = await _api.get(AccountsEndpoints.profilMe);
    return UserProfile.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Réponse brute de `GET /profil/me/` — `UserProfile` ne mirroir
  /// délibérément pas tous les champs du serializer (voir son commentaire
  /// de tête) ; `profil_page.dart` (P11.8) en affiche davantage
  /// (whatsapp/cursus/filiere/bio/avatar) qu'il serait prématuré d'ajouter
  /// à ce modèle partagé pour un seul écran.
  Future<Map<String, dynamic>> getCurrentUserRaw() async {
    final data = await _api.get(AccountsEndpoints.profilMe);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> profilStats() async {
    final data = await _api.get(AccountsEndpoints.profilStats);
    return Map<String, dynamic>.from(data as Map);
  }

  /// Écoles du Cameroun (secondaire ou supérieur) — `categorie` vide :
  /// déduite de `niveau` (ou du niveau du profil) par le serveur.
  Future<({String categorie, List<Map<String, dynamic>> resultats})> rechercherEcoles({
    String texte = '',
    String? categorie,
    String? niveau,
  }) async {
    final data = await _api.get(AccountsEndpoints.ecoles, query: {
      if (texte.trim().isNotEmpty) 'q': texte.trim(),
      if (categorie != null && categorie.isNotEmpty) 'categorie': categorie,
      if (niveau != null && niveau.isNotEmpty) 'niveau': niveau,
    });
    final map = Map<String, dynamic>.from(data as Map);
    return (
      categorie: map['categorie']?.toString() ?? '',
      resultats: [for (final e in (map['resultats'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)],
    );
  }

  /// [avatar] : fichier déjà lu en mémoire (voir `YkFileUpload`/`YkPickedFile`
  /// — jamais un chemin `File`, portabilité web comprise).
  Future<void> updateProfil(Map<String, dynamic> donnees, {YkPickedFile? avatar}) async {
    if (avatar == null) {
      await _api.patch(AccountsEndpoints.profilUpdate, data: donnees);
      return;
    }
    await _api.patch(
      AccountsEndpoints.profilUpdate,
      data: FormData.fromMap({
        ...donnees.map((k, v) => MapEntry(k, v.toString())),
        'avatar': MultipartFile.fromBytes(avatar.bytes, filename: avatar.name),
      }),
    );
  }

  Future<void> deleteAccount() async {
    await _api.delete(AccountsEndpoints.profilDelete);
  }

  Future<String?> changePassword({required String oldPassword, required String newPassword}) async {
    final data = await _api.post(
      AccountsEndpoints.authChangePassword,
      data: {'old_password': oldPassword, 'new_password': newPassword},
    );
    return Map<String, dynamic>.from(data as Map)['token'] as String?;
  }

  // ── Comptes liés (un compte par niveau) ─────────────────────────────

  Future<List<CompteLie>> comptesLies() async {
    final data = await ApiClient.depuisReseau(() => _api.get(AccountsEndpoints.authComptes));
    final liste = Map<String, dynamic>.from(data as Map)['comptes'] as List? ?? [];
    return liste.map((e) => CompteLie.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Token du compte lié choisi (sans ressaisir le mot de passe).
  Future<AuthResult> changerCompte(int compteId) async {
    final data = await _api.post(AccountsEndpoints.authComptesChanger, data: {'compte_id': compteId});
    return AuthResult.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Crée un profil enseignant supplémentaire (en attente de validation).
  Future<void> ajouterProfilEnseignant(String username) async {
    await _api.post(
      AccountsEndpoints.authComptesAjouterProfilEnseignant,
      data: {'username': username},
    );
  }

  /// Crée le compte du nouveau niveau (même e-mail, téléphone et mot de
  /// passe). L'ancien compte reste intact.
  Future<void> changerNiveau({
    required String username,
    required int parcoursId,
    required int departementId,
    required String niveau,
    String? name,
    DateTime? dateNaissance,
    String? ville,
    String? ecole,
  }) async {
    await _api.post(AccountsEndpoints.authChangerNiveau, data: {
      'username': username,
      'parcours': parcoursId,
      'departement': departementId,
      'niveau': niveau,
      if (name != null) 'name': name,
      if (dateNaissance != null) 'date_naissance': dateNaissance.toIso8601String().split('T').first,
      if (ville != null) 'ville': ville,
      if (ecole != null) 'ecole': ecole,
    });
  }
}
