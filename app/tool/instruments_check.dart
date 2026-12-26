import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';

import '../lib/main.dart' as app;
import '../lib/features/hardware/pages/board_scene.dart';

final log = File('bench-gui.log');
void record(Object s) => log.writeAsStringSync('$s\n', mode: FileMode.append);
Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
Element find(bool Function(Widget) match) {
  final items = <Element>[];
  void visit(Element e) {
    if (match(e.widget)) items.add(e);
    e.visitChildren(visit);
  }

  visit(WidgetsBinding.instance.rootElement!);
  if (items.isEmpty) {
    void show(Element e) {
      final w = e.widget;
      if (w is Text) record(w.data ?? '');
      e.visitChildren(show);
    }

    show(WidgetsBinding.instance.rootElement!);
  }
  if (items.length > 1 &&
      (items.first.widget is Text) &&
      (items.first.widget as Text).data == 'Simulator')
    return items[1];
  return items.first;
}

int pointer = 100;
Future<void> tap(String name) async {
  record('Locate $name');
  final e = find((w) => w is Text && w.data == name);
  await Scrollable.ensureVisible(e, alignment: .5);
  await wait(180);
  final box = e.renderObject! as RenderBox;
  final point = box.localToGlobal(box.size.center(Offset.zero));
  final b = WidgetsBinding.instance;
  pointer++;
  b.handlePointerEvent(PointerDownEvent(pointer: pointer, position: point));
  await wait(80);
  b.handlePointerEvent(PointerUpEvent(pointer: pointer, position: point));
  await wait(450);
}

