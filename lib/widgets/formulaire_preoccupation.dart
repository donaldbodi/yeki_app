// lib/widgets/formulaire_preoccupation.dart
//
// Formulaire unique de préoccupation : texte, image, audio, Vocapic. Utilisé
// par l'onglet Forum d'un cours et par la feuille ouverte depuis une leçon,
// un exercice ou un devoir.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';
import 'package:yeki/core/network/api_exception.dart';
import 'package:yeki/models/vocapic_models.dart';
import 'package:yeki/services/brouillons_preoccupation_service.dart';
import 'package:yeki/widgets/vocapic/editeur_vocapic.dart';

/// Contenu en cours de rédaction. Appartient à l'écran (pas au formulaire) :
/// un rechargement de la page ne l'efface pas.
class SaisiePreoccupation extends ChangeNotifier {
  SaisiePreoccupation(this._contexte, {String texteInitial = ''}) {
    _texteInitial = texteInitial.trim();
    texte.text = texteInitial;
    texte.addListener(notifyListeners);
    vocapic.addListener(notifyListeners);
  }

  final TextEditingController texte = TextEditingController();
  final ValueNotifier<List<SequenceVocapic>> vocapic = ValueNotifier(const []);
  ContextePreoccupation _contexte;
  late String _texteInitial;
  Uint8List? _image;
  Uint8List? _audio;
  String? _audioNom;
  int? _brouillonId;

  ContextePreoccupation get contexte => _contexte;
  Uint8List? get image => _image;
  Uint8List? get audio => _audio;
  String? get audioNom => _audioNom;

  /// `true` pendant la modification d'un brouillon déjà enregistré.
  bool get modifieBrouillon => _brouillonId != null;

  bool get estVide =>
      texte.text.trim().isEmpty && _image == null && _audio == null && vocapic.value.isEmpty;

  /// À garder si l'utilisateur quitte sans envoyer.
  bool get aSauver => !estVide && (texte.text.trim() != _texteInitial || _aMedia);

  bool get _aMedia => _image != null || _audio != null || vocapic.value.isNotEmpty;

  set source(String source) {
    _contexte = _contexte.avecSource(source);
    notifyListeners();
  }

  set image(Uint8List? octets) {
    _image = octets;
    notifyListeners();
  }

  void definirAudio(Uint8List? octets, [String? nom]) {
    _audio = octets;
    _audioNom = octets == null ? null : nom;
    notifyListeners();
  }

  BrouillonPreoccupation versBrouillon() => BrouillonPreoccupation(
    id: _brouillonId ??= DateTime.now().millisecondsSinceEpoch,
    contexte: _contexte,
    texte: texte.text.trim(),
    image: _image,
    audio: _audio,
    audioNom: _audioNom,
    vocapic: vocapic.value,
  );

  void charger(BrouillonPreoccupation b) {
    _brouillonId = b.id;
    _contexte = b.contexte;
    _texteInitial = '';
    _image = b.image;
    _audio = b.audio;
    _audioNom = b.audioNom;
    vocapic.value = b.vocapic;
    texte.text = b.texte;
    notifyListeners();
  }

  void vider([ContextePreoccupation? contexte]) {
    _brouillonId = null;
    _contexte = contexte ?? _contexte;
    _texteInitial = '';
    _image = null;
    _audio = null;
    _audioNom = null;
    vocapic.value = const [];
    texte.clear();
    notifyListeners();
  }

  /// À appeler par l'écran qui se ferme : ce qui n'a pas été envoyé rejoint
  /// les préoccupations en attente.
  void fermer() {
    if (aSauver) {
      BrouillonsPreoccupationService.enregistrer(
        versBrouillon(),
      ).catchError((Object e) => debugPrint('Brouillon non enregistré : $e'));
    }
    dispose();
  }

  @override
  void dispose() {
    texte.dispose();
    vocapic.dispose();
    super.dispose();
  }
}

class FormulairePreoccupation extends StatefulWidget {
  const FormulairePreoccupation({
    super.key,
    required this.saisie,
    required this.onEnvoyee,
    required this.onMiseEnAttente,
    this.autofocus = false,
  });

  final SaisiePreoccupation saisie;

  /// Question créée, ou `null` si elle partira au retour du réseau. La
  /// saisie est encore remplie : à l'écran de la vider ou de se fermer.
  final ValueChanged<Map<String, dynamic>?> onEnvoyee;
  final VoidCallback onMiseEnAttente;
  final bool autofocus;

  @override
  State<FormulairePreoccupation> createState() => _FormulairePreoccupationState();
}

class _FormulairePreoccupationState extends State<FormulairePreoccupation> {
  bool _envoi = false;
  bool _enregistrement = false;

  SaisiePreoccupation get _saisie => widget.saisie;

