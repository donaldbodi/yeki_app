// lib/features/paiement/presentation/retrait_page.dart
//
// Écran de demande de retrait (cadres, `AppRoute.retrait`, P9.3) — nouveau,
// aucun écran équivalent n'existait côté frontend. Un retrait est un envoi
// de Yéki VERS le cadre (pas un dépôt) : `YkManualPaymentFlow(sens:
// retrait)` saute l'étape « Instructions » USSD, qui n'a pas de sens ici
// (aucun code à composer côté cadre). Voir docs/ecarts/wallet.md.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';

import 'retrait_controller.dart';

class RetraitPage extends StatefulWidget {
  const RetraitPage({super.key});

  @override
  State<RetraitPage> createState() => _RetraitPageState();
}

class _RetraitPageState extends State<RetraitPage> {
  late final RetraitController _controller;
  final TextEditingController _montantCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = RetraitController();
    _controller.charger();
  }

  @override
  void dispose() {
    _controller.dispose();
    _montantCtrl.dispose();
    super.dispose();
  }

  /// Montant saisi s'il est valide : strictement positif et jamais au-delà
  /// du solde du compte Yéki (le serveur refuse aussi tout dépassement).
  int? _montantValide(String texte) {
    final montant = int.tryParse(texte.trim());
    if (montant == null || montant <= 0 || montant > _controller.solde) return null;
    return montant;
  }

  Future<void> _lancerFlux() async {
    final montant = _montantValide(_montantCtrl.text);
    final params = _controller.parametres;
    if (montant == null || params == null) return;

    final ok = await YkManualPaymentFlow.show(
      context,
      sens: YkPaiementSens.retrait,
      montant: montant,
      titre: 'Retrait vers Mobile Money',
      ussdOrange: params.ussdOrangeMoney,
      ussdMtn: params.ussdMtnMomo,
      numeroDepotOrange: params.numeroDepotOrange,
      numeroDepotMtn: params.numeroDepotMtn,
      nomAfficheDepot: params.nomAfficheDepot,
      whatsappServiceClient: params.whatsappServiceClient,
      delaiValidationMinutes: params.delaiValidationPaiementMinutes,
      onSoumettre: _controller.demanderRetrait,
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YkColors.background(context),
      appBar: const YkGradientAppBar(title: 'Demande de retrait'),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.chargement) {
            return Padding(padding: EdgeInsets.all(YkSpacing.md), child: const YkSkeleton.list(itemCount: 3));
          }
          if (_controller.enErreur) {
            return YkErrorState(
              message: 'Impossible de charger votre solde.',
              cause: 'Vérifiez votre connexion internet.',
              onRetry: _controller.charger,
            );
          }
          return ListView(
            padding: EdgeInsets.all(YkSpacing.md),
            children: [
              YkCard(
                variant: YkCardVariant.filled,
                accentColor: YkColors.accent(context),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Solde disponible',
                      style: YkTypography.label(context).copyWith(color: YkColors.textSecondary(context)),
                    ),
                    Text(
                      '${_controller.solde} FCFA',
                      style: YkTypography.h4(context).copyWith(color: YkColors.accent(context)),
                    ),
                  ],
                ),
              ),
              SizedBox(height: YkSpacing.md),
              // Le bouton reste désactivé tant que le montant dépasse le solde.
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _montantCtrl,
                builder: (context, valeur, _) {
                  final montant = int.tryParse(valeur.text.trim());
                  final depasse = montant != null && montant > _controller.solde;
                  final valide = _montantValide(valeur.text) != null;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      YkTextField(
                        controller: _montantCtrl,
                        label: 'Montant à retirer',
                        hint: 'Au plus ${_controller.solde} FCFA',
                        type: YkTextFieldType.number,
                        required: true,
                        errorText: depasse ? 'Montant supérieur à votre solde (${_controller.solde} FCFA).' : null,
                      ),
                      SizedBox(height: YkSpacing.lg),
                      YkButton(label: 'Continuer', isEnabled: valide, onPressed: valide ? _lancerFlux : null),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
