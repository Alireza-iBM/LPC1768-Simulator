import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';

import '../lib/main.dart' as app;
import '../lib/features/hardware/pages/board_scene.dart';

final log = File('protocols-gui.log');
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
    field.controller!.text = File('../protocols.c').readAsStringSync();
    await wait(400);
    await tap('Compile & load');
    await wait(1800);
    record(
      find((w) => w is Text && (w.data ?? '').contains('succeeded')).widget,
    );

    await tap('Hardware');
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

    await photo('bus-tray');
    int slot = 0;
    for (final id in ['I2C', 'SPI', 'CAN']) {
      final src =
          find((w) => w.key == ValueKey('tray-$id')).renderObject! as RenderBox;
      final a = src.localToGlobal(src.size.center(Offset.zero)),
          b = global(current().bays[slot]!);
      record('$id $a to $b');
      await drag(a, b);
      check(lab()['parts'][id] == slot, 'drop $id');
      slot++;
    }
    await photo('bus-placed');
    int total = 0;
    for (final pair in [
      ["P28", "I2C.SDA"],
      ["P27", "I2C.SCL"],
      ["P7", "SPI.CLK"],
      ["P6", "SPI.SO"],
      ["P5", "SPI.SI"],
      ["P8", "SPI.CS"],
      ["P9", "CAN.TX"],
      ["P10", "CAN.RX"],
    ]) {
      await drag(
        global(current().pads[pair[0]]!),
        global(current().pads[pair[1]]!),
      );
      check(lab()['wires'].length == ++total, 'wire $pair');
    }
    await tap('Run');
    await wait(1200);
    final state = current().state;
    final buses = state.raw['buses'];
    record(buses);
    check(state.leds.take(3).every((e) => e.output == 1), 'firmware checks');
    check(buses['last']['CAN1']['id'] == 0x123, 'CAN transmit');
    check(
      buses['events'].toString().contains('Read 5A'),
      'I2C repeated START and read',
    );
    check(buses['events'].toString().contains('MISO A5'), 'SPI RAM read');
    await photo('bus-board');
    await tap('Buses');
    await tap('CAN');
    await tap('Send CAN');
    await wait(1000);
    check(
      find(
        (w) =>
            w is SelectableText &&
            (w.data ?? '').contains('TX 322  FE FD FC FB'),
      ).mounted,
      'CAN request and response',
    );
    final boundary =
        find((w) => w.key == const ValueKey('bus-monitor')).renderObject!
            as RenderRepaintBoundary;
    final img = await boundary.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('bus-monitor.png').writeAsBytesSync(png!.buffer.asUint8List());
    img.dispose();
    await tap('Board');
    check(current().state.leds.last.output == 1, 'firmware LED4');
    await tap('Buses');
    record('PASS');
  } catch (e, st) {
    record('$e $st');
  }
}
