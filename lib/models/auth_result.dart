import 'package:yeki/models/compte_lie.dart';

/// Réponse de connexion. Quand l'e-mail ou le téléphone saisi correspond à
/// plusieurs comptes liés (un par niveau), le serveur ne connecte pas :
/// [comptes] est rempli et le client fait choisir, puis renvoie `compte_id`.
class AuthResult {
  final String token;
  final String role;
  final List<CompteLie> comptes;

  const AuthResult({required this.token, required this.role, this.comptes = const []});

  bool get choixCompte => comptes.isNotEmpty;

  factory AuthResult.fromJson(Map<String, dynamic> json) => AuthResult(
        token: json['token'] as String? ?? '',
        role: json['role'] as String? ?? '',
        comptes: json['choix_compte'] == true
            ? (json['comptes'] as List? ?? [])
                .map((e) => CompteLie.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
      );
}
