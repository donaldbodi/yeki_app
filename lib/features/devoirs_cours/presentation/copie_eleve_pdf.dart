// lib/features/devoirs_cours/presentation/copie_eleve_pdf.dart
//
// Copie complète d'un élève (devoir) en PDF, pour la correction manuelle :
// énoncés, questions, réponses écrites et photos des développements. Construite
// dans l'application à partir du détail de la soumission (le serveur n'a pas
// de bibliothèque PDF), puis partagée ou enregistrée.

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// HTML de l'éditeur → texte : les formules gardent leur LaTeX entre $…$.
String texteDepuisHtml(String html) {
  var t = html.replaceAllMapped(
    RegExp(r'<span[^>]*data-latex="([^"]*)"[^>]*>.*?</span>', dotAll: true),
    (m) => ' \$${m[1]}\$ ',
  );
  t = t.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  t = t.replaceAll(RegExp(r'</p>|</li>|</h\d>', caseSensitive: false), '\n');
  t = t.replaceAll(RegExp(r'<[^>]+>'), '');
  const entites = {'&amp;': '&', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#x27;': "'", '&#39;': "'", '&nbsp;': ' '};
  entites.forEach((k, v) => t = t.replaceAll(k, v));
  return t.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n\s*\n+'), '\n\n').trim();
}

/// Adresses des schémas (`yk-image`) d'un HTML.
List<String> imagesDepuisHtml(String html) => [
  for (final m in RegExp(r'<img[^>]*src="([^"]+)"', caseSensitive: false).allMatches(html)) m[1]!,
];

/// Style de texte du PDF (sans écrire de style en dur, voir tool/check_design_system.sh).
typedef _Style = pw.TextStyle;

// Police du thème du document (Plus Jakarta Sans) conservée : pas de police ici.
pw.TextStyle _s(double taille, {bool gras = false, PdfColor? couleur}) =>
    _Style(fontSize: taille, fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal, color: couleur);

Future<Uint8List?> _telecharger(String url) async {
  try {
    final r = await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    return r.data == null ? null : Uint8List.fromList(r.data!);
  } catch (_) {
    return null;
  }
}

/// Construit le PDF de la copie à partir de `GET /soumissions/<id>/detail/`.
Future<Uint8List> construireCopiePdf(Map<String, dynamic> detail) async {
  final normale = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'));
  final grasse = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'));
  final theme = pw.ThemeData.withFont(base: normale, bold: grasse);

  final enonces = [
    for (final e in detail['enonces'] as List? ?? const []) Map<String, dynamic>.from(e as Map),
  ]..sort((a, b) => ((a['ordre'] as num?) ?? 0).compareTo((b['ordre'] as num?) ?? 0));
  final reponses = [
    for (final r in detail['reponses'] as List? ?? const []) Map<String, dynamic>.from(r as Map),
  ];

  // Toutes les images d'abord (schémas des énoncés, photos des réponses).
  final adresses = <String>{
    for (final e in enonces) ...imagesDepuisHtml(e['contenu'] as String? ?? ''),
    for (final r in reponses) ...imagesDepuisHtml(r['question_enonce'] as String? ?? ''),
    for (final r in reponses)
      if (r['photo_url'] is String) r['photo_url'] as String,
  };
  final images = <String, pw.MemoryImage>{};
  await Future.wait(adresses.map((u) async {
    final octets = await _telecharger(u);
    if (octets != null) images[u] = pw.MemoryImage(octets);
  }));

  List<pw.Widget> blocHtml(String html, {double largeurImage = 320}) => [
    if (texteDepuisHtml(html).isNotEmpty) pw.Text(texteDepuisHtml(html), style: _s(11)),
    for (final u in imagesDepuisHtml(html))
      if (images[u] != null)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          child: pw.Image(images[u]!, width: largeurImage),
        ),
  ];

  final eleve = '${detail['apprenant_nom'] ?? detail['apprenant_username'] ?? ''}';
  final titre = '${detail['devoir_titre'] ?? 'Devoir'}';
  final doc = pw.Document(title: 'Copie — $eleve', author: 'Yéki');
  doc.addPage(
    pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (ctx) => pw.Text('$titre — $eleve', style: _s(9, couleur: PdfColors.grey700)),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}', style: _s(9, couleur: PdfColors.grey700)),
      ),
      build: (ctx) {
        final contenu = <pw.Widget>[
          pw.Text(titre, style: _s(18, gras: true)),
          pw.SizedBox(height: 4),
          pw.Text('Élève : $eleve', style: _s(11)),
          if ('${detail['soumis_le'] ?? ''}'.isNotEmpty)
            pw.Text('Remis le : ${'${detail['soumis_le']}'.split('T').first}', style: _s(11)),
          pw.SizedBox(height: 12),
        ];
        var numero = 0;
        for (final e in enonces) {
          final ordre = (e['ordre'] as num?)?.toInt() ?? 1;
          contenu
            ..add(pw.Text('Énoncé $ordre', style: _s(13, gras: true)))
            ..addAll(blocHtml(e['contenu'] as String? ?? ''))
            ..add(pw.SizedBox(height: 8));
          for (final r in reponses.where((r) => ((r['enonce_ordre'] as num?)?.toInt() ?? 1) == ordre)) {
            numero++;
            final reponse = '${r['reponse'] ?? ''}'.trim();
            contenu
              ..add(pw.Text('Question $numero (${r['points_max']} pt)', style: _s(11, gras: true)))
              ..addAll(blocHtml(r['question_enonce'] as String? ?? '', largeurImage: 260))
              ..add(pw.SizedBox(height: 4))
              ..add(
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.all(8),
                  color: PdfColors.grey100,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(reponse.isEmpty ? '(pas de réponse écrite)' : reponse, style: _s(11)),
                      if (r['photo_url'] is String && images[r['photo_url']] != null)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 6),
                          child: pw.Image(images[r['photo_url']]!, width: 440),
                        ),
                    ],
                  ),
                ),
              )
              ..add(pw.SizedBox(height: 12));
          }
        }
        return contenu;
      },
    ),
  );
  return doc.save();
}

/// Construit la copie et la propose au partage / à l'enregistrement.
Future<void> partagerCopiePdf(Map<String, dynamic> detail) async {
  final octets = await construireCopiePdf(detail);
  final nom = '${detail['apprenant_username'] ?? 'eleve'}_${detail['id'] ?? ''}'.replaceAll(RegExp(r'[^\w-]'), '_');
  await Printing.sharePdf(bytes: octets, filename: 'copie_$nom.pdf');
}
