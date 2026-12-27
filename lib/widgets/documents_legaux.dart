// lib/widgets/documents_legaux.dart
//
// Liens vers les documents légaux publiés sur le site (conditions
// d'utilisation, politique de confidentialité), ouverts dans le navigateur.

import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:yeki/core/design/components/components.dart';
import 'package:yeki/core/design/tokens/tokens.dart';

class DocumentsLegaux {
  DocumentsLegaux._();

  static const conditions = 'https://yekigroupe.com/conditions/';
  static const confidentialite = 'https://yekigroupe.com/confidentialite/';

  static Future<void> ouvrir(BuildContext context, String url) async {
    final ouvert = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ouvert && context.mounted) YkSnack.error(context, "Impossible d'ouvrir $url");
  }
}

/// « En créant un compte, vous acceptez… » avec les deux liens.
class MentionDocumentsLegaux extends StatelessWidget {
  const MentionDocumentsLegaux({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'En créant votre compte, vous acceptez :',
          style: YkTypography.bodySm(context).copyWith(color: YkColors.textSecondary(context)),
        ),
        SizedBox(height: YkSpacing.xxs),
        Wrap(
          spacing: YkSpacing.md,
          runSpacing: YkSpacing.xxs,
          children: [
            YkLink(
              label: "Conditions d'utilisation",
              external: true,
              onTap: () => DocumentsLegaux.ouvrir(context, DocumentsLegaux.conditions),
            ),
            YkLink(
              label: 'Politique de confidentialité',
              external: true,
              onTap: () => DocumentsLegaux.ouvrir(context, DocumentsLegaux.confidentialite),
            ),
          ],
        ),
      ],
    );
  }
}
