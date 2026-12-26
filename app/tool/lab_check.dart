import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';

import '../lib/main.dart' as app;
import '../lib/features/hardware/pages/board_scene.dart';

final log = File('lab-gui.log');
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
    field.controller!.text = File('../lab_blink.c').readAsStringSync();
    await wait(400);
    await tap('Compile & load');
    await wait(1800);
    record(
      find((w) => w is Text && (w.data ?? '').contains('succeeded')).widget,
    );
    await tap('Run');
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
    Future<void> wire(String from, String to) async {
      final scene = current();
      final box = frame.renderObject! as RenderBox;
      final a = box.localToGlobal(scene.pads[from]!);
      final b = box.localToGlobal(scene.pads[to]!);
      record('Drag $from $a to $to $b');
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
        await wait(30);
      }
      binding.handlePointerEvent(PointerUpEvent(pointer: pointer, position: b));
      await wait(470);
      record(current().state.raw['lab']);
    }

    await wire('P5', 'A5');
    await wire('B5', 'P6');
    await wire('C5', 'LED1');
    final seen = <int>{};
    int changes = 0;
    int? last;
    for (int i = 0; i < 32; i++) {
      await wait(260);
      final scene =
          (find((w) => w is CustomPaint && w.painter is BoardScene).widget
                      as CustomPaint)
                  .painter
              as BoardScene;
      final led = scene.state.raw['lab']['levels']['LED1'] as int?;
      final port = scene.state.gpioPorts.first;
      final input = int.parse(port['value']) >> 8 & 1;
      final output = int.parse(port['latch']) >> 9 & 1;
      if (led != input || led != output)
        throw StateError('Mismatch: $output / $input / $led');
      final offset = scene.lamps.first;
      final image = await (frame.renderObject! as RenderRepaintBoundary)
          .toImage();
      final rgba = (await image.toByteData())!;
      final pixel = rgba.getUint32(
        (offset.dy.round() * image.width + offset.dx.round()) * 4,
      );
      record(
        '${scene.state.status} ${scene.state.ticks} DIP5=$output DIP6=$input LED1=$led rgba=${pixel.toRadixString(16)}',
      );
      if (led != null && scene.state.status == 'running') {
        if ((pixel == 0xffcf47ff) != (led == 1))
          throw StateError('Rendered LED mismatch');
        if (seen.add(led)) {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('lab-$led.png').writeAsBytesSync(data!.buffer.asUint8List());
        }
        if (last != null && last != led) changes++;
        last = led;
      }
      image.dispose();
      if (changes >= 3) break;
    }
    record(changes >= 3 ? 'PASS' : 'FAIL: missing transitions');
  } catch (e, st) {
    record('$e $st');
  }
}
