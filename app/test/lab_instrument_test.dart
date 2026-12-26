import 'package:flutter/material.dart';
import 'package:flutter_application_embeddedsystems/app/app_dependencies.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';
import 'package:flutter_application_embeddedsystems/features/hardware/pages/hardware_page.dart';
import 'package:flutter_test/flutter_test.dart';

class _InstrumentBackend extends BackendController {
  _InstrumentBackend() {
    status = BackendStatus.ready;
    boardModel = 'OM11043';
    snapshot = {
      'boardModel': 'om11043',
      'status': 'empty',
      'lab': <String, dynamic>{},
    };
  }

  Map<String, dynamic>? request;

  @override
  Future<Map<String, dynamic>> patchLab(Map<String, dynamic> op) async {
    request = op;
    snapshot = {
      ...snapshot!,
      'lab': {
        'parts': {'DMM': 0},
        'tools': {'voltage': 3.3, 'linked': true},
      },
      'connectedInstrument': 'DMM',
    };
    notifyListeners();
    return snapshot!;
  }
}

void main() {
  testWidgets('connects the selected instrument and opens its live monitor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = _InstrumentBackend();
    addTearDown(backend.dispose);
    await tester.pumpWidget(
      AppDependenciesScope(
        dependencies: AppDependencies.live(backend),
        child: const MaterialApp(home: Scaffold(body: HardwarePage())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect lab instrument'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Scope'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meter').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect and monitor'));
    await tester.pumpAndSettle();
    expect(backend.request, {'op': 'connectInstrument', 'kind': 'DMM'});
    expect(find.text('3.300 V'), findsOneWidget);
  });
}
