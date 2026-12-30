// lib/features/directs/presentation/direct_page.dart
//
// Écran d'un direct : caméra de l'enseignant en plein écran ; en haut, titre,
// « EN DIRECT », durée, participants et enregistrement ; en bas, cercles des
// participants (l'intervenant en premier, cerclé) et commandes en verre.
// Capture d'écran bloquée sur Android pendant toute la séance.

import 'dart:convert';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';
import 'package:livekit_client/livekit_client.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/services/protection_ecran.dart';

import 'direct_controller.dart';

class DirectPage extends StatefulWidget {
  const DirectPage({super.key, required this.seanceId});

  final int seanceId;

  @override
  State<DirectPage> createState() => _DirectPageState();
}

class _DirectPageState extends State<DirectPage> {
  late final DirectController _c = DirectController(seanceId: widget.seanceId)..rejoindre();

  @override
  void initState() {
    super.initState();
    ProtectionEcran.activer();
  }

  @override
  void dispose() {
    ProtectionEcran.desactiver();
    _c.quitter();
    _c.dispose();
    super.dispose();
  }

  Future<void> _intervenir() async {
    if (_c.jAiLaParole) {
      await _c.terminerIntervention();
      return;
    }
    final erreur = await _c.intervenir();
    if (erreur != null && mounted) YkSnack.error(context, erreur);
  }

  Future<void> _terminer() async {
    final ok = await YkDialog.confirm(
      context: context,
      title: 'Terminer la séance ?',
      message: "Le direct s'arrête pour tous les participants. L'enregistrement sera publié dans le forum.",
      confirmLabel: 'Terminer',
      variant: YkDialogVariant.destructive,
    );
    if (ok != true) return;
    final erreur = await _c.terminerSeance();
    if (!mounted) return;
    if (erreur != null) {
      YkSnack.error(context, erreur);
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Scaffold(
        backgroundColor: Colors.black,
        body: switch (_c.etat) {
          EtatDirect.connexion => _message(context, Icons.wifi_tethering_rounded, 'Connexion au direct…', attente: true),
          EtatDirect.erreur => _message(context, Icons.error_outline_rounded, _c.erreur ?? 'Direct indisponible.', retour: true, reessayer: true),
          EtatDirect.termine => _message(
            context,
            Icons.check_circle_outline_rounded,
            'La séance est terminée.',
            detail: "Son enregistrement sera publié dans le forum d'ici quelques minutes.",
            retour: true,
          ),
          EtatDirect.enDirect => _enDirect(context),
        },
      ),
    );
  }

