// lib/features/certificats/certificat_formation_carte.dart
//
// Carte « Mon certificat » d'une formation certifiante, côté apprenant :
// progression (leçons terminées), puis obtention et téléchargement du
// certificat PDF généré par le serveur (apps/formation/certificats.py).

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:printing/printing.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_client.dart';
import 'package:yeki/core/network/api_endpoints.dart';
import 'package:yeki/core/network/api_exception.dart';

class EtatCertificat {
  const EtatCertificat({
    required this.disponible,
    required this.eligible,
    required this.faites,
    required this.total,
    this.numero,
    this.url,
  });

  final bool disponible;
  final bool eligible;
  final int faites;
  final int total;
  final String? numero;
  final String? url;

  bool get obtenu => url != null;

  factory EtatCertificat.fromJson(Map<String, dynamic> j) {
    final c = j['certificat'] is Map ? Map<String, dynamic>.from(j['certificat'] as Map) : null;
    return EtatCertificat(
      disponible: j['disponible'] == true,
      eligible: j['eligible'] == true,
      faites: (j['lecons_terminees'] as num?)?.toInt() ?? 0,
      total: (j['lecons_total'] as num?)?.toInt() ?? 0,
      numero: c?['numero'] as String?,
      url: c?['url'] as String?,
    );
  }
}

class _CertificatController extends ChangeNotifier {
  _CertificatController(this.departementId);

  final int departementId;
  final _api = ApiClient();

  EtatCertificat? etat;
  bool enCours = false;

  Future<void> charger() async {
    try {
      final data = await ApiClient.depuisReseau(() => _api.get(FormationEndpoints.formationCertificat(departementId)));
      etat = EtatCertificat.fromJson(Map<String, dynamic>.from(data as Map));
      notifyListeners();
    } catch (_) {
      // Carte facultative : rien à afficher si le serveur ne répond pas.
    }
  }

  /// Génère (une seule fois) puis télécharge le certificat. `null` si tout
  /// s'est bien passé, sinon le message à afficher.
  Future<String?> telecharger() async {
    enCours = true;
    notifyListeners();
    try {
      var e = etat;
      if (e == null || !e.obtenu) {
        final data = await _api.post(FormationEndpoints.formationCertificat(departementId));
        e = EtatCertificat.fromJson(Map<String, dynamic>.from(data as Map));
        etat = e;
      }
      final r = await Dio().get<List<int>>(e.url!, options: Options(responseType: ResponseType.bytes));
      await Printing.sharePdf(bytes: Uint8List.fromList(r.data ?? const []), filename: 'certificat_${e.numero}.pdf');
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Téléchargement impossible. Vérifiez votre connexion puis réessayez.';
    } finally {
      enCours = false;
      notifyListeners();
    }
  }
}

class CertificatFormationCarte extends StatefulWidget {
  const CertificatFormationCarte({super.key, required this.departementId});

  final int departementId;

  @override
  State<CertificatFormationCarte> createState() => _CertificatFormationCarteState();
}

class _CertificatFormationCarteState extends State<CertificatFormationCarte> {
  late final _c = _CertificatController(widget.departementId)..charger();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _telecharger() async {
    final erreur = await _c.telecharger();
    if (!mounted) return;
    if (erreur != null) {
      YkSnack.error(context, erreur);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final e = _c.etat;
        if (e == null) return const SizedBox.shrink();
        final String texte;
        if (!e.disponible) {
          texte = 'Le certificat de cette formation sera bientôt disponible.';
        } else if (e.obtenu) {
          texte = 'Félicitations ! Certificat N° ${e.numero}.';
        } else if (e.eligible) {
          texte = 'Vous avez terminé toutes les leçons : votre certificat vous attend.';
        } else {
          texte = 'Terminez toutes les leçons pour obtenir votre certificat (${e.faites}/${e.total}).';
        }
        return Padding(
          padding: EdgeInsets.only(top: YkSpacing.sm),
          child: YkCard(
            variant: e.obtenu || e.eligible ? YkCardVariant.tinted : YkCardVariant.outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.workspace_premium_rounded, color: YkColors.accent(context)),
                    SizedBox(width: YkSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Mon certificat', style: YkTypography.label(context)),
                          SizedBox(height: YkSpacing.xxs),
                          Text(
                            texte,
                            style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (e.disponible && !e.obtenu && !e.eligible && e.total > 0) ...[
                  SizedBox(height: YkSpacing.sm),
                  YkProgress(value: e.faites / e.total),
                ],
                if (e.disponible && (e.obtenu || e.eligible)) ...[
                  SizedBox(height: YkSpacing.sm),
                  YkButton(
                    label: e.obtenu ? 'Télécharger mon certificat' : 'Obtenir mon certificat',
                    icon: Icons.download_rounded,
                    isLoading: _c.enCours,
                    onPressed: _c.enCours ? null : _telecharger,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
