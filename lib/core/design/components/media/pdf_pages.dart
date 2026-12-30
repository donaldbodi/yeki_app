import 'dart:typed_data';

import 'pdf_pages_indisponible.dart' if (dart.library.js_interop) 'pdf_pages_web.dart';

/// Document PDF dont les pages sont rendues en images — utilisé sur le web,
/// où le lecteur natif (`flutter_pdfview`) n'existe pas.
abstract class PdfPages {
  static Future<PdfPages> ouvrir(Uint8List octets) => ouvrirPdfPages(octets);

  /// Hauteur / largeur de chaque page.
  List<double> get proportions;

  /// Page [index] (à partir de 0) rendue sur [largeurPixels] de large.
  Future<Uint8List> rendre(int index, int largeurPixels);

  void fermer();
}
