// lib/services/protection_ecran.dart
//
// Interdit les captures et enregistrements d'écran (Android, FLAG_SECURE)
// tant qu'au moins un écran protégé est ouvert — détail d'un cours et tout
// ce qui s'ouvre par-dessus (leçons, supports). Sans effet sur le web, où
// aucun navigateur ne permet de bloquer une capture.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ProtectionEcran {
  ProtectionEcran._();

  static const MethodChannel _canal = MethodChannel('yeki/protection_ecran');

  /// Nombre d'écrans protégés ouverts : la protection n'est levée qu'à la
  /// fermeture du dernier.
  static int _demandes = 0;

  static bool get _disponible => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static void activer() {
    _demandes++;
    if (_demandes == 1) _definir(true);
  }

  static void desactiver() {
    if (_demandes == 0) return;
    _demandes--;
    if (_demandes == 0) _definir(false);
  }

  static void _definir(bool active) {
    if (!_disponible) return;
    _canal.invokeMethod<void>('definir', {'active': active}).catchError((Object e) {
      debugPrint('ProtectionEcran : $e');
    });
  }
}
