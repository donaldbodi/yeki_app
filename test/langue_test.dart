import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yeki/core/i18n/langue.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LangueApp.courante.value = 'fr');

  testWidgets('tr suit la langue choisie et se reconstruit', (tester) async {
    await tester.pumpWidget(
      ValueListenableBuilder<String>(
        valueListenable: LangueApp.courante,
        builder: (_, langue, _) => MaterialApp(
          locale: Locale(langue),
          supportedLocales: const [Locale('fr'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(builder: (context) => Text(tr(context, 'Paramètres'))),
        ),
      ),
    );
    expect(find.text('Paramètres'), findsOneWidget);

    await LangueApp.choisir('en');
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('langue_app'), 'en');
  });

  test('texte absent du dictionnaire : inchangé', () {
    LangueApp.courante.value = 'en';
    expect(trSansContexte('Texte inconnu'), 'Texte inconnu');
  });
}
