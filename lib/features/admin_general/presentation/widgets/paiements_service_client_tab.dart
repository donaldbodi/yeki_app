import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';

import '../../data/admin_general_repository.dart';

/// Onglet « Paiements » : numéros Orange Money et MTN MoMo du Service Client
/// et nom affiché lors de l'opération. Ils alimentent l'écran de paiement
/// manuel des élèves (code Orange complet, étapes MTN avec le numéro).
/// État de l'onglet (chargement, enregistrement, erreurs par champ).
class ParametresPaiementController extends ChangeNotifier {
  ParametresPaiementController({AdminGeneralRepository? repository})
    : _repo = repository ?? AdminGeneralRepository();

  final AdminGeneralRepository _repo;
  final orange = TextEditingController();
  final mtn = TextEditingController();
  final nom = TextEditingController();
  bool chargement = true;
  bool enregistrement = false;
  String? erreurChargement;
  Map<String, String> erreurs = const {};

  void _remplir(Map<String, String> v) {
    orange.text = v['numero_depot_orange'] ?? '';
    mtn.text = v['numero_depot_mtn'] ?? '';
    nom.text = v['nom_affiche_depot'] ?? '';
  }

  Future<void> charger() async {
    chargement = true;
    erreurChargement = null;
    notifyListeners();
    try {
      _remplir(await _repo.parametresPaiement());
    } on ApiException catch (e) {
      erreurChargement = e.message;
    } catch (_) {
      erreurChargement = 'Vérifiez votre connexion internet.';
    }
    chargement = false;
    notifyListeners();
  }

  /// `null` si tout est enregistré, sinon le message à afficher.
  Future<String?> enregistrer() async {
    enregistrement = true;
    erreurs = const {};
    notifyListeners();
    try {
      _remplir(await _repo.modifierParametresPaiement({
        'numero_depot_orange': orange.text.trim(),
        'numero_depot_mtn': mtn.text.trim(),
        'nom_affiche_depot': nom.text.trim(),
      }));
      return null;
    } on ApiException catch (e) {
      erreurs = {
        for (final f in e.fields.entries) f.key: f.value is List ? (f.value as List).join(' ') : '${f.value}',
      };
      return erreurs.isEmpty ? e.message : 'Corrigez les champs signalés.';
    } catch (_) {
      return 'Erreur réseau.';
    } finally {
      enregistrement = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    orange.dispose();
    mtn.dispose();
    nom.dispose();
    super.dispose();
  }
}

class PaiementsServiceClientTab extends StatefulWidget {
  const PaiementsServiceClientTab({super.key, this.repository});

  /// Injectable pour les tests.
  final AdminGeneralRepository? repository;

  @override
  State<PaiementsServiceClientTab> createState() => _PaiementsServiceClientTabState();
}

class _PaiementsServiceClientTabState extends State<PaiementsServiceClientTab> {
  late final ParametresPaiementController _c = ParametresPaiementController(repository: widget.repository)..charger();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final erreur = await _c.enregistrer();
    if (!mounted) return;
    if (erreur == null) {
      YkSnack.success(context, 'Informations de paiement enregistrées.');
    } else {
      YkSnack.error(context, erreur);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _c, builder: (context, _) => _contenu(context));

  Widget _contenu(BuildContext context) {
    if (_c.chargement) {
      return Padding(padding: EdgeInsets.all(YkSpacing.md), child: const YkSkeleton.list(itemCount: 3));
    }
    if (_c.erreurChargement != null) {
      return YkErrorState(
        message: 'Impossible de charger les informations de paiement.',
        cause: _c.erreurChargement,
        onRetry: _c.charger,
      );
    }
        return ListView(
      padding: EdgeInsets.all(YkSpacing.md),
      children: [
        Text('Paiements par Mobile Money', style: YkTypography.h3(context).copyWith(color: YkColors.textPrimary(context))),
        SizedBox(height: YkSpacing.xxs),
        Text(
          "Numéros du Service Client sur lesquels les élèves paient, et nom qu'ils verront au moment de valider l'opération.",
          style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
        ),
        SizedBox(height: YkSpacing.md),
        YkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YkTextField(
                controller: _c.orange,
                type: YkTextFieldType.number,
                label: 'Numéro Orange Money',
                hint: '690000000',
                errorText: _c.erreurs['numero_depot_orange'],
              ),
              SizedBox(height: YkSpacing.sm),
              YkTextField(
                controller: _c.mtn,
                type: YkTextFieldType.number,
                label: 'Numéro MTN Mobile Money',
                hint: '670000000',
                errorText: _c.erreurs['numero_depot_mtn'],
              ),
              SizedBox(height: YkSpacing.sm),
              YkTextField(
                controller: _c.nom,
                label: "Nom affiché lors de l'opération",
                hint: 'Nom du titulaire des comptes',
                helper: "Doit correspondre au nom qu'affichent Orange et MTN.",
                errorText: _c.erreurs['nom_affiche_depot'],
                maxLength: 80,
              ),
            ],
          ),
        ),
        SizedBox(height: YkSpacing.md),
        YkCard(
          variant: YkCardVariant.filled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Ce que verra l'élève", style: YkTypography.label(context).copyWith(color: YkColors.textPrimary(context))),
              SizedBox(height: YkSpacing.xs),
              ListenableBuilder(
                listenable: _c.orange,
                builder: (context, _) {
                  final orange = _c.orange.text.trim();
                  return Text(
                'Orange : ${orange.isEmpty ? '#150*1*1*…' : '#150*1*1*$orange'}*montant*2*1#',
                style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
              );
                },
              ),
              Text(
                'MTN : *126#, puis les étapes avec le numéro à copier.',
                style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
              ),
            ],
          ),
        ),
        SizedBox(height: YkSpacing.lg),
        YkButton(
          label: 'Enregistrer',
          icon: Icons.save_rounded,
          isLoading: _c.enregistrement,
          onPressed: _c.enregistrement ? null : _enregistrer,
        ),
      ],
    );
  }
}