  Widget _message(
    BuildContext context,
    IconData icone,
    String texte, {
    String? detail,
    bool attente = false,
    bool retour = false,
    bool reessayer = false,
  }) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(YkSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (attente) YkProgress(shape: YkProgressShape.circular) else Icon(icone, color: YkColors.textOnPrimary, size: 56),
              SizedBox(height: YkSpacing.md),
              Text(texte, textAlign: TextAlign.center, style: YkTypography.h4(context).copyWith(color: YkColors.textOnPrimary)),
              if (detail != null) ...[
                SizedBox(height: YkSpacing.xs),
                Text(detail, textAlign: TextAlign.center, style: YkTypography.bodyMd(context).copyWith(color: YkColors.primary100)),
              ],
              if (reessayer) ...[
                SizedBox(height: YkSpacing.lg),
                YkButton(label: 'Réessayer', onPressed: _c.rejoindre),
              ],
              if (retour) ...[
                SizedBox(height: YkSpacing.sm),
                YkButton(label: 'Retour au forum', variant: YkButtonVariant.secondary, onPressed: () => context.pop()),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _enDirect(BuildContext context) {
    final animateur = _c.animateurParticipant;
    return Stack(
      children: [
        Positioned.fill(child: _grandEcran(context, animateur)),
        Positioned(top: 0, left: 0, right: 0, child: SafeArea(bottom: false, child: _bandeauHaut(context))),
        Positioned(left: 0, right: 0, bottom: 0, child: SafeArea(top: false, child: _bas(context))),
      ],
    );
  }

  Widget _grandEcran(BuildContext context, Participant? animateur) {
    final piste = _pisteVideo(animateur);
    if (piste != null) return VideoTrackRenderer(piste, fit: VideoViewFit.cover);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Avatar(participant: animateur, nom: _c.seance?.animateur.nom ?? '', taille: 112, actif: animateur?.isSpeaking ?? false),
          SizedBox(height: YkSpacing.md),
          Text(
            animateur == null ? "En attente de l'enseignant…" : 'Caméra de l\'enseignant coupée',
            style: YkTypography.bodyMd(context).copyWith(color: YkColors.primary100),
          ),
        ],
      ),
    );
  }

  static VideoTrack? _pisteVideo(Participant? p) {
    if (p == null) return null;
    for (final pub in p.videoTrackPublications) {
      final t = pub.track;
      if (t is VideoTrack && !pub.muted && pub.source == TrackSource.camera) return t;
    }
    return null;
  }

  Widget _bandeauHaut(BuildContext context) {
    final seance = _c.seance;
    return Padding(
      padding: EdgeInsets.all(YkSpacing.sm),
      child: YkCard(
        variant: YkCardVariant.glass,
        padding: EdgeInsets.symmetric(horizontal: YkSpacing.sm, vertical: YkSpacing.xs),
        child: Row(
          children: [
            YkIconButton(icon: Icons.arrow_back_rounded, label: 'Quitter le direct', variant: YkIconButtonVariant.ghost, onPressed: () => context.pop()),
            SizedBox(width: YkSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(seance?.titre ?? 'Direct', maxLines: 1, overflow: TextOverflow.ellipsis, style: YkTypography.label(context)),
                  Text(
                    '${seance?.animateur.nom ?? ''} · ${_c.nbParticipants} participant${_c.nbParticipants > 1 ? 's' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: YkTypography.caption(context).copyWith(color: YkColors.textSecondary(context)),
                  ),
                ],
              ),
            ),
            if (_c.enregistrement) ...[
              Icon(Icons.fiber_manual_record_rounded, color: YkColors.error, size: 14),
              SizedBox(width: YkSpacing.xxs),
              Text('REC', style: YkTypography.caption(context).copyWith(color: YkColors.error)),
              SizedBox(width: YkSpacing.sm),
            ],
            YkBadge(variant: YkBadgeVariant.label, label: 'EN DIRECT', color: YkColors.error),
            SizedBox(width: YkSpacing.xs),
            _Chrono(debut: seance?.debutReel ?? DateTime.now()),
          ],
        ),
      ),
    );
  }

  Widget _bas(BuildContext context) {
    final cercles = _c.cercles;
    final intervenant = _c.intervenant;
    return Padding(
      padding: EdgeInsets.all(YkSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (intervenant != null)
            Center(
              child: YkCard(
                variant: YkCardVariant.glass,
                padding: EdgeInsets.symmetric(horizontal: YkSpacing.md, vertical: YkSpacing.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mic_rounded, color: YkColors.success, size: 18),
                    SizedBox(width: YkSpacing.xs),
                    Text(_c.jAiLaParole ? 'Vous avez la parole' : '${intervenant.nom} a la parole', style: YkTypography.label(context)),
                  ],
                ),
              ),
            ),
          if (cercles.isNotEmpty) ...[
            SizedBox(height: YkSpacing.sm),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cercles.length,
                separatorBuilder: (_, _) => SizedBox(width: YkSpacing.sm),
                itemBuilder: (context, i) => _Cercle(
                  participant: cercles[i],
                  intervenant: intervenant?.id.toString() == cercles[i].identity,
                ),
              ),
            ),
          ],
          SizedBox(height: YkSpacing.sm),
          YkCard(
            variant: YkCardVariant.glass,
            padding: EdgeInsets.all(YkSpacing.sm),
            child: _c.estAnimateur ? _commandesEnseignant(context) : _commandesEleve(context),
          ),
        ],
      ),
    );
  }

  Widget _commandesEleve(BuildContext context) {
    final occupe = _c.paroleOccupee;
    return Row(
      children: [
        YkIconButton(
          icon: _c.cameraActive ? Icons.videocam_rounded : Icons.videocam_off_rounded,
          label: _c.cameraActive ? 'Couper ma caméra' : 'Allumer ma caméra',
          variant: YkIconButtonVariant.tonal,
          onPressed: () => _c.basculerCamera(!_c.cameraActive),
        ),
        if (_c.cameraActive)
          YkIconButton(icon: Icons.cameraswitch_rounded, label: 'Changer de caméra', variant: YkIconButtonVariant.ghost, onPressed: _c.changerDeCamera),
        SizedBox(width: YkSpacing.sm),
        Expanded(
          child: YkButton(
            label: _c.jAiLaParole ? "Terminer l'intervention" : (occupe ? 'Parole occupée' : 'Intervenir'),
            icon: _c.jAiLaParole ? Icons.mic_off_rounded : Icons.record_voice_over_rounded,
            color: _c.jAiLaParole ? YkColors.error : null,
            isLoading: _c.demandeParole,
            onPressed: occupe || _c.demandeParole ? null : _intervenir,
          ),
        ),
      ],
    );
  }

  Widget _commandesEnseignant(BuildContext context) {
    return Row(
      children: [
        YkIconButton(
          icon: _c.microActif ? Icons.mic_rounded : Icons.mic_off_rounded,
          label: _c.microActif ? 'Couper le micro' : 'Allumer le micro',
          variant: YkIconButtonVariant.tonal,
          onPressed: () => _c.basculerMicro(!_c.microActif),
        ),
        YkIconButton(
          icon: _c.cameraActive ? Icons.videocam_rounded : Icons.videocam_off_rounded,
          label: _c.cameraActive ? 'Couper la caméra' : 'Allumer la caméra',
          variant: YkIconButtonVariant.tonal,
          onPressed: () => _c.basculerCamera(!_c.cameraActive),
        ),
        YkIconButton(icon: Icons.cameraswitch_rounded, label: 'Changer de caméra', variant: YkIconButtonVariant.ghost, onPressed: _c.changerDeCamera),
        if (_c.intervenant != null)
          YkIconButton(
            icon: Icons.voice_over_off_rounded,
            label: 'Reprendre la parole',
            variant: YkIconButtonVariant.ghost,
            onPressed: _c.terminerIntervention,
          ),
        SizedBox(width: YkSpacing.sm),
        Expanded(
          child: YkButton(label: 'Terminer la séance', icon: Icons.stop_circle_rounded, color: YkColors.error, onPressed: _terminer),
        ),
      ],
    );
  }
}

