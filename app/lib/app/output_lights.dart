import 'package:flutter/material.dart';

import '../core/backend/backend_controller.dart';

class OutputLights extends StatelessWidget {
  const OutputLights(this.board, {super.key});
  final BoardSnapshot board;
  @override
  Widget build(BuildContext context) {
    final lab = board.raw['lab'] as Map?;
    final ids = (lab?['parts'] as Map? ?? {}).keys.where(
      (id) => id.split('#').first == 'LED',
    );
    String source(String id) {
      final wire = (lab?['wires'] as List? ?? [])
          .where((w) => w.contains('$id.IN'))
          .firstOrNull;
      return wire == null
          ? id
          : '$id · ${wire.firstWhere((v) => v != "$id.IN")}';
    }

    Widget lamp(String label, int? value) {
      final color = value == 1
          ? const Color(0xff16cfa1)
          : value == 0
          ? Colors.blueGrey
          : Colors.grey;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: value == 1
                  ? [BoxShadow(color: color, blurRadius: 9)]
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Text('$label  ${value ?? "–"}', textDirection: TextDirection.ltr),
        ],
      );
    }

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final led in board.leds)
          lamp('${led.id} · ${led.raw["gpio"]}', led.output),
        for (final id in ids)
          lamp(source(id), lab?['levels']?['$id.IN'] as int?),
      ],
    );
  }
}
