import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_application_embeddedsystems/app/app.dart'
    show LPC1768SimulatorApp;
import 'package:flutter_application_embeddedsystems/app/app_dependencies.dart';
import 'package:flutter_application_embeddedsystems/features/hardware/pages/board_scene.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Run all nine firmware circuits in desktop UI', (t) async {
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(key: key, child: const LPC1768SimulatorApp()),
    );
    final out = Directory('${Directory.current.path}/build/ui_audit')
      ..createSync(recursive: true);
    debugPrint('UI audit ${out.path} ${t.view.physicalSize}');
    Future<void> wait([int ms = 350]) async {
      await t.pump(Duration(milliseconds: ms));
      await t.pump();
    }

    Future<void> save(String id) async {
      await wait(100);
      final img =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 1);
      File('${out.path}/$id.png').writeAsBytesSync(
        (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer
            .asUint8List(),
      );
      img.dispose();
    }

    Future<void> until(bool Function() check, String why, [int n = 100]) async {
      for (int i = 0; i < n; i++) {
        if (check()) return;
        await wait(100);
      }
      await save('failed');
      fail(why);
    }

    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty) {
        await save('failed');
        fail('Missing $f');
      }
      await t.ensureVisible(f);
      await wait(80);
      await t.tap(f);
      await wait();
    }

    Future<void> press(String s) => tap(find.text(s).last);
    await wait(750);
    final backend = t
        .widget<AppDependenciesScope>(find.byType(AppDependenciesScope))
        .dependencies
        .backend;
    addTearDown(() async {
      await backend.stop();
    });
    await until(
      () => backend.isReady,
      'backend ${backend.status} ${backend.lastError}',
    );
    expect(backend.ertsExercises.length, 9);
    await tap(find.byIcon(Icons.play_circle_outline_rounded).first);
    await save('start');
    var prev = 'Custom firmware';
    for (final spec in backend.ertsExercises) {
      final id = spec['id'] as String;
      final title = spec['title'] as String;
      debugPrint('RUN $id');
      await press(prev);
      await press(title);
      await until(
        () => find.text('Load exercise circuit and run').evaluate().isNotEmpty,
        'load $id',
      );
      await press('Load exercise circuit and run');
      await until(
        () =>
            backend.board.exerciseId == id && backend.board.status == 'running',
        'run $id',
        300,
      );
      await tap(find.byIcon(Icons.developer_board_rounded).first);
      await wait(400);
      await save(id);
      BoardScene scene() => t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<BoardScene>()
          .single;
      final board = scene();
      expect(board.state.exerciseId, id);
      final wires = board.state.raw['lab']['wires'] as List;
      if (wires.isNotEmpty) {
        final source = wires.first[0] as String;
        final gpio = board.pins[source.substring(1)] ?? source;
        final dropdowns = t
            .widgetList<DropdownButton<int>>(find.byType(DropdownButton<int>))
            .toList();
        expect('P${dropdowns[0].value}.${dropdowns[1].value}', gpio);
        expect(
          find.text(
            source.contains('.')
                ? 'Virtual GPIO'
                : 'DIP ${source.substring(1)}',
          ),
          findsOneWidget,
        );
        expect(find.text('Disconnect'), findsOneWidget);
      }
      for (final pair in board.state.raw['lab']['wires']) {
        for (final pin in pair) {
          expect(board.pads.containsKey(pin), isTrue);
          expect(board.wireAt(board.pads[pin]!), (pair[0], pair[1]));
        }
      }
      if (id == 'led_ratio') {
        final states = <String>{};
        for (int i = 0; i < 23; i++) {
          final s = scene().state;
          final l = s.raw['lab']['levels'];
          expect(l['LED1'], s.leds[0].output);
          expect(l['LED2'], s.leds[1].output);
          states.add("${l['LED1']}${l['LED2']}");
          await wait(110);
        }
        expect(states.length, 4);
        await press('Disconnect');
        await until(
          () => scene().state.raw['lab']['wires'].length == 1,
          'disconnect',
        );
        await tap(find.byTooltip('Connect'));
        await until(
          () => scene().state.raw['lab']['wires'].length == 2,
          'reconnect',
        );
      } else if (id == 'button_led') {
        bool lit() => scene().state.raw['lab']['levels']['LED1'] == 1;
        expect(lit(), false);
        await t.tapAt(
          t.getTopLeft(find.byKey(const ValueKey('board-frame'))) +
              board.switchBounds['S1']!.center,
        );
        await until(lit, 'S1 did not light');
        await save('S1_on');
        await wait(4400);
        expect(lit(), true);
        await until(() => !lit(), 'S1 timer', 35);
        await save('S1_off');
      } else {
        final serial = ['uart0', 'bluetooth', 'wifi'].contains(id);
        final tab = serial ? 'Serial' : 'Buses';
        if (find.text(tab).hitTestable().evaluate().isEmpty) {
          await press('Board');
        }
        await press(tab);
        if (serial) {
          expect(find.text(id == 'uart0' ? 'UART0' : 'UART3'), findsOneWidget);
          await t.enterText(find.byType(TextField).last, 'OK7');
          await wait();
          await press('Send');
          await wait(450);
          await press('Read firmware TX');
          await save('${id}_echo');
          expect(
            t
                .widgetList<Text>(find.byType(Text))
                .any(
                  (w) =>
                      (w.data ?? '').startsWith('MCU→') &&
                      w.data!.contains('OK7'),
                ),
            true,
          );
        } else if (id == 'ethernet') {
          await press('Send ping');
          await until(
            () => find.text('ICMP echo reply received').evaluate().isNotEmpty,
            'ping',
          );
          await save('ping');
        } else {
          final bus = id == 'can1'
              ? 'CAN'
              : id == 'i2c0'
              ? 'I2C'
              : 'SPI';
          await press(bus);
          if (bus == 'CAN') await press('Send CAN');
          await save('${id}_events');
          final events = backend.board.raw['buses']['events'] as List;
          debugPrint('$id $events');
          expect(events.any((e) => e[1].startsWith(bus)), true);
          expect(find.text('Ethernet virtual link down'), findsNothing);
          final trace = events.toString();
          for (final token in switch (bus) {
            'I2C' => ['ACK', 'Write 5A'],
            'SPI' => ['MISO 5A'],
            _ => ['TX 123', 'RX 321'],
          }) {
            expect(trace, contains(token));
          }
        }
      }
      await tap(find.byIcon(Icons.play_circle_outline_rounded).first);
      await press('Cancel exercise');
      await until(() => backend.board.exerciseId == null, 'cancel $id');
      debugPrint('PASS $id');
      prev = title;
    }
  }, timeout: const Timeout(Duration(minutes: 6)));
}