  Future<void> _choisirImage() async {
    try {
      final choix = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 1600,
      );
      if (choix == null) return;
      final octets = await choix.readAsBytes();
      if (mounted) _saisie.image = octets;
    } catch (_) {
      if (mounted) YkSnack.error(context, "Impossible d'ouvrir cette image.");
    }
  }

  Future<void> _choisirAudio() async {
    try {
      final choix = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'm4a', 'wav', 'aac'],
        withData: true,
      );
      final fichier = choix?.files.firstOrNull;
      if (fichier?.bytes == null || !mounted) return;
      _saisie.definirAudio(fichier!.bytes, fichier.name);
    } catch (_) {
      if (mounted) YkSnack.error(context, "Impossible d'ouvrir ce fichier audio.");
    }
  }

  bool _valider() {
    if (!_saisie.estVide) return true;
    YkSnack.error(context, 'Écrivez votre question, ou ajoutez une image, un audio ou un Vocapic.');
    return false;
  }

  Future<void> _envoyer() async {
    if (!_valider()) return;
    setState(() => _envoi = true);
    try {
      final question = await BrouillonsPreoccupationService.envoyer(_saisie.versBrouillon());
      if (mounted) widget.onEnvoyee(question);
    } on ApiException catch (e) {
      if (mounted) YkSnack.error(context, e.message);
    } catch (e) {
      debugPrint('FormulairePreoccupation._envoyer : $e');
      if (mounted) YkSnack.error(context, "L'envoi a échoué. Réessayez.");
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _mettreEnAttente() async {
    if (!_valider()) return;
    setState(() => _enregistrement = true);
    try {
      await BrouillonsPreoccupationService.enregistrer(_saisie.versBrouillon());
      if (mounted) widget.onMiseEnAttente();
    } catch (e) {
      debugPrint('FormulairePreoccupation._mettreEnAttente : $e');
      if (mounted) YkSnack.error(context, "L'enregistrement sur l'appareil a échoué.");
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final occupe = _envoi || _enregistrement;
    return ListenableBuilder(
      listenable: _saisie,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          YkComposer(
            controller: _saisie.texte,
            hint: 'Votre question…',
            autofocus: widget.autofocus,
            sending: _envoi,
            enabled: !_enregistrement,
            hasAttachment: !_saisie.estVide,
            sendLabel: 'Poster la préoccupation',
            onSend: _envoyer,
            tools: [
              YkComposerTool(
                icon: Icons.image_outlined,
                label: 'Joindre une image',
                onTap: occupe ? null : _choisirImage,
              ),
              YkComposerTool(
                icon: Icons.mic_none_rounded,
                label: 'Joindre un audio',
                onTap: occupe ? null : _choisirAudio,
              ),
              YkComposerTool(
                icon: Icons.record_voice_over_outlined,
                label: 'Créer un Vocapic',
                onTap: occupe ? null : () => ouvrirEditeurVocapic(context, _saisie.vocapic),
              ),
            ],
            attachments: _pieces(context),
          ),
          if (!_saisie.estVide)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: occupe ? null : _mettreEnAttente,
                icon: _enregistrement
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.schedule_rounded, size: 16),
                label: Text('Garder pour plus tard', style: YkTypography.caption(context)),
                style: TextButton.styleFrom(
                  foregroundColor: YkColors.textSecondary(context),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Pièces jointes au-dessus de la ligne de saisie, ou rien.
  Widget? _pieces(BuildContext context) {
    final aVocapic = _saisie.vocapic.value.isNotEmpty;
    if (_saisie.image == null && _saisie.audio == null && !aVocapic) return null;
    return Padding(
      padding: EdgeInsets.only(bottom: YkSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_saisie.image != null)
            ApercuImage(octets: _saisie.image!, onRetirer: () => _saisie.image = null),
          if (_saisie.audio != null) _apercuAudio(context),
          if (aVocapic) ApercuVocapic(sequences: _saisie.vocapic),
        ],
      ),
    );
  }

  Widget _apercuAudio(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: YkSpacing.xs),
      child: Material(
        color: YkColors.surfaceVariant(context),
        borderRadius: BorderRadius.circular(YkRadius.sm),
        child: Padding(
          padding: EdgeInsets.only(left: YkSpacing.sm),
          child: Row(
            children: [
              Icon(Icons.audiotrack_rounded, color: YkColors.accent(context), size: 18),
              SizedBox(width: YkSpacing.sm),
              Expanded(
                child: Text(
                  _saisie.audioNom ?? 'Audio sélectionné',
                  style: YkTypography.bodySm(
                    context,
                  ).copyWith(color: YkColors.textSecondary(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              YkIconButton(
                icon: Icons.close_rounded,
                label: "Retirer l'audio",
                onPressed: () => _saisie.definirAudio(null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Image jointe, avant envoi : vignette carrée de 64 px.
class ApercuImage extends StatelessWidget {
  const ApercuImage({super.key, required this.octets, required this.onRetirer});

  final Uint8List octets;
  final VoidCallback onRetirer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: YkSpacing.xs),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YkRadius.sm),
        child: SizedBox(
          height: 64,
          width: 64,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(octets, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 192),
              Align(
                alignment: Alignment.topRight,
                child: BoutonRetirer(onTap: onRetirer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
