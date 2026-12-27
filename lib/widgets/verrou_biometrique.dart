// lib/widgets/verrou_biometrique.dart
//
// Biométrie activée (Paramètres) : à l'ouverture de l'application, une
// session déjà ouverte n'est accessible qu'après l'empreinte ou le visage.
// « Utiliser mon mot de passe » ferme la session et ouvre la connexion.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/router/auth_state.dart';
import 'package:yeki/services/securite_connexion.dart';

class VerrouBiometrique extends StatefulWidget {
  const VerrouBiometrique({super.key, required this.child});

  final Widget child;

  @override
  State<VerrouBiometrique> createState() => _VerrouBiometriqueState();
}

class _VerrouBiometriqueState extends State<VerrouBiometrique> {
  /// Vérifié une seule fois par lancement de l'application.
  static bool _verifie = false;

  bool _verrouille = false;
  bool _enCours = false;

  @override
  void initState() {
    super.initState();
    authState.addListener(_surAuth);
    _surAuth();
  }

  @override
  void dispose() {
    authState.removeListener(_surAuth);
    super.dispose();
  }

  Future<void> _surAuth() async {
    final etat = authState.value;
    if (_verifie || !etat.bootstrapped) return;
    _verifie = true;
    if (!etat.isAuthenticated) return;
    if (!await SecuriteConnexion.biometrieActivee() || !await SecuriteConnexion.biometrieDisponible()) return;
    if (!mounted) return;
    setState(() => _verrouille = true);
    await _deverrouiller();
  }

  Future<void> _deverrouiller() async {
    if (_enCours) return;
    setState(() => _enCours = true);
    final ok = await SecuriteConnexion.authentifier('Déverrouillez Yéki');
    if (!mounted) return;
    setState(() {
      _enCours = false;
      if (ok) _verrouille = false;
    });
  }

  Future<void> _motDePasse() async {
    setState(() => _verrouille = false);
    await authState.logout();
  }

  @override
  Widget build(BuildContext context) {
    if (!_verrouille) return widget.child;
    return Stack(
      children: [
        // L'application reste montée dessous, invisible et inaccessible.
        Offstage(child: widget.child),
        Positioned.fill(
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) => Material(
                  color: YkColors.background(context),
                  child: SafeArea(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(YkSpacing.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fingerprint_rounded, size: 72, color: YkColors.accent(context)),
                            SizedBox(height: YkSpacing.md),
                            Text(
                              'Yéki est verrouillé',
                              textAlign: TextAlign.center,
                              style: YkTypography.h3(context).copyWith(color: YkColors.textPrimary(context)),
                            ),
                            SizedBox(height: YkSpacing.xs),
                            Text(
                              'Utilisez votre empreinte ou votre visage pour continuer.',
                              textAlign: TextAlign.center,
                              style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
                            ),
                            SizedBox(height: YkSpacing.lg),
                            YkButton(
                              label: 'Déverrouiller',
                              icon: Icons.fingerprint_rounded,
                              isLoading: _enCours,
                              onPressed: _enCours ? null : _deverrouiller,
                            ),
                            SizedBox(height: YkSpacing.sm),
                            YkButton(
                              label: 'Utiliser mon mot de passe',
                              variant: YkButtonVariant.ghost,
                              onPressed: _motDePasse,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
