// lib/features/import_epreuve/presentation/import_epreuve_page.dart
//
// L'enseignant photographie une épreuve ; le serveur en extrait les énoncés,
// les questions et les schémas (nettoyés) ; l'enseignant relit, choisit la
// forme de réponse (QCM ou réponse directe), indique les bonnes réponses,
// puis enregistre dans le devoir ou l'exercice.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';

import '../data/import_epreuve_repository.dart';
import 'import_epreuve_controller.dart';

class ImportEpreuvePage extends StatefulWidget {
  const ImportEpreuvePage({super.key, required this.cible, required this.cibleId, this.titreCible = ''});

  final CibleImport cible;
  final int cibleId;
  final String titreCible;

  @override
  State<ImportEpreuvePage> createState() => _ImportEpreuvePageState();
}

class _ImportEpreuvePageState extends State<ImportEpreuvePage> {
  late final ImportEpreuveController _c = ImportEpreuveController(cible: widget.cible, cibleId: widget.cibleId);
  final Map<Object, TextEditingController> _champs = {};

  bool get _estDevoir => widget.cible == CibleImport.devoir;

  TextEditingController _champ(Object cle, String initial) =>
      _champs.putIfAbsent(cle, () => TextEditingController(text: initial));

  @override
  void dispose() {
    for (final c in _champs.values) {
      c.dispose();
    }
    _c.dispose();
    super.dispose();
  }

