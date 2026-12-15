import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_embeddedsystems/app/app.dart';

void main() {
  testWidgets('LPC1768 Simulator loads', (WidgetTester tester) async {
    await tester.pumpWidget(const LPC1768SimulatorApp());

    expect(find.byType(LPC1768SimulatorApp), findsOneWidget);
  });

  testWidgets('dashboard reports the disconnected backend', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const LPC1768SimulatorApp());
    await tester.pump();

    expect(find.text('System Status'), findsOneWidget);
    expect(find.text('Unavailable'), findsWidgets);
    expect(find.text('Not Loaded'), findsNothing);
    expect(find.text('Ready'), findsNothing);
  });
}