/// Durée écoulée depuis le début (seul ce texte est redessiné chaque seconde).
class _Chrono extends StatelessWidget {
  const _Chrono({required this.debut});

  final DateTime debut;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
      builder: (context, _) {
        final d = DateTime.now().difference(debut);
        final h = d.inHours;
        final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
        final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
        return Text(h > 0 ? '$h:$m:$s' : '$m:$s', style: YkTypography.caption(context));
      },
    );
  }
}

/// Participant dans un cercle : sa caméra si elle est allumée, sinon sa photo
/// ou son initiale ; cerclé quand il parle ou a la parole.
class _Cercle extends StatelessWidget {
  const _Cercle({required this.participant, required this.intervenant});

  final Participant participant;
  final bool intervenant;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: participant,
      builder: (context, _) {
        final nom = participant is LocalParticipant ? 'Vous' : (participant.name.isEmpty ? participant.identity : participant.name);
        return SizedBox(
          width: 72,
          child: Column(
            children: [
              _Avatar(participant: participant, nom: nom, taille: 64, actif: intervenant || participant.isSpeaking),
              SizedBox(height: YkSpacing.xxs),
              Text(
                nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YkTypography.caption(context).copyWith(color: YkColors.textOnPrimary),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.participant, required this.nom, required this.taille, required this.actif});

  final Participant? participant;
  final String nom;
  final double taille;
  final bool actif;

  String? get _photo {
    try {
      final m = jsonDecode(participant?.metadata ?? '') as Map<String, dynamic>;
      final url = m['avatar'] as String?;
      return url == null || url.isEmpty ? null : url;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final piste = _DirectPageState._pisteVideo(participant);
    final photo = _photo;
    final Widget contenu = piste != null
        ? VideoTrackRenderer(piste, fit: VideoViewFit.cover)
        : photo != null
        ? Image.network(photo, fit: BoxFit.cover, width: taille, height: taille, cacheWidth: (taille * 3).round())
        : ColoredBox(
            color: YkColors.primary700,
            child: Center(
              child: Text(
                nom.isEmpty ? '?' : nom.characters.first.toUpperCase(),
                style: YkTypography.h4(context).copyWith(color: YkColors.textOnPrimary),
              ),
            ),
          );
    return CircleAvatar(
      radius: taille / 2 + 3,
      backgroundColor: actif ? YkColors.success : YkColors.textOnPrimary.withValues(alpha: 0.35),
      child: ClipOval(child: SizedBox(width: taille, height: taille, child: contenu)),
    );
  }
}