Future<void> main() async {
  app.main();
  log.writeAsStringSync('Windows Flutter test\n');
  try {
    await wait(2700);
    await tap('Simulator');
    final field = find((w) => w is TextField).widget as TextField;
    field.controller!.text = File('../instruments.c').readAsStringSync();
    await wait(400);
    await tap('Compile & load');
    await wait(1800);
    record(
      find((w) => w is Text && (w.data ?? '').contains('succeeded')).widget,
    );

    await tap('Hardware');
    await tap('Serial');
    await tap('ESP8266 · Virtual network');
    await tap('Board');
    await tap('Breadboard');
    final frame = find((w) => w.key == const ValueKey('board-frame'));
    await Scrollable.ensureVisible(frame, alignment: .5);
    await wait(350);
    BoardScene current() =>
        (find((w) => w is CustomPaint && w.painter is BoardScene).widget
                    as CustomPaint)
                .painter
            as BoardScene;
    final box = frame.renderObject! as RenderBox;
    Offset global(Offset pos) => box.localToGlobal(pos);
    Future<void> drag(Offset a, Offset b) async {
      final binding = WidgetsBinding.instance;
      pointer++;
      binding.handlePointerEvent(
        PointerDownEvent(pointer: pointer, position: a),
      );
      var old = a;
      for (int j = 1; j <= 12; j++) {
        final pos = Offset.lerp(a, b, j / 12)!;
        binding.handlePointerEvent(
          PointerMoveEvent(pointer: pointer, position: pos, delta: pos - old),
        );
        old = pos;
        await wait(15);
      }
      binding.handlePointerEvent(PointerUpEvent(pointer: pointer, position: b));
      await wait(270);
    }

    void check(bool ok, String label) {
      if (!ok) throw StateError(label);
      record('PASS $label');
    }

    Map lab() => current().state.raw['lab'];
    Future<void> photo(String name) async {
      await WidgetsBinding.instance.endOfFrame;
      final image = await (frame.renderObject! as RenderRepaintBoundary)
          .toImage(pixelRatio: 1.55);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    }

    await photo('bench-tray');
    int slot = 0;
    for (final id in ['LA', 'DMM', 'GEN', 'SERVO', 'SCOPE']) {
      final src =
          find((w) => w.key == ValueKey('tray-$id')).renderObject! as RenderBox;
      final a = src.localToGlobal(src.size.center(Offset.zero)),
          b = global(current().bays[slot]!);
      record('$id $a to $b');
      await drag(a, b);
      check(lab()['parts'][id] == slot, 'drop $id');
      slot++;
    }
    await photo('bench-placed');
    int total = 0;
    for (final pair in [
      ["P26", "SERVO.SIG"],
      ["P26", "LA.D0"],
      ["GEN.OUT", "P5"],
      ["P5", "LA.D1"],
      ["P6", "LA.D2"],
      ["P7", "LA.D3"],
      ["P7", "DMM.V"],
      ["G", "DMM.COM"],
      ["P26", "SCOPE.CH1"],
      ["P6", "SCOPE.CH2"],
    ]) {
      await drag(
        global(current().pads[pair[0]]!),
        global(current().pads[pair[1]]!),
      );
      check(lab()['wires'].length == ++total, 'wire $pair');
    }
    await tap('Instruments');
    await tap('Generator');
    await tap('1 Hz');
    await tap('Apply signal');
    await tap('Board');
    check(lab()['tools']['generator']['hz'] == 1, 'signal generator');
    await tap('Save circuit');
    await wait(300);
    final filename =
        (find((w) => w is Text && (w.data ?? '').startsWith('Saved Circuit-'))
                    .widget
                as Text)
            .data!
            .substring(6);
    record(filename);
    await tap('Clear wires');
    check(lab()['wires'].isEmpty, 'empty board');
    await tap('Load circuit');
    await tap(filename);
    await wait(450);
    check(lab()['wires'].length == 10 && lab()['parts'].length == 5, 'restore');
    await tap('Run');
    await wait(1550);
    final uart = current().state.uart1!;
    record(uart);
    check(uart['link'] == true && uart['sent'] == 4, 'virtual ESP TCP echo');
    final angles = <num>{};
    for (int i = 0; i < 24; i++) {
      await wait(220);
      final tools = lab()['tools'];
      if (tools['servo'] != null) angles.add(tools['servo']);
      if (angles.length >= 2) break;
    }
    record(angles);
    check(angles.containsAll([0, 180]), 'servo endpoints');
    final tools = lab()['tools'];
    check(tools['voltage'] == 3.3, 'meter');
    check(tools['pwm']['P26']['hz'] == 50, 'PWM');
    check(tools['logic'].length >= 10, 'logic capture');
    await Scrollable.ensureVisible(
      find((w) => w.key == const ValueKey('board-frame')),
      alignment: .5,
    );
    await wait(200);
    Future<void> snap(String key, String file) async {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          find((w) => w.key == ValueKey(key)).renderObject!
              as RenderRepaintBoundary;
      final img = await boundary.toImage();
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File(file).writeAsBytesSync(png!.buffer.asUint8List());
      img.dispose();
    }

    await snap('board-frame', 'bench-board.png');
    await tap('Instruments');
    await tap('Freeze');
    await snap('instruments', 'bench-logic.png');
    await tap('Meter');
    check(find((w) => w is Text && w.data == '3.300 V').mounted, 'meter UI');
    await tap('PWM & servo');
    check(find((w) => w is Text && w.data == '50.00 Hz').mounted, 'PWM UI');
    await tap('Scope');
    await tap('Freeze');
    await snap('instruments', 'bench-scope.png');
    check(
      find((w) => w is Text && (w.data ?? '').startsWith('CH1   50.')).mounted,
      'scope PWM',
    );
    final icon = find((w) => w is IconButton && w.tooltip == 'Expand');
    final rect = icon.renderObject! as RenderBox;
    final loc = rect.localToGlobal(rect.size.center(Offset.zero));
    pointer++;
    WidgetsBinding.instance.handlePointerEvent(
      PointerDownEvent(pointer: pointer, position: loc),
    );
    await wait(90);
    WidgetsBinding.instance.handlePointerEvent(
      PointerUpEvent(pointer: pointer, position: loc),
    );
    await wait(600);
    final full = find((w) => w is Dialog);
    check(full.mounted, 'expanded graph');
    Navigator.of(full).pop();
    await wait(450);
    await tap('Logic analyzer');
    record('PASS');
  } catch (e, st) {
    record('$e $st');
  }
}
