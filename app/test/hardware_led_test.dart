import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';
import 'package:flutter_application_embeddedsystems/features/hardware/pages/board_scene.dart';

void main() {
  testWidgets(
    'S1 toggles on its slider and its socket remains a wiring target',
    (t) async {
      t.view.physicalSize = const Size(1160, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final ops = <Map<String, dynamic>>[];
      const state = BoardSnapshot({
        'exerciseId': 'button_led',
        'lab': {
          'switches': {'S1': 1},
          'wires': [
            ['P2.10', 'S1'],
            ['P1.18', 'LED1'],
          ],
        },
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardView(state, const {}, null, (_) {}, ops.add),
          ),
        ),
      );
      final scene = t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<BoardScene>()
          .single;
      final origin = t.getTopLeft(find.byKey(const ValueKey('board-frame')));
      await t.tapAt(origin + scene.switchBounds['S1']!.center);
      await t.pump();
      expect(ops.single, {'op': 'switch', 'id': 'S1'});
      await t.tapAt(origin + scene.pads['S1']!);
      await t.pump();
      expect(ops, hasLength(1));
    },
  );

  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'LED pixels follow separate GPIO and external levels, including disconnect',
    () async {
      for (final (output, external) in [(0, 0), (1, 1), (1, null), (0, 1)]) {
        final state = BoardSnapshot({
          'exerciseId': 'led_ratio',
          'leds': [
            <String, dynamic>{'id': 'LED1', 'gpio': 'P1.18', 'output': output},
          ],
          'lab': {
            'wires': [
              if (external == output) ['P1.18', 'LED1'],
              ['P1.20', 'LED2'],
            ],
            'levels': {'LED1': external, 'LED2': 0},
          },
        });
        final scene = BoardScene(
          state,
          const {},
          null,
          0,
          .25,
          1,
          true,
          null,
          null,
          false,
        );
        final recorder = ui.PictureRecorder();
        scene.paint(Canvas(recorder), const Size(920, 560));
        final picture = recorder.endRecording();
        final image = await picture.toImage(920, 560);
        final data = (await image.toByteData())!;
        int red(Offset p) =>
            data.getUint8(4 * (p.dy.floor() * 920 + p.dx.floor()));
        expect(red(scene.lights.first) > 200, output == 1);
        expect(red(scene.lamps.first) > 200, external == 1);
        final mid = Offset.lerp(scene.pads['P1.20']!, scene.pads['LED2']!, .5)!;
        expect(scene.wireAt(mid), ('P1.20', 'LED2'));
        expect(scene.world(mid).dx, closeTo(242, .1));
        image.dispose();
        picture.dispose();
      }
    },
  );
}
