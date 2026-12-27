import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';
import '../actions/yk_icon_button.dart';
import '../data/yk_progress.dart';
import 'pdf_pages.dart';

/// Pages d'un PDF en défilement vertical, avec zoom — version web de
/// `YkPdfViewer` (qui ajoute filigrane et numéro de page).
class YkPdfPagesView extends StatefulWidget {
  const YkPdfPagesView({
    super.key,
    required this.octets,
    required this.onPageChanged,
    this.initialPage = 0,
  });

  final Uint8List octets;
  final int initialPage;
  final void Function(int page, int total) onPageChanged;

  @override
  State<YkPdfPagesView> createState() => _YkPdfPagesViewState();
}

class _YkPdfPagesViewState extends State<YkPdfPagesView> {
  static const double _espace = 8;

  /// 1 = toute la largeur disponible.
  static const List<double> _zooms = [0.5, 0.75, 1, 1.5, 2, 3];

  final ScrollController _vertical = ScrollController();
  final ScrollController _horizontal = ScrollController();
  PdfPages? _document;
  bool _erreur = false;
  int _zoom = _zooms.indexOf(1);
  int _page = -1;
  double _largeur = 0;

  @override
  void initState() {
    super.initState();
    _vertical.addListener(_suivrePage);
    _ouvrir();
  }

  @override
  void didUpdateWidget(YkPdfPagesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.octets, widget.octets)) _ouvrir();
  }

  @override
  void dispose() {
    _document?.fermer();
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  Future<void> _ouvrir() async {
    final octets = widget.octets;
    _document?.fermer();
    _document = null;
    _erreur = false;
    _page = -1;
    try {
      // Copie : pdf.js s'approprie le tampon qu'on lui donne.
      final document = await PdfPages.ouvrir(Uint8List.fromList(octets));
      if (!mounted || !identical(octets, widget.octets)) return document.fermer();
      setState(() => _document = document);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_vertical.hasClients) return;
        if (widget.initialPage > 0) _vertical.jumpTo(_debut(widget.initialPage));
        _suivrePage();
      });
    } catch (e) {
      debugPrint('YkPdfPagesView : $e');
      if (mounted && identical(octets, widget.octets)) setState(() => _erreur = true);
    }
  }

  double _hauteur(int i) => _largeur * _document!.proportions[i] + _espace;

  double _debut(int page) {
    var y = 0.0;
    for (var i = 0; i < page && i < _document!.proportions.length; i++) {
      y += _hauteur(i);
    }
    return math.min(y, _vertical.position.maxScrollExtent);
  }

  void _suivrePage() {
    final document = _document;
    if (document == null || !_vertical.hasClients || _largeur == 0) return;
    final total = document.proportions.length;
    final position = _vertical.position;
    var page = total - 1;
    if (position.pixels < position.maxScrollExtent - 1) {
      // Page au milieu de l'écran.
      var y = position.pixels + position.viewportDimension / 2;
      page = 0;
      while (page < total - 1 && y > _hauteur(page)) {
        y -= _hauteur(page);
        page++;
      }
    }
    if (page == _page) return;
    _page = page;
    widget.onPageChanged(page, total);
  }

  void _zoomer(int zoom) {
    final rapport = _zooms[zoom] / _zooms[_zoom];
    final y = _vertical.offset * rapport;
    setState(() => _zoom = zoom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_vertical.hasClients) {
        _vertical.jumpTo(y.clamp(0.0, _vertical.position.maxScrollExtent));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final document = _document;
    if (_erreur) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(YkSpacing.lg),
          child: Text(
            "Ce PDF n'a pas pu être affiché.",
            style: YkTypography.bodyMd(context).copyWith(color: YkColors.textSecondary(context)),
          ),
        ),
      );
    }
    if (document == null) return const Center(child: YkProgress(shape: YkProgressShape.circular));

    return ColoredBox(
      color: YkColors.surfaceVariant(context),
      child: LayoutBuilder(
        builder: (context, contraintes) {
          _largeur = contraintes.maxWidth * _zooms[_zoom];
          final pixels = _largeur * MediaQuery.devicePixelRatioOf(context);
          return Stack(
            children: [
              Scrollbar(
                controller: _horizontal,
                thumbVisibility: _largeur > contraintes.maxWidth,
                child: SingleChildScrollView(
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(_largeur, contraintes.maxWidth),
                    height: contraintes.maxHeight,
                    child: ListView.builder(
                      controller: _vertical,
                      itemCount: document.proportions.length,
                      itemExtentBuilder: (i, _) => _hauteur(i),
                      itemBuilder: (_, i) => Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: _espace),
                          child: SizedBox(
                            width: _largeur,
                            // Au-delà, les toiles dépassent les limites de Safari.
                            child: _Page(
                              document: document,
                              index: i,
                              pixels: math.min(pixels.round(), 2400),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: YkSpacing.sm,
                right: YkSpacing.sm,
                child: Column(
                  children: [
                    YkIconButton(
                      icon: Icons.zoom_in_rounded,
                      label: 'Agrandir',
                      variant: YkIconButtonVariant.glass,
                      onPressed: _zoom < _zooms.length - 1 ? () => _zoomer(_zoom + 1) : null,
                    ),
                    SizedBox(height: YkSpacing.xs),
                    YkIconButton(
                      icon: Icons.zoom_out_rounded,
                      label: 'Réduire',
                      variant: YkIconButtonVariant.glass,
                      onPressed: _zoom > 0 ? () => _zoomer(_zoom - 1) : null,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Page extends StatefulWidget {
  const _Page({required this.document, required this.index, required this.pixels});

  final PdfPages document;
  final int index;
  final int pixels;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    _rendre();
  }

  @override
  void didUpdateWidget(_Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pixels != widget.pixels || oldWidget.document != widget.document) _rendre();
  }

  Future<void> _rendre() async {
    final pixels = widget.pixels;
    final document = widget.document;
    // Défilement rapide ou redimensionnement : ne rend que ce qui reste affiché.
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (!mounted || pixels != widget.pixels || document != widget.document) return;
    try {
      final image = await document.rendre(widget.index, pixels);
      if (mounted && pixels == widget.pixels && document == widget.document) {
        setState(() => _image = image);
      }
    } catch (e) {
      debugPrint('Page ${widget.index + 1} du PDF : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return ColoredBox(
      color: Colors.white,
      child: image == null
          ? const Align(
              // En haut : le milieu d'une page large est hors de l'écran.
              alignment: Alignment(0, -0.7),
              child: YkProgress(shape: YkProgressShape.circular, size: 28),
            )
          : Image.memory(
              image,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              semanticLabel: 'Page ${widget.index + 1}',
            ),
    );
  }
}
