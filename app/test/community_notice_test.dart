import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application_embeddedsystems/app/app.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter_application_embeddedsystems/app/user_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shows the welcome only after choosing the language, then keeps it in About',
    (tester) async {
      final folder = Directory.systemTemp.createTempSync('lpc-welcome-');
      addTearDown(() => folder.deleteSync(recursive: true));
      final settingsFile = '${folder.path}/settings.sqlite3';
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.runAsync(
        () => rootBundle.loadString('assets/help/lpc17xx_help.json'),
      );
      Widget app() => LPC1768SimulatorApp(
        persistSettings: true,
        settingsPath: settingsFile,
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Sponsored by Farahoosh Pardazan'), findsNothing);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Sponsored by Farahoosh Pardazan'), findsOneWidget);
      expect(
        find.widgetWithText(TextButton, 'Telegram channel'),
        findsOneWidget,
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('Sponsored by Farahoosh Pardazan'), findsNothing);
      expect(find.text('LPC17xx manual tutorial'), findsOneWidget);
      await tester.tap(find.text('Next step'));
      await tester.pumpAndSettle();
      expect(find.text('Find the pin function'), findsOneWidget);
      await tester.tap(find.text('Previous step'));
      await tester.pumpAndSettle();
      expect(find.text('What the manual covers'), findsOneWidget);
      await tester.tap(find.text('Close tutorial'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Sponsored by Farahoosh Pardazan'), findsNothing);
      expect(find.text('LPC17xx manual tutorial'), findsNothing);
      await tester.tap(find.text('Settings').first);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      final faq = find.text('Which manual should I use for the LPC1768?');
      expect(find.text('Open UM10360 PDF'), findsOneWidget);
      await tester.ensureVisible(faq);
      await tester.tap(faq);
      await tester.pumpAndSettle();
      expect(find.textContaining('Use UM10360 Rev. 4.1'), findsOneWidget);
      await tester.ensureVisible(find.text('Start tutorial'));
      await tester.tap(find.text('Start tutorial'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('LPC17xx manual tutorial'), findsOneWidget);
      await tester.tap(find.text('Close tutorial'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('About').first);
      await tester.pumpAndSettle();
      final sponsor = find.text('Sponsored by Farahoosh Pardazan');
      await tester.scrollUntilVisible(
        sponsor,
        220,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('about-content')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(sponsor, findsOneWidget);
      expect(
        find.widgetWithText(TextButton, 'Telegram channel'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextButton, 'GitHub repository'),
        findsOneWidget,
      );
      final qrButtons = find.byTooltip('Show QR code');
      await tester.ensureVisible(qrButtons.last);
      await tester.tap(qrButtons.last);
      await tester.pumpAndSettle();
      final qr = find.byType(QrImageView);
      expect(
        tester.widget<QrImageView>(qr).key,
        ValueKey(Uri.parse('https://github.com/Alireza-iBM/LPC1768-Simulator')),
      );
      final initial = tester.getSize(qr).width;
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      expect(tester.getSize(qr).width, greaterThan(initial));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final saved = UserSettings.open(settingsFile);
      expect(saved.communityWelcomePending, isFalse);
      expect(saved.tutorial.state, TutorialState.skipped);
      saved.close();
    },
  );
}