  Future<void> _prendre(ImageSource source) async {
    final picker = ImagePicker();
    final List<XFile> choisies;
    if (source == ImageSource.camera) {
      final photo = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 2400);
      choisies = [if (photo != null) photo];
    } else {
      choisies = await picker.pickMultiImage(imageQuality: 85, maxWidth: 2400);
    }
    final photos = <PhotoEpreuve>[
      for (final x in choisies) PhotoEpreuve(octets: await x.readAsBytes(), nom: x.name),
    ];
    if (photos.isNotEmpty) _c.ajouterPhotos(photos);
  }

  Future<void> _editer(String titre, String html, ValueChanged<String> enregistrer) async {
    var contenu = html;
    await YkSheet.show(
      context: context,
      title: titre,
      bodyBuilder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YkRichEditor(
            initialHtml: html,
            onChanged: (v) => contenu = v,
            onUploadImage: (_) async => throw UnsupportedError("Téléversement d'image indisponible ici."),
            imageConstraint: const YkFileConstraint(allowedExtensions: ['jpg', 'jpeg', 'png'], maxSizeBytes: 5 * 1024 * 1024),
            label: titre,
            showEmoji: false,
          ),
          SizedBox(height: YkSpacing.md),
          YkButton(
            label: 'Valider',
            onPressed: () {
              enregistrer(contenu);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _enregistrer() async {
    final erreur = await _c.enregistrer();
    if (!mounted) return;
    if (erreur != null) {
      YkSnack.error(context, erreur);
      return;
    }
    YkSnack.success(context, '${_c.nbQuestions} question${_c.nbQuestions > 1 ? 's' : ''} enregistrée${_c.nbQuestions > 1 ? 's' : ''}.');
    context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Scaffold(
        backgroundColor: YkColors.background(context),
        appBar: AppBar(title: Text('Importer depuis des photos', style: YkTypography.h4(context))),
        body: switch (_c.etape) {
          EtapeImport.photos => _etapePhotos(context),
          EtapeImport.analyse => _attente(context, 'Lecture de l\'épreuve…', 'Texte, questions et schémas : cela peut prendre une ou deux minutes.'),
          EtapeImport.enregistrement => _attente(context, 'Enregistrement…', ''),
          EtapeImport.relecture => _etapeRelecture(context),
        },
      ),
    );
  }

  Widget _attente(BuildContext context, String titre, String detail) => Center(
    child: Padding(
      padding: EdgeInsets.all(YkSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          YkProgress(shape: YkProgressShape.circular),
          SizedBox(height: YkSpacing.md),
          Text(titre, style: YkTypography.h4(context), textAlign: TextAlign.center),
          if (detail.isNotEmpty) ...[
            SizedBox(height: YkSpacing.xs),
            Text(detail, style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)), textAlign: TextAlign.center),
          ],
        ],
      ),
    ),
  );

  Widget _etapePhotos(BuildContext context) {
    final plein = _c.photos.length >= ImportEpreuveController.photosMax;
    return ListView(
      padding: EdgeInsets.all(YkSpacing.md),
      children: [
        Text(
          widget.titreCible.isEmpty ? 'Photographiez l\'épreuve' : 'Photographiez l\'épreuve pour « ${widget.titreCible} »',
          style: YkTypography.h3(context),
        ),
        SizedBox(height: YkSpacing.xs),
        Text(
          'Une photo par page, bien droite et éclairée. Les énoncés, les questions et les schémas seront extraits ; '
          'vous pourrez tout relire avant d\'enregistrer.',
          style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
        ),
        if (_c.erreur != null) ...[
          SizedBox(height: YkSpacing.md),
          YkCard(
            variant: YkCardVariant.filled,
            accentColor: YkColors.error,
            child: Text(_c.erreur!, style: YkTypography.bodyMd(context).copyWith(color: YkColors.error)),
          ),
        ],
        SizedBox(height: YkSpacing.md),
        Wrap(
          spacing: YkSpacing.sm,
          runSpacing: YkSpacing.sm,
          children: [
            for (final (i, p) in _c.photos.indexed)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(YkRadius.md),
                    child: Image.memory(p.octets, width: 96, height: 128, fit: BoxFit.cover, cacheWidth: 288),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: YkIconButton(
                      icon: Icons.close_rounded,
                      label: 'Retirer la page ${i + 1}',
                      variant: YkIconButtonVariant.filled,
                      onPressed: () => _c.retirerPhoto(i),
                    ),
                  ),
                ],
              ),
          ],
        ),
        SizedBox(height: YkSpacing.md),
        Row(
          children: [
            Expanded(
              child: YkButton(
                label: 'Prendre une photo',
                icon: Icons.photo_camera_rounded,
                variant: YkButtonVariant.secondary,
                onPressed: plein ? null : () => _prendre(ImageSource.camera),
              ),
            ),
            SizedBox(width: YkSpacing.sm),
            Expanded(
              child: YkButton(
                label: 'Galerie',
                icon: Icons.photo_library_rounded,
                variant: YkButtonVariant.secondary,
                onPressed: plein ? null : () => _prendre(ImageSource.gallery),
              ),
            ),
          ],
        ),
        SizedBox(height: YkSpacing.lg),
        YkButton(
          label: _c.photos.isEmpty ? 'Analyser' : 'Analyser ${_c.photos.length} page${_c.photos.length > 1 ? 's' : ''}',
          icon: Icons.auto_awesome_rounded,
          onPressed: _c.photos.isEmpty ? null : _c.analyser,
        ),
      ],
    );
  }

  Widget _etapeRelecture(BuildContext context) {
    final forme = _c.forme;
    return ListView(
      padding: EdgeInsets.all(YkSpacing.md),
      children: [
        Text(_c.titre.isEmpty ? 'Épreuve lue' : _c.titre, style: YkTypography.h3(context)),
        SizedBox(height: YkSpacing.xxs),
        Text(
          '${_c.exerciceUnique ? 'Un exercice' : '${_c.enonces.length} énoncé${_c.enonces.length > 1 ? 's' : ''}'}'
          ' · ${_c.nbQuestions} question${_c.nbQuestions > 1 ? 's' : ''}'
          '${_c.nbFigures > 0 ? ' · ${_c.nbFigures} schéma${_c.nbFigures > 1 ? 's' : ''}' : ''}',
          style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
        ),
        SizedBox(height: YkSpacing.md),
        YkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Forme de réponse', style: YkTypography.label(context)),
              SizedBox(height: YkSpacing.xs),
              YkSegmented<FormeReponse>(
                segments: [
                  const YkSegment(value: FormeReponse.qcm, label: 'QCM'),
                  YkSegment(value: FormeReponse.directe, label: _estDevoir ? 'Réponse directe' : 'Réponse courte'),
                ],
                selected: forme ?? FormeReponse.qcm,
                onChanged: _c.choisirForme,
              ),
              SizedBox(height: YkSpacing.xs),
              Text(
                switch (forme) {
                  FormeReponse.qcm => 'Corrigé automatiquement : indiquez la bonne proposition de chaque question.',
                  FormeReponse.directe when _estDevoir =>
                    "Corrigé par vous : l'élève joint la photo de son développement. La réponse attendue vous sert de repère.",
                  FormeReponse.directe => "Corrigé automatiquement : indiquez la réponse exacte attendue.",
                  null => 'Choisissez la forme de réponse pour continuer.',
                },
                style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
              ),
            ],
          ),
        ),
        for (final (i, e) in _c.enonces.indexed) ...[
          SizedBox(height: YkSpacing.md),
          _carteEnonce(context, i, e),
        ],
        SizedBox(height: YkSpacing.lg),
        YkButton(
          label: forme == null ? 'Choisissez la forme de réponse' : 'Enregistrer ${_c.nbQuestions} question${_c.nbQuestions > 1 ? 's' : ''}',
          icon: Icons.save_rounded,
          onPressed: forme == null || _c.nbQuestions == 0 ? null : _enregistrer,
        ),
        SizedBox(height: YkSpacing.xl),
      ],
    );
  }

  Widget _carteEnonce(BuildContext context, int index, EnonceBrouillon e) {
    return YkCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Énoncé ${index + 1}', style: YkTypography.label(context))),
              YkIconButton(
                icon: Icons.edit_rounded,
                label: "Modifier l'énoncé",
                variant: YkIconButtonVariant.ghost,
                onPressed: () => _editer("Énoncé ${index + 1}", e.html, (v) => _c.modifierEnonce(e, v)),
              ),
              YkIconButton(
                icon: Icons.delete_outline_rounded,
                label: "Retirer l'énoncé",
                variant: YkIconButtonVariant.ghost,
                onPressed: () => _c.retirerEnonce(e),
              ),
            ],
          ),
          if (e.html.trim().isNotEmpty) YkRichViewer(html: e.html),
          for (final (j, q) in e.questions.indexed) ...[
            SizedBox(height: YkSpacing.sm),
            _carteQuestion(context, e, j, q),
          ],
        ],
      ),
    );
  }

  Widget _carteQuestion(BuildContext context, EnonceBrouillon e, int index, QuestionBrouillon q) {
    final forme = _c.forme;
    return YkCard(
      variant: YkCardVariant.filled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: YkRichViewer(html: q.html)),
              YkIconButton(
                icon: Icons.edit_rounded,
                label: 'Modifier la question',
                variant: YkIconButtonVariant.ghost,
                onPressed: () => _editer('Question ${index + 1}', q.html, (v) => _c.modifierQuestion(q, v)),
              ),
              YkIconButton(
                icon: Icons.delete_outline_rounded,
                label: 'Retirer la question',
                variant: YkIconButtonVariant.ghost,
                onPressed: () => _c.retirerQuestion(e, q),
              ),
            ],
          ),
          SizedBox(height: YkSpacing.xs),
          SizedBox(
            width: 140,
            child: YkTextField(
              controller: _champ((q, 'points'), _formatPoints(q.points)),
              type: YkTextFieldType.number,
              label: 'Points',
              onChanged: (v) => _c.modifierPoints(q, v),
            ),
          ),
          if (forme == FormeReponse.qcm) ..._editeurChoix(context, q),
          if (forme == FormeReponse.directe) ...[
            SizedBox(height: YkSpacing.sm),
            YkTextField(
              controller: _champ((q, 'reponse'), q.reponse),
              type: YkTextFieldType.multiline,
              label: _c.reponseDirecteObligatoire ? 'Réponse attendue' : 'Réponse attendue (repère pour la correction)',
              onChanged: (v) => q.reponse = v,
            ),
          ],
        ],
      ),
    );
  }

  static String _formatPoints(double p) => p == p.roundToDouble() ? p.toStringAsFixed(0) : '$p';

  List<Widget> _editeurChoix(BuildContext context, QuestionBrouillon q) => [
    SizedBox(height: YkSpacing.sm),
    Text('Propositions — touchez le rond de la bonne réponse', style: YkTypography.caption(context)),
    for (final (i, c) in q.choix.indexed)
      Padding(
        padding: EdgeInsets.only(top: YkSpacing.xs),
        child: Row(
          children: [
            YkIconButton(
              icon: q.correcte == i ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
              label: 'Bonne réponse : proposition ${i + 1}',
              variant: YkIconButtonVariant.ghost,
              onPressed: () => _c.marquerCorrecte(q, i),
            ),
            Expanded(
              child: YkTextField(
                controller: _champ(c, c.texte),
                label: 'Proposition ${i + 1}',
                onChanged: (v) => c.texte = v,
              ),
            ),
            YkIconButton(
              icon: Icons.close_rounded,
              label: 'Retirer la proposition ${i + 1}',
              variant: YkIconButtonVariant.ghost,
              onPressed: () => _c.retirerChoix(q, i),
            ),
          ],
        ),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: YkLink(label: 'Ajouter une proposition', onTap: () => _c.ajouterChoix(q)),
    ),
  ];
}
