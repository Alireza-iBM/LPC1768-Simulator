import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';
import 'package:flutter_application_embeddedsystems/features/hardware/pages/board_scene.dart';

void main() {
  testWidgets('Drag a module to an arbitrary position and move a wired LED', (
    t,
  ) async {
    t.view.physicalSize = const Size(1250, 1250);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ops = <Map<String, dynamic>>[];
    const state = BoardSnapshot({
      'lab': {
        'wires': [
          ['P1.29', 'LED.IN'],
        ],
        'parts': {
          'LED': [236, 4],
        },
        'levels': {'P1.29': 1, 'LED.IN': 1},
      },
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BoardView(state, const {}, null, (_) {}, ops.add),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final frame = find.byKey(const ValueKey('board-frame'));
    BoardScene scene() =>
        t
                .widget<CustomPaint>(
                  find
                      .descendant(of: frame, matching: find.byType(CustomPaint))
                      .first,
                )
                .painter
            as BoardScene;
    final offset = t.getTopLeft(frame);
    expect(scene().pads.keys, containsAll(['LED.IN', 'P1.29']));
    final at = offset + scene().centers['LED']!;
    await t.dragFrom(at, const Offset(-85, 113));
    await t.pumpAndSettle();
    expect(ops.last['part'], 'LED');
    expect(ops.last['position'], isNot([236, 4]));
    final ledDrag = await t.startGesture(
      t.getCenter(find.byKey(const ValueKey('tray-LED'))),
    );
    await ledDrag.moveBy(const Offset(35, 0));
    await t.pump();
    await ledDrag.moveTo(offset + const Offset(310, 510));
    await t.pump();
    await ledDrag.up();
    await t.pumpAndSettle();
    expect(ops.last['part'], 'LED#2');
    final start = t.getCenter(find.byKey(const ValueKey('tray-RGB')));
    final end = offset + const Offset(450, 554);
    final drag = await t.startGesture(start);
    await drag.moveBy(const Offset(35, 0));
    await t.pump();
    await drag.moveTo(end);
    await t.pump();
    await drag.up();
    await t.pumpAndSettle();
    expect(ops.last['part'], 'RGB');
    final world = scene().world(end - offset);
    expect(ops.last['position'], [world.dx.round(), world.dy.round()]);
    final gpioBit = find.byWidgetPredicate(
      (widget) => widget is DropdownButton<int> && widget.items?.length == 32,
    );
    await t.tap(gpioBit);
    await t.pumpAndSettle();
    final bit29 = find.text('29');
    await t.scrollUntilVisible(
      bit29,
      180,
      scrollable: find.byType(Scrollable).last,
    );
    await t.tap(bit29);
    await t.pumpAndSettle();
    await t.tap(find.text('Disconnect'));
    await t.pump();
    expect(ops.last, {'op': 'remove', 'a': 'P1.29', 'b': 'LED.IN'});
  });

  testWidgets('eight selectable independent LED terminals', (t) async {
    t.view.physicalSize = const Size(1280, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ids = [for (int i = 1; i <= 8; i++) i == 1 ? 'LED' : 'LED#$i'];
    final state = BoardSnapshot({
      'lab': {
        'parts': {
          for (int i = 0; i < 8; i++)
            ids[i]: [-255 + 170 * (i % 4), 483 + 150 * (i ~/ 4)],
        },
        'wires': [
          for (int i = 0; i < 8; i++) ['P2.$i', '${ids[i]}.IN'],
        ],
        'levels': {for (int i = 0; i < 8; i++) '${ids[i]}.IN': i % 2},
      },
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BoardView(state, const {}, null, (_) {}, (_) {}),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final painter = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<BoardScene>()
        .single;
    expect(painter.centers.length, 8);
    for (final id in ids) {
      expect(painter.pads.containsKey('$id.IN'), isTrue);
    }
    await t.tap(find.text('LED.IN').first);
    await t.pumpAndSettle();
    final terminal = find.text('LED#8.IN').last;
    await t.ensureVisible(terminal);
    await t.tap(terminal);
    await t.pumpAndSettle();
    expect(find.text('LED#8.IN'), findsOneWidget);
  });
  testWidgets('wheel zoom and disconnect a wire on the bench', (t) async {
    t.view.physicalSize = const Size(1100, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ops = <Map<String, dynamic>>[];
    const state = BoardSnapshot({
      'lab': {
        'parts': {
          'LED': [-435, 250],
        },
        'wires': [
          ['P1.29', 'LED.IN'],
        ],
      },
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BoardView(state, const {}, null, (_) {}, ops.add)),
      ),
    );
    final frame = find.byKey(const ValueKey('board-frame'));
    BoardScene scene() => t
        .widgetList<CustomPaint>(
          find.descendant(of: frame, matching: find.byType(CustomPaint)),
        )
        .map((w) => w.painter)
        .whereType<BoardScene>()
        .single;
    final start = scene().zoom;
    await t.sendEventToBinding(
      PointerScrollEvent(
        position: t.getCenter(frame),
        scrollDelta: const Offset(0, -120),
      ),
    );
    await t.pumpAndSettle();
    expect(scene().zoom, greaterThan(start));
    final location = scene().world(scene().centers['LED']!);
    expect(location.dx, closeTo(-435, 1));
    await t.tap(find.byTooltip('Reset view'));
    await t.pumpAndSettle();
    final draw = scene();
    final a = draw.pads['P1.29']!, b = draw.pads['LED.IN']!;
    final between = Offset.lerp(a, b, .5)!;
    final candidates = [
      for (var y = 0.0; y < 24; ++y) between.translate(0, -y),
    ];
    final path = candidates.firstWhere((point) => draw.wireAt(point) != null);
    await t.tapAt(t.getTopLeft(frame) + path);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Disconnect selected wire'));
    expect(ops.single, {'op': 'remove', 'a': 'P1.29', 'b': 'LED.IN'});
  });
}
