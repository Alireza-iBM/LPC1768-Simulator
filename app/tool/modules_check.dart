import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';

import '../lib/main.dart' as app;
import '../lib/features/hardware/pages/board_scene.dart';

final log = File('modules-gui.log');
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
    field.controller!.text = File('../modules.c').readAsStringSync();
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

    await photo('tray');
    int slot = 0;
    for (final id in ['LCD', 'SEG', 'RGB', 'KEY', 'POT', 'SCOPE']) {
      final src =
          find((w) => w.key == ValueKey('tray-$id')).renderObject! as RenderBox;
      final a = src.localToGlobal(src.size.center(Offset.zero)),
          b = global(current().bays[slot]!);
      record('$id $a to $b');
      await drag(a, b);
      check(lab()['parts'][id] == slot, 'drop $id');
      slot++;
    }
    await photo('placed');
    int total = 0;
    for (final pair in [
      ["P5", "LCD.RS"],
      ["P6", "LCD.E"],
      ["P7", "LCD.D4"],
      ["P8", "LCD.D5"],
      ["P9", "LCD.D6"],
      ["P10", "LCD.D7"],
      ["P26", "SEG.A"],
      ["P25", "SEG.B"],
      ["P24", "SEG.C"],
      ["P23", "SEG.D"],
      ["P22", "SEG.E"],
      ["P21", "SEG.F"],
      ["P29", "SEG.G"],
      ["P27", "RGB.R"],
      ["P28", "RGB.G"],
      ["P30", "RGB.B"],
      ["P11", "KEY.R1"],
      ["P12", "KEY.C1"],
      ["P15", "POT.OUT"],
      ["P27", "SCOPE.CH1"],
      ["P30", "SCOPE.CH2"],
    ]) {
      await drag(
        global(current().pads[pair[0]]!),
        global(current().pads[pair[1]]!),
      );
      check(lab()['wires'].length == ++total, 'wire $pair');
    }
    await tap('Run');
    await Scrollable.ensureVisible(frame, alignment: .5);
    await wait(2200);
    record(lab());
    check(
      lab()['lcd'][0].startsWith('LPC1768 LAB') &&
          lab()['lcd'][1].startsWith('800'),
      'LCD and ADC midpoint',
    );
    final uart = current().state.uart1!;
    check(
      uart['dll'] == 125 && uart['fdr'] == 65 && uart['txCount'] == 0,
      'UART1 DLAB',
    );
    check(lab()['trace'].length >= 3, 'scope');
    check(lab()['levels']['RGB.B'] == 0, 'key released');
    final key = global(current().keys[0]!);
    pointer++;
    WidgetsBinding.instance.handlePointerEvent(
      PointerDownEvent(pointer: pointer, position: key),
    );
    await wait(90);
    WidgetsBinding.instance.handlePointerEvent(
      PointerUpEvent(pointer: pointer, position: key),
    );
    await wait(1200);
    check(lab()['levels']['RGB.B'] == 1, 'key 1 to RGB blue');
    final slider = find((w) => w is Slider);
    await Scrollable.ensureVisible(slider, alignment: .5);
    await wait(300);
    final slide = slider.renderObject! as RenderBox;
    await drag(
      slide.localToGlobal(slide.size.center(Offset.zero)),
      slide.localToGlobal(
        Offset(slide.size.width * .25, slide.size.height / 2),
      ),
    );
    await wait(1300);
    check(
      lab()['pot'] < 50 && lab()['levels']['RGB.G'] == 0,
      'potentiometer to RGB green',
    );
    await Scrollable.ensureVisible(frame, alignment: .5);
    await wait(450);
    final values = <int>{};
    for (int i = 0; i < 20; i++) {
      await wait(200);
      final levels = lab()['levels'];
      final int v = levels['RGB.R'];
      check(
        levels['SEG.G'] == v &&
            'ABCDEF'.split('').every((p) => levels['SEG.$p'] == 1),
        'segment and RGB',
      );
      if (values.add(v)) await photo('modules-$v');
      if (values.length == 2) break;
    }
    check(values.length == 2, 'firmware transitions');
    await tap('Hide wires');
    await Scrollable.ensureVisible(frame, alignment: .5);
    await wait(350);
    await photo('modules-clean');
    await tap('Baud');
    final rate = find((w) => w is TextFormField && w.initialValue == '115200');
    await Scrollable.ensureVisible(rate, alignment: .5);
    await wait(200);
    final input = find(
      (w) => w is EditableText && w.controller.text == '115200',
    ) as StatefulElement;
    final edit = input.state as EditableTextState;
    edit.requestKeyboard();
    await wait(200);
    edit.updateEditingValue(
      const TextEditingValue(
        text: '9600',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await wait(450);
    check(
      find((w) => w is Text && (w.data ?? '').startsWith('9600.00 baud'))
          .mounted,
      'baud calculation',
    );
    await tap('Board');
    record('PASS');
  } catch (e, st) {
    record('$e $st');
  }
}
