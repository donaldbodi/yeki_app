// lib/services/facture_service.dart
// ═══════════════════════════════════════════════════════════════════════════
//  SERVICE DE GÉNÉRATION DE FACTURE PDF - Support Web
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class FactureService {
  /// Police intégrée au PDF : les polices PDF par défaut n'ont ni l'espace
  /// fine des milliers (« 1 500 »), ni le tiret « — », ni certains
  /// caractères accentués — sans elle, la facture échouait ou s'affichait
  /// incomplète.
  static Future<pw.ThemeData> _theme() async {
    final normale = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'));
    final grasse = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'));
    return pw.ThemeData.withFont(base: normale, bold: grasse, italic: normale, boldItalic: grasse);
  }

  /// Télécharge la facture : enregistrement du fichier PDF sur le web,
  /// feuille de partage (Enregistrer dans Fichiers, Drive, WhatsApp…) sur
  /// mobile.
  static Future<void> telechargerFacture({
    required String reference,
    required String clientNom,
    required String clientEmail,
    required String description,
    required int montantLigne,
    required int montantPresentiel,
    required int montantTotal,
    required DateTime date,
    String? departementNom,
    String moyenPaiement = 'Mobile Money',
  }) async {
    final pdf = await _document(
      reference: reference,
      clientNom: clientNom,
      clientEmail: clientEmail,
      description: description,
      montantLigne: montantLigne,
      montantPresentiel: montantPresentiel,
      montantTotal: montantTotal,
      date: date,
      departementNom: departementNom,
      moyenPaiement: moyenPaiement,
    );
    await Printing.sharePdf(bytes: await pdf.save(), filename: 'facture_$reference.pdf');
  }

  /// Affiche la facture dans la fenêtre d'aperçu du système, d'où
  /// l'apprenant peut l'imprimer ou l'enregistrer en PDF — sur le web
  /// comme sur mobile.
  static Future<void> ouvrirFacture({
    required String reference,
    required String clientNom,
    required String clientEmail,
    required String description,
    required int montantLigne,
    required int montantPresentiel,
    required int montantTotal,
    required DateTime date,
    String? departementNom,
    String moyenPaiement = 'Mobile Money',
  }) async {
    final pdf = await _document(
      reference: reference,
      clientNom: clientNom,
      clientEmail: clientEmail,
      description: description,
      montantLigne: montantLigne,
      montantPresentiel: montantPresentiel,
      montantTotal: montantTotal,
      date: date,
      departementNom: departementNom,
      moyenPaiement: moyenPaiement,
    );
    await Printing.layoutPdf(name: 'facture_$reference.pdf', onLayout: (_) => pdf.save());
  }

  static Future<pw.Document> _document({
    required String reference,
    required String clientNom,
    required String clientEmail,
    required String description,
    required int montantLigne,
    required int montantPresentiel,
    required int montantTotal,
    required DateTime date,
    String? departementNom,
    required String moyenPaiement,
  }) async {
    final pdf = pw.Document(theme: await _theme());
    final format = NumberFormat('#,###', 'fr_FR');
    final dateFormat = DateFormat('dd MMMM yyyy', 'fr_FR');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (context) => [
          _buildEnTete(pdf),
          pw.SizedBox(height: 20),
          _buildInfosClient(clientNom, clientEmail, reference, date, dateFormat),
          pw.SizedBox(height: 30),
          _buildTableau(
            description: description,
            montantLigne: montantLigne,
            montantPresentiel: montantPresentiel,
            montantTotal: montantTotal,
            format: format,
          ),
          pw.SizedBox(height: 30),
          _buildFooter(departementNom, moyenPaiement),
        ],
      ),
    );
    return pdf;
  }

  static pw.Widget _buildEnTete(pw.Document pdf) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'YÉKI',
                  style: pw.TextStyle(
                    fontSize: 28,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blue800,
                  ),
                ),
                pw.Text(
                  'Plateforme d\'apprentissage en ligne',
                  style: pw.TextStyle(
                    fontSize: 10,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'FACTURE',
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Acquittée',
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.green700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        pw.Divider(thickness: 2, color: PdfColors.blue800),
      ],
    );
  }

  static pw.Widget _buildInfosClient(
    String nom,
    String email,
    String reference,
    DateTime date,
    DateFormat dateFormat,
  ) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Facturé à',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey600,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(nom, style: pw.TextStyle(fontSize: 12)),
              pw.Text(email, style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
            ],
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'Détails facture',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey600,
                ),
              ),
              pw.SizedBox(height: 4),
              _buildInfoLigne('Référence', reference),
              _buildInfoLigne('Date', dateFormat.format(date)),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildInfoLigne(String label, String value) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.Text(
          '$label : ',
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  static pw.Widget _buildTableau({
    required String description,
    required int montantLigne,
    required int montantPresentiel,
    required int montantTotal,
    required NumberFormat format,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        children: [
          // En-tête tableau
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.blue50,
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(4),
                topRight: pw.Radius.circular(4),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    'Description',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                ),
                pw.Expanded(
                  flex: 1,
                  child: pw.Text(
                    'Montant',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          // Ligne 1 : Formation en ligne — omise si nulle (facture
          // présentiel seul, P9.3 : « ne contenant QUE le prix présentiel »)
          if (montantLigne > 0)
            _buildTableRow('Formation en ligne', montantLigne, format, isFirst: false),
          // Ligne 2 : Frais présentiel (si applicable)
          if (montantPresentiel > 0)
            _buildTableRow('Frais présentiel', montantPresentiel, format, isFirst: montantLigne <= 0),
          // Total
          pw.Divider(thickness: 1),
          _buildTableRow('TOTAL', montantTotal, format, isBold: true),
        ],
      ),
    );
  }

  static pw.Widget _buildTableRow(
    String label,
    int montant,
    NumberFormat format, {
    bool isFirst = true,
    bool isBold = false,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: isFirst
            ? null
            : pw.Border(top: pw.BorderSide(color: PdfColors.grey200)),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            flex: 3,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontWeight: isBold ? pw.FontWeight.bold : null),
            ),
          ),
          pw.Expanded(
            flex: 1,
            child: pw.Text(
              '${format.format(montant)} FCFA',
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontWeight: isBold ? pw.FontWeight.bold : null),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(String? departementNom, String moyenPaiement) {
    return pw.Column(
      children: [
        pw.Divider(thickness: 1),
        pw.SizedBox(height: 20),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Conditions de paiement',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey600,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Paiement effectué via $moyenPaiement',
                  style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
                ),
                pw.Text(
                  'Cette facture fait foi de paiement',
                  style: pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
                ),
              ],
            ),
            if (departementNom != null)
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Formation',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey600,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(departementNom, style: pw.TextStyle(fontSize: 10)),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 30),
        pw.Center(
          child: pw.Text(
            'Merci de votre confiance !',
            style: pw.TextStyle(
              fontSize: 10,
              color: PdfColors.grey500,
              fontStyle: pw.FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }
}