// lib/features/directs/presentation/direct_controller.dart
//
// Une séance en direct : connexion à la salle LiveKit, caméra et micro,
// tour de parole (« Intervenir » : une personne à la fois, droit donné par le
// serveur), fin de séance par l'enseignant.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:yeki/core/network/api_exception.dart';

import '../data/directs_repository.dart';

enum EtatDirect { connexion, enDirect, termine, erreur }

class DirectController extends ChangeNotifier {
  DirectController({required this.seanceId, DirectsRepository? repository})
    : _repo = repository ?? DirectsRepository();

  final int seanceId;
  final DirectsRepository _repo;

  /// Durée maximale d'une intervention (le serveur reprend la parole au-delà).
  static const dureeIntervention = Duration(minutes: 3);

  EtatDirect etat = EtatDirect.connexion;
  String? erreur;
  SeanceDirect? seance;
  Room? room;
  PersonneDirect? intervenant;
  bool enregistrement = false;
  bool demandeParole = false;
  bool cameraActive = false;
  bool microActif = false;

  EventsListener<RoomEvent>? _ecoute;
  Timer? _finIntervention;

  bool get estAnimateur => seance?.estAnimateur ?? false;
  String get _moi => room?.localParticipant?.identity ?? '';
  bool get jAiLaParole => intervenant != null && intervenant!.id.toString() == _moi;

  /// Quelqu'un d'autre parle : « Intervenir » est désactivé.
  bool get paroleOccupee => intervenant != null && !jAiLaParole;

  Participant? get animateurParticipant {
    final r = room;
    final id = seance?.animateur.id.toString();
    if (r == null || id == null) return null;
    if (r.localParticipant?.identity == id) return r.localParticipant;
    return r.remoteParticipants.values.where((p) => p.identity == id).firstOrNull;
  }

  /// Participants affichés dans les cercles : l'intervenant d'abord, puis
  /// ceux qui parlent, puis les autres (sans l'enseignant, en grand écran).
  List<Participant> get cercles {
    final r = room;
    if (r == null) return const [];
    final animateurId = seance?.animateur.id.toString();
    final tous = <Participant>[if (r.localParticipant != null) r.localParticipant!, ...r.remoteParticipants.values]
        .where((p) => p.identity != animateurId)
        .toList();
    int rang(Participant p) => intervenant?.id.toString() == p.identity
        ? 0
        : p.isSpeaking
        ? 1
        : p is LocalParticipant
        ? 2
        : 3;
    tous.sort((a, b) => rang(a).compareTo(rang(b)));
    return tous;
  }

  int get nbParticipants => (room?.remoteParticipants.length ?? 0) + (room?.localParticipant != null ? 1 : 0);

  Future<void> rejoindre() async {
    etat = EtatDirect.connexion;
    erreur = null;
    notifyListeners();
    try {
      final acces = await _repo.rejoindre(seanceId);
      seance = acces.seance;
      intervenant = acces.seance.intervenant;
      final r = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
      room = r;
      _ecoute = r.createListener()
        ..on<RoomMetadataChangedEvent>((e) => _lireMetadonnees(e.metadata))
        ..on<RoomDisconnectedEvent>((_) {
          if (etat == EtatDirect.enDirect) {
            etat = EtatDirect.termine;
            notifyListeners();
          }
        });
      r.addListener(notifyListeners);
      await r.connect(acces.url, acces.jeton);
      _lireMetadonnees(r.metadata);
      etat = EtatDirect.enDirect;
      notifyListeners();
      if (estAnimateur) {
        await _autoriserAppareils(camera: true, micro: true);
        await basculerCamera(true);
        await basculerMicro(true);
      }
    } on ApiException catch (e) {
      erreur = e.message;
      etat = e.statusCode == 409 && (e.message.contains('terminé')) ? EtatDirect.termine : EtatDirect.erreur;
      notifyListeners();
    } catch (_) {
      erreur = 'Connexion au direct impossible. Vérifiez votre connexion internet.';
      etat = EtatDirect.erreur;
      notifyListeners();
    }
  }

  void _lireMetadonnees(String? brut) {
    if (brut == null || brut.isEmpty) return;
    try {
      final m = jsonDecode(brut) as Map<String, dynamic>;
      final avant = jAiLaParole;
      intervenant = PersonneDirect.depuis(m['intervenant']);
      enregistrement = m['enregistrement'] == true;
      // L'enseignant a repris la parole, ou le temps est écoulé.
      if (avant && !jAiLaParole && !estAnimateur) {
        _finIntervention?.cancel();
        unawaited(basculerMicro(false));
      }
      notifyListeners();
    } catch (_) {}
  }

  static Future<void> _autoriserAppareils({bool camera = false, bool micro = false}) async {
    if (kIsWeb) return;
    await [if (camera) Permission.camera, if (micro) Permission.microphone].request();
  }

  Future<void> basculerCamera(bool active) async {
    if (active) await _autoriserAppareils(camera: true);
    try {
      await room?.localParticipant?.setCameraEnabled(active);
      cameraActive = active;
    } catch (_) {
      cameraActive = false;
    }
    notifyListeners();
  }

  Future<void> basculerMicro(bool actif) async {
    if (actif) await _autoriserAppareils(micro: true);
    try {
      await room?.localParticipant?.setMicrophoneEnabled(actif);
      microActif = actif;
    } catch (_) {
      microActif = false;
    }
    notifyListeners();
  }

  Future<void> changerDeCamera() async {
    final pub = room?.localParticipant?.videoTrackPublications.firstOrNull;
    final piste = pub?.track;
    if (piste is LocalVideoTrack) {
      final options = piste.currentOptions;
      if (options is CameraCaptureOptions) {
        await piste.setCameraPosition(options.cameraPosition.switched());
      }
    }
  }

  /// Élève : prendre la parole. `null` si accordée, sinon le message.
  Future<String?> intervenir() async {
    demandeParole = true;
    notifyListeners();
    try {
      await _repo.intervenir(seanceId);
      intervenant = PersonneDirect(id: int.tryParse(_moi) ?? 0, nom: room?.localParticipant?.name ?? '');
      // Le droit au micro arrive du serveur juste après : quelques essais.
      for (var essai = 0; essai < 10 && !microActif; essai++) {
        await basculerMicro(true);
        if (!microActif) await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      _finIntervention?.cancel();
      _finIntervention = Timer(dureeIntervention, () => unawaited(terminerIntervention()));
      return microActif ? null : "Le micro n'a pas pu s'activer.";
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Demande de parole impossible. Réessayez.';
    } finally {
      demandeParole = false;
      notifyListeners();
    }
  }

  /// Élève : rendre la parole. Enseignant : reprendre la parole.
  Future<void> terminerIntervention() async {
    _finIntervention?.cancel();
    if (!estAnimateur) await basculerMicro(false);
    try {
      await _repo.liberer(seanceId);
    } catch (_) {}
    intervenant = null;
    notifyListeners();
  }

  /// Enseignant : arrêter la séance pour tous (l'enregistrement sera publié).
  Future<String?> terminerSeance() async {
    try {
      await _repo.terminer(seanceId);
      etat = EtatDirect.termine;
      await room?.disconnect();
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return "La séance n'a pas pu être arrêtée. Réessayez.";
    }
  }

  Future<void> quitter() async {
    if (jAiLaParole) await terminerIntervention();
    await room?.disconnect();
  }

  @override
  void dispose() {
    _finIntervention?.cancel();
    _ecoute?.dispose();
    room?.removeListener(notifyListeners);
    unawaited(room?.dispose());
    super.dispose();
  }
}
