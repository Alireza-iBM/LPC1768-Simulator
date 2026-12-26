import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/app/app_dependencies.dart';
import 'package:flutter_application_embeddedsystems/app/user_settings.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';
import 'package:flutter_application_embeddedsystems/features/simulator/pages/simulator_page.dart';

class _ExerciseBackend extends BackendController {
  _ExerciseBackend() {
    status = BackendStatus.ready;
    ertsExercises = const [
      {'id': 'bluetooth', 'title': 'Bluetooth', 'hint': 'Use UART3'},
    ];
  }

  String? submittedSource;
  String? canceled;

  @override
  Future<Map<String, dynamic>> getExerciseSource(String id) async {
    expect(id, 'bluetooth');
    return {'source': 'int main(void) { for (;;) {} }'};
  }

  @override
  Future<Map<String, dynamic>> runExercise(
    String id, {
    String? source,
    Map<String, String>? files,
  }) async {
    expect(id, 'bluetooth');
    submittedSource = source;
    snapshot = {'status': 'running', 'loaded': true, 'exerciseId': id};
    notifyListeners();
    return snapshot!;
  }

  @override
  Future<Map<String, dynamic>> cancelExercise(String id) async {
    canceled = id;
    snapshot = {'status': 'empty', 'loaded': false};
    notifyListeners();
    return snapshot!;
  }
}

void main() {
  testWidgets(
    'loads exercise source, runs edits, and cancels the active exercise',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final backend = _ExerciseBackend();
      final settings = UserSettings.open(':memory:');
      addTearDown(settings.close);
      final customSource = TextEditingController(text: 'custom program draft');
      addTearDown(backend.dispose);
      addTearDown(customSource.dispose);

      await tester.pumpWidget(
        AppDependenciesScope(
          dependencies: AppDependencies.live(backend, settings: settings),
          child: MaterialApp(
            home: Scaffold(body: SimulatorPage(sourceController: customSource)),
          ),
        ),
      );

      await tester.tap(find.text('Custom firmware'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bluetooth').last);
      await tester.pumpAndSettle();

      final editor = find.byType(TextField);
      expect(
        tester.widget<TextField>(editor).controller!.text,
        'int main(void) { for (;;) {} }',
      );
      expect(find.text('Cancel exercise'), findsNothing);
      const edited = 'int main(void) { while (1) {} }';
      await tester.enterText(editor, edited);
      await tester.tap(find.text('Save exercise draft'));
      await tester.pumpAndSettle();
      expect(settings.exerciseDraft('bluetooth'), contains(edited));
      await tester.tap(find.text('Load exercise circuit and run'));
      await tester.pumpAndSettle();
      expect(backend.submittedSource, edited);
      expect(customSource.text, 'custom program draft');

      await tester.tap(find.text('Cancel exercise'));
      await tester.pumpAndSettle();
      expect(backend.canceled, 'bluetooth');
      expect(find.text('Cancel exercise'), findsNothing);
      expect(tester.widget<TextField>(editor).controller!.text, edited);
    },
  );
}
