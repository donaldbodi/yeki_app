import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'pdf_pages.dart';

// pdf.js (Mozilla, licence Apache 2.0), hébergé dans `web/pdfjs/` et chargé à
// la première ouverture d'un PDF. Version « legacy » : navigateurs anciens.

extension type _PdfJs(JSObject _) implements JSObject {
  @JS('GlobalWorkerOptions')
  external _OptionsWorker get optionsWorker;
  external _Chargement getDocument(_Source source);
}

extension type _OptionsWorker(JSObject _) implements JSObject {
  external set workerSrc(String url);
}

extension type _Source._(JSObject _) implements JSObject {
  external factory _Source({JSUint8Array data, bool isEvalSupported});
}

extension type _Chargement(JSObject _) implements JSObject {
  external JSPromise<_Document> get promise;
  external JSPromise<JSAny?> destroy();
}

extension type _Document(JSObject _) implements JSObject {
  external int get numPages;
  external JSPromise<_Page> getPage(int numero);
}

extension type _Page(JSObject _) implements JSObject {
  external _Cadre getViewport(_OptionsCadre options);
  external _Rendu render(_OptionsRendu options);
}

extension type _OptionsCadre._(JSObject _) implements JSObject {
  external factory _OptionsCadre({double scale});
}

extension type _Cadre(JSObject _) implements JSObject {
  external double get width;
  external double get height;
}

extension type _OptionsRendu._(JSObject _) implements JSObject {
  external factory _OptionsRendu({web.CanvasRenderingContext2D canvasContext, _Cadre viewport});
}

extension type _Rendu(JSObject _) implements JSObject {
  external JSPromise<JSAny?> get promise;
}

Future<_PdfJs>? _pdfJs;

Future<_PdfJs> _charger() async {
  try {
    return await (_pdfJs ??= () async {
      String url(String fichier) => Uri.parse(web.document.baseURI).resolve('pdfjs/$fichier').toString();
      final module = _PdfJs(await importModule(url('pdf.min.mjs').toJS).toDart);
      module.optionsWorker.workerSrc = url('pdf.worker.min.mjs');
      return module;
    }());
  } catch (_) {
    _pdfJs = null; // coupure réseau : nouvel essai à la prochaine ouverture
    rethrow;
  }
}

Future<PdfPages> ouvrirPdfPages(Uint8List octets) async {
  final pdfJs = await _charger();
  final chargement = pdfJs.getDocument(_Source(data: octets.toJS, isEvalSupported: false));
  final document = await chargement.promise.toDart;
  final pages = await Future.wait([
    for (var i = 1; i <= document.numPages; i++) document.getPage(i).toDart,
  ]);
  return _PdfPagesWeb(chargement, pages);
}

class _PdfPagesWeb implements PdfPages {
  _PdfPagesWeb(this._chargement, this._pages);

  final _Chargement _chargement;
  final List<_Page> _pages;

  @override
  late final List<double> proportions = [
    for (final page in _pages)
      () {
        final cadre = page.getViewport(_OptionsCadre(scale: 1));
        return cadre.height / cadre.width;
      }(),
  ];

  @override
  Future<Uint8List> rendre(int index, int largeurPixels) async {
    final page = _pages[index];
    final echelle = largeurPixels / page.getViewport(_OptionsCadre(scale: 1)).width;
    final cadre = page.getViewport(_OptionsCadre(scale: echelle));
    final toile = web.HTMLCanvasElement()
      ..width = cadre.width.round()
      ..height = cadre.height.round();
    final contexte = toile.getContext('2d')! as web.CanvasRenderingContext2D;
    await page.render(_OptionsRendu(canvasContext: contexte, viewport: cadre)).promise.toDart;

    final url = toile.toDataURL('image/jpeg', 0.92.toJS);
    // Libère la mémoire de la toile tout de suite (Safari la limite).
    toile
      ..width = 0
      ..height = 0;
    return UriData.parse(url).contentAsBytes();
  }

  @override
  void fermer() {
    _chargement.destroy();
  }
}
