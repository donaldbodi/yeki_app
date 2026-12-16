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
          YkTextField(
            controller: _saisie.texte,
            type: YkTextFieldType.multiline,
            maxLines: 4,
            autofocus: widget.autofocus,
            hint: 'Décrivez votre question ou difficulté...',
          ),
          SizedBox(height: YkSpacing.sm),
          Row(
            children: [
              Expanded(
                child: BoutonMedia(
                  icone: Icons.image_outlined,
                  label: 'Image',
                  couleur: YkColors.info,
                  onTap: occupe ? null : _choisirImage,
                ),
              ),
              SizedBox(width: YkSpacing.xs),
              Expanded(
                child: BoutonMedia(
                  icone: Icons.audiotrack_rounded,
                  label: 'Audio',
                  couleur: YkColors.success,
                  onTap: occupe ? null : _choisirAudio,
                ),
              ),
              SizedBox(width: YkSpacing.xs),
              Expanded(
                child: BoutonMedia(
                  icone: Icons.record_voice_over_rounded,
                  label: 'Vocapic',
                  couleur: YkColors.accent(context),
                  onTap: occupe ? null : () => ouvrirEditeurVocapic(context, _saisie.vocapic),
                ),
              ),
            ],
          ),
          if (_saisie.image != null)
            ApercuImage(octets: _saisie.image!, onRetirer: () => _saisie.image = null),
          if (_saisie.audio != null) _apercuAudio(context),
          ApercuVocapic(sequences: _saisie.vocapic),
          SizedBox(height: YkSpacing.md),
          YkButton(
            label: 'Poster la préoccupation',
            icon: Icons.send_rounded,
            isLoading: _envoi,
            onPressed: occupe ? null : _envoyer,
          ),
          SizedBox(height: YkSpacing.xs),
          YkButton(
            label: 'Garder pour plus tard',
            icon: Icons.schedule_send_rounded,
            variant: YkButtonVariant.tertiary,
            isLoading: _enregistrement,
            onPressed: occupe ? null : _mettreEnAttente,
          ),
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

/// Bouton « joindre » (image, audio, Vocapic) des formulaires du forum.
class BoutonMedia extends StatelessWidget {
  const BoutonMedia({
    super.key,
    required this.icone,
    required this.label,
    required this.couleur,
    required this.onTap,
  });

  final IconData icone;
  final String label;
  final Color couleur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: couleur.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(YkRadius.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: YkSpacing.sm, horizontal: YkSpacing.xs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 16, color: couleur),
              SizedBox(width: YkSpacing.xxs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YkTypography.bodySm(context).copyWith(color: couleur),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Image jointe, avant envoi.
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
          height: 80,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(octets, fit: BoxFit.cover, gaplessPlayback: true),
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
