import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/gestures.dart';

import 'dart:math' as m;

import 'package:flutter/material.dart';

import '../../../core/backend/backend_controller.dart';

String _kind(String id) => id.split('#').first;
int _halfWidth(String id) => _kind(id) == 'LED' ? 68 : 113;

const modules = <String, String>{
  'LED': 'LED',
  'ESP': 'ESP8266 ESP-01S',
  'BT': 'Bluetooth',
  'LCD': 'LCD 16×2',
  'SEG': '7-segment',
  'RGB': 'RGB LED',
  'KEY': 'Keypad',
  'POT': 'Pot',
  'SCOPE': 'Scope',
  'LA': 'Analyzer',
  'DMM': 'Meter',
  'GEN': 'Generator',
  'SERVO': 'Servo',
  'I2C': 'I2C EEPROM',
  'SPI': 'SPI RAM',
  'CAN': 'CAN peer',
};
const sockets = <String, String>{
  'LED': 'IN',
  'LCD': 'RS E D4 D5 D6 D7',
  'SEG': 'A B C D E F G DP',
  'RGB': 'R G B',
  'KEY': 'R1 R2 R3 R4 C1 C2 C3 C4',
  'POT': 'OUT',
  'SCOPE': 'CH1 CH2',
  'LA': 'D0 D1 D2 D3 D4 D5 D6 D7',
  'DMM': 'V COM',
  'GEN': 'OUT',
  'SERVO': 'SIG',
  'I2C': 'SDA SCL',
  'SPI': 'CLK SO SI CS',
  'CAN': 'TX RX',
  'ESP': 'TX RX VCC GND EN RST IO0 IO2',
  'BT': 'TX RX',
};

class ModuleControls extends StatefulWidget {
  final Map lab;
  final ValueChanged<Map<String, dynamic>> patch;
  const ModuleControls(this.lab, this.patch, {super.key});
  @override
  State<ModuleControls> createState() => _Controls();
}

class _Controls extends State<ModuleControls> {
  final pos = <String, double>{};
  @override
  Widget build(BuildContext context) {
    final parts = widget.lab['parts'] as Map? ?? {};

    double pot(String id) =>
        pos[id] ?? (widget.lab['controls']?[id] ?? 50).toDouble();
    return Column(
      children: [
        if (parts.isNotEmpty)
          ExpansionTile(
            dense: true,
            title: UiText('Modules · ${parts.length}'),
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final name in parts.keys)
                    InputChip(
                      label: UiText(name),
                      onDeleted: () =>
                          widget.patch({'op': 'detach', 'part': name}),
                    ),
                ],
              ),
            ],
          ),
        for (final id in parts.keys.where((id) => _kind(id) == 'POT'))
          Row(
            children: [
              UiText('$id   ${(pot(id) * .033).toStringAsFixed(2)} V'),
              Expanded(
                child: Slider(
                  value: pot(id),
                  max: 100,
                  divisions: 100,
                  onChanged: (v) => setState(() => pos[id] = v),
                  onChangeEnd: (v) {
                    widget.patch({
                      'op': 'adjust',
                      'part': id,
                      'value': v.round(),
                    });
                    setState(() => pos.remove(id));
                  },
                ),
              ),
              const UiText('ADC inputs  P15–P20'),
            ],
          ),
        for (final id in parts.keys.where((id) => _kind(id) == 'KEY'))
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(id),
              const UiText('Keypad • tap again to release  '),
              for (int i = 0; i < 16; i++)
                ChoiceChip(
                  label: UiText('123A456B789C*0#D'[i]),
                  selected: widget.lab['controls']?[id] == i,
                  onSelected: (v) => widget.patch({
                    'op': 'adjust',
                    'part': id,
                    'value': v ? i : null,
                  }),
                ),
            ],
          ),
      ],
    );
  }
}

class BoardView extends StatefulWidget {
  final BoardSnapshot state;
  final Map<String, String> pins;
  final ValueChanged<int> pick;
  final int? selected;
  final BackendController? backend;
  final ValueChanged<Map<String, dynamic>> patch;
  const BoardView(
    this.state,
    this.pins,
    this.selected,
    this.pick,
    this.patch, {
    this.backend,
    super.key,
  });
  @override
  State<BoardView> createState() => _View();
}

class _View extends State<BoardView> {
  final surface = GlobalKey();
  bool labMode = true;
  bool hideWires = false;
  String? moving;
  Offset? preview;
  Offset grab = Offset.zero;
  int? selectedPort, selectedBit;
  String? socket;

  void place(String name, Offset world) {
    widget.patch({
      'op': 'place',
      'part': name,
      'position': [world.dx.round(), world.dy.round()],
    });
  }

  String? origin;
  Offset? cursor;
  void join(String? end) {
    if (end != null && origin != null && end != origin) {
      hideWires = false;
      widget.patch({'op': 'add', 'a': origin, 'b': end});
    }
    setState(() {
      origin = null;
      cursor = null;
    });
  }

  double yaw = -.16, tilt = .64, zoom = 1;
  double trackpadScale = 1;
  Offset pan = Offset.zero;
  (String, String)? selectedWire;

  void zoomAt(BoardScene scene, double factor, Offset? anchor) {
    final next = (zoom * factor).clamp(.65, 3.5);
    if (next == zoom) return;
    setState(() {
      if (anchor != null) {
        pan += (anchor - scene.centerPoint) * (1 - next / zoom);
      }
      zoom = next;
    });
  }

  void resetView() => setState(() {
    yaw = -.16;
    tilt = .64;
    zoom = 1;
    pan = Offset.zero;
  });

  void disconnect((String, String) wire) {
    widget.patch({'op': 'remove', 'a': wire.$1, 'b': wire.$2});
    setState(() => selectedWire = null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _layout);

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final bounded = bounds.hasBoundedHeight;
    final compact = bounds.maxWidth < 600;
    final scheme = Theme.of(context).colorScheme;
    final scene =
        BoardScene(
            widget.state,
            widget.pins,
            widget.selected,
            labMode ? 0 : yaw,
            labMode ? .25 : tilt,
            zoom,
            labMode,
            origin,
            cursor,
            hideWires,
            pan: pan,
            selectedWire: selectedWire,
            tableColor: scheme.brightness == Brightness.dark
                ? scheme.surfaceContainerLow
                : scheme.surfaceContainerHighest,
            gridColor: scheme.onSurface.withValues(alpha: .075),
          )
          ..moving = moving
          ..preview = preview;
    final lab = widget.state.raw['lab'] as Map? ?? {};
    final wires = lab['wires'] as List? ?? [];
    final conflicts = lab['conflicts'] as List? ?? [];
    final selected = selectedWire;
    final activeWire =
        selected != null &&
            wires.any((w) => w[0] == selected.$1 && w[1] == selected.$2)
        ? selected
        : null;
    final parts = lab['parts'] as Map? ?? {};
    final outputs = [
      for (final id in parts.keys)
        for (final pin in sockets[_kind(id)]!.split(' ')) '$id.$pin',
      'LED1',
      'LED2',
      'S1',
      'S2',
      'V',
      'G',
    ];
    // A DIP number and a port.bit name can identify the same terminal.
    String resolve(String end) =>
        end.startsWith('P') ? widget.pins[end.substring(1)] ?? end : end;
    final pinName = RegExp(r'^P([0-4])\.([0-9]{1,2})$');
    final first = widget.state.exerciseId == null
        ? null
        : wires
              .where(
                (w) =>
                    pinName.hasMatch(resolve(w[0])) && outputs.contains(w[1]),
              )
              .firstOrNull;
    final match = first == null ? null : pinName.firstMatch(resolve(first[0]));
    final port = selectedPort ?? (match == null ? 1 : int.parse(match[1]!));
    final bit = selectedBit ?? (match == null ? 9 : int.parse(match[2]!));
    final chosen = outputs.contains(socket)
        ? socket
        : first == null
        ? outputs.first
        : first[1] as String;
    final gpio = 'P$port.$bit';
    final dip = widget.pins.entries
        .where((e) => e.value == gpio)
        .firstOrNull
        ?.key;
    final connected = wires
        .where(
          (w) =>
              w.contains(chosen) &&
              (resolve(w[0]) == gpio || resolve(w[1]) == gpio),
        )
        .firstOrNull;
    String? hit(Offset pos) {
      final top = scene.centers.entries.toList().reversed.where((entry) {
        final d = pos - entry.value;
        return d.dx.abs() < _halfWidth(entry.key) * scene.scale &&
            d.dy.abs() < 66 * scene.scale;
      }).firstOrNull;
      double dist = (scene.scale * 14).clamp(6.0, 15.0);
      String? best;
      for (final e in scene.pads.entries) {
        if (top != null && !e.key.startsWith('${top.key}.')) continue;
        final d = (e.value - pos).distance;
        if (d < dist) {
          dist = d;
          best = e.key;
        }
      }
      return best;
    }

    void start(DragStartDetails e) {
      setState(() {
        origin = labMode ? hit(e.localPosition) : null;
        cursor = e.localPosition;
        if (labMode && origin == null) {
          for (final entry in scene.centers.entries.toList().reversed) {
            final d = e.localPosition - entry.value;
            if (d.dx.abs() < _halfWidth(entry.key) * scene.scale &&
                d.dy.abs() < 66 * scene.scale) {
              moving = entry.key;
              grab = d;
              break;
            }
          }
        }
      });
    }

    void update(DragUpdateDetails e) {
      setState(() {
        final delta = e.localPosition - (cursor ?? e.localPosition);
        cursor = e.localPosition;
        if (moving != null) {
          preview = scene.world(e.localPosition - grab);
        } else if (labMode && origin == null) {
          pan = Offset(
            (pan.dx + delta.dx).clamp(-1500, 1500),
            (pan.dy + delta.dy).clamp(-1500, 1500),
          );
        } else if (!labMode && origin == null) {
          yaw = (yaw + delta.dx * .005).clamp(-.55, .55);
          tilt = (tilt + delta.dy * .006).clamp(.15, 1.15);
        }
      });
    }

    void endDrag(DragEndDetails e) {
      if (moving != null && preview != null) place(moving!, preview!);
      moving = null;
      preview = null;
      join(cursor == null ? null : hit(cursor!));
    }

    void cancelDrag() {
      moving = null;
      preview = null;
      if (cursor != null) join(null);
    }

    Widget bench() => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (labMode)
          SizedBox(
            width: compact ? 91 : 130,
            child: ListView(
              primary: false,
              padding: const EdgeInsets.only(right: 6),
              children: [
                const UiText("Components"),
                for (final name in modules.keys)
                  Draggable<String>(
                    data: name,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedback: Material(
                      color: Colors.transparent,
                      child: Chip(label: UiText(name)),
                    ),
                    child: Container(
                      key: ValueKey('tray-$name'),
                      margin: const EdgeInsets.fromLTRB(0, 2, 8, 2),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: parts.keys.any((id) => _kind(id) == name)
                              ? Colors.teal
                              : Colors.blueGrey,
                        ),
                      ),
                      child: UiText(
                        modules[name]!,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: DragTarget<String>(
            key: surface,
            onAcceptWithDetails: (e) {
              final pos =
                  (surface.currentContext!.findRenderObject()! as RenderBox)
                      .globalToLocal(e.offset);
              if (labMode) {
                var id = e.data;
                for (var i = 2; parts.containsKey(id); i++) {
                  id = '${e.data}#$i';
                }
                setState(
                  () => socket = '$id.${sockets[e.data]!.split(" ").first}',
                );
                place(id, scene.world(pos));
              }
            },
            builder: (context, hover, rejected) => ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    GestureBinding.instance.pointerSignalResolver.register(
                      event,
                      (_) {
                        zoomAt(
                          scene,
                          m.exp(-event.scrollDelta.dy * .0025),
                          event.localPosition,
                        );
                      },
                    );
                  }
                },
                onPointerPanZoomStart: (_) => trackpadScale = 1,
                onPointerPanZoomUpdate: (event) {
                  zoomAt(
                    scene,
                    event.scale / trackpadScale,
                    event.localPosition,
                  );
                  trackpadScale = event.scale;
                  if (event.panDelta != Offset.zero) {
                    setState(() => pan += event.panDelta);
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onSecondaryTapUp: (details) {
                    final wire = scene.wireAt(details.localPosition);
                    if (wire == null) return;
                    setState(() => selectedWire = wire);
                    final point = details.globalPosition;
                    showMenu<bool>(
                      context: context,
                      position: RelativeRect.fromSize(
                        Rect.fromLTWH(point.dx, point.dy, 0, 0),
                        MediaQuery.sizeOf(context),
                      ),
                      items: const [
                        PopupMenuItem(
                          value: true,
                          child: UiText('Disconnect selected wire'),
                        ),
                      ],
                    ).then((remove) {
                      if (mounted && remove == true) disconnect(wire);
                    });
                  },
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: start,
                  onPanEnd: endDrag,
                  onPanCancel: cancelDrag,
                  onPanUpdate: update,
                  onTapUp: (e) {
                    if (labMode) {
                      final end = hit(e.localPosition);
                      if (origin == null && end == null) {
                        for (final sw in scene.switchBounds.entries) {
                          if (sw.value.contains(e.localPosition)) {
                            widget.patch({'op': 'switch', 'id': sw.key});
                            return;
                          }
                        }
                      }
                      for (final entry in scene.keys.entries) {
                        if ((entry.value - e.localPosition).distance < 10) {
                          widget.patch({
                            'op': 'adjust',
                            'part': entry.key.$1,
                            'value':
                                lab['controls']?[entry.key.$1] == entry.key.$2
                                ? null
                                : entry.key.$2,
                          });
                          return;
                        }
                      }
                      if (end != null && RegExp(r'^P[0-9]+$').hasMatch(end))
                        widget.pick(int.parse(end.substring(1)));
                      if (origin == null) {
                        setState(() {
                          origin = end;
                          selectedWire = end == null
                              ? scene.wireAt(e.localPosition)
                              : null;
                        });
                      } else {
                        join(end);
                      }
                      return;
                    }
                    for (final p in scene.contacts.entries) {
                      if ((p.value - e.localPosition).distance < 12) {
                        widget.pick(p.key);
                        break;
                      }
                    }
                  },
                  child: RepaintBoundary(
                    key: const ValueKey('board-frame'),
                    child: CustomPaint(painter: scene),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    void showWires() => showDialog<void>(
      context: context,
      builder: (context) => _ConnectionsDialog(
        wires: wires
            .map<(String, String)>(
              (pair) => (pair[0] as String, pair[1] as String),
            )
            .toList(),
        remove: disconnect,
      ),
    );

    void showModules() => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const UiText('Modules'),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            child: widget.backend == null
                ? ModuleControls(lab, widget.patch)
                : ListenableBuilder(
                    listenable: widget.backend!,
                    builder: (context, _) => ModuleControls(
                      widget.backend!.board.raw['lab'] as Map? ?? {},
                      widget.patch,
                    ),
                  ),
          ),
        ),
      ),
    );

    void wireAction(String action) {
      switch (action) {
        case 'visibility':
          setState(() => hideWires = !hideWires);
        case 'S1':
        case 'S2':
          widget.patch({'op': 'switch', 'id': action});
        case 'undo':
        case 'clear':
          widget.patch({'op': action});
        case 'connections':
          showWires();
        case 'modules':
          showModules();
        case 'disconnect':
          if (activeWire != null) disconnect(activeWire);
      }
    }

    final shortToolbar = compact && bounded;
    final actions = [
      ('visibility', hideWires ? 'Show wires' : 'Hide wires', true),
      for (final id in ['S1', 'S2'])
        (id, '$id  ${lab['switches']?[id] ?? 0}', true),
      ('undo', 'Undo wire', wires.isNotEmpty),
      ('clear', 'Clear wires', wires.isNotEmpty),
      if (bounded) ('connections', 'Connections', true),
      if (bounded && parts.isNotEmpty) ('modules', 'Modules', true),
      if (shortToolbar && activeWire != null)
        ('disconnect', 'Disconnect selected wire', true),
    ];
    Widget toolbar(List<Widget> children) => shortToolbar
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            primary: false,
            child: Row(children: children),
          )
        : Wrap(
            spacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          );

    return Column(
      children: [
        toolbar([
          FilterChip(
            label: UiText(shortToolbar ? 'Library' : 'Peripheral library'),
            tooltip: tr(context, 'Peripheral library'),
            selected: labMode,
            onSelected: (value) => setState(() {
              labMode = value;
              origin = null;
              cursor = null;
              zoom = 1;
              pan = Offset.zero;
              selectedWire = null;
            }),
          ),
          IconButton(
            tooltip: tr(context, 'Zoom out'),
            onPressed: () => zoomAt(scene, 1 / 1.2, null),
            icon: const Icon(Icons.remove),
          ),
          IconButton(
            tooltip: tr(context, 'Zoom in'),
            onPressed: () => zoomAt(scene, 1.2, null),
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: tr(context, 'Reset view'),
            onPressed: resetView,
            icon: const Icon(Icons.fit_screen),
          ),
          if (labMode && !shortToolbar)
            IconButton(
              tooltip: tr(context, 'Disconnect selected wire'),
              icon: const Icon(Icons.link_off),
              onPressed: activeWire == null
                  ? null
                  : () => disconnect(activeWire),
            ),
          if (labMode)
            if (shortToolbar)
              PopupMenuButton<String>(
                tooltip: tr(context, 'Board controls'),
                onSelected: wireAction,
                itemBuilder: (context) => [
                  for (final (id, label, enabled) in actions)
                    PopupMenuItem(
                      value: id,
                      enabled: enabled,
                      child: UiText(label),
                    ),
                ],
              )
            else
              for (final (id, label, enabled) in actions)
                TextButton(
                  onPressed: enabled ? () => wireAction(id) : null,
                  child: UiText(label),
                ),
        ]),
        if (labMode)
          toolbar([
            if (!shortToolbar)
              UiText(connected == null ? 'New wire' : 'GPIO connection'),
            if (dip != null)
              Text('DIP $dip', textDirection: TextDirection.ltr)
            else
              const UiText('Virtual GPIO'),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButton<int>(
                    value: port,
                    items: [
                      for (int i = 0; i < 5; i++)
                        DropdownMenuItem(value: i, child: Text('P$i')),
                    ],
                    onChanged: (v) => setState(() {
                      selectedPort = v;
                      selectedBit = bit;
                    }),
                  ),
                  const Text('.'),
                  DropdownButton<int>(
                    value: bit,
                    menuMaxHeight: 280,
                    items: [
                      for (int i = 0; i < 32; i++)
                        DropdownMenuItem(value: i, child: Text('$i')),
                    ],
                    onChanged: (v) => setState(() {
                      selectedBit = v;
                      selectedPort = port;
                    }),
                  ),
                  const Icon(Icons.swap_horiz),
                  DropdownButton<String>(
                    value: chosen,
                    items: [
                      for (final terminal in outputs)
                        DropdownMenuItem(
                          value: terminal,
                          child: Text(terminal),
                        ),
                    ],
                    onChanged: (v) => setState(() => socket = v),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: tr(context, 'Connect'),
              icon: const Icon(Icons.cable),
              onPressed: connected != null
                  ? null
                  : () {
                      setState(() => hideWires = false);
                      widget.patch({'op': 'add', 'a': gpio, 'b': chosen});
                    },
            ),
            if (connected != null)
              TextButton(
                onPressed: () {
                  selectedPort = port;
                  selectedBit = bit;
                  socket = chosen;
                  disconnect((connected[0] as String, connected[1] as String));
                },
                child: const UiText('Disconnect'),
              ),
          ]),
        if (bounded)
          Expanded(child: bench())
        else
          SizedBox(height: labMode ? 720 : 350, child: bench()),
        if (labMode && !bounded) ...[
          ModuleControls(lab, widget.patch),
          ExpansionTile(
            title: UiText('Connections · ${wires.length}'),
            children: [
              const UiText(
                'A–C and D–F connect vertically within each column. LED modules include a resistor and ground. Green = high · blue = low · amber = floating.',
              ),
              for (final group in conflicts)
                UiText(
                  'Driver conflict: ${group.join(" / ")}',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              Wrap(
                spacing: 6,
                children: [
                  for (final pair in wires)
                    InputChip(
                      label: UiText('${pair[0]} — ${pair[1]}'),
                      onDeleted: () => widget.patch({
                        'op': 'remove',
                        'a': pair[0],
                        'b': pair[1],
                      }),
                    ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ConnectionsDialog extends StatefulWidget {
  const _ConnectionsDialog({required this.wires, required this.remove});
  final List<(String, String)> wires;
  final ValueChanged<(String, String)> remove;

  @override
  State<_ConnectionsDialog> createState() => _ConnectionsDialogState();
}

class _ConnectionsDialogState extends State<_ConnectionsDialog> {
  late final wires = widget.wires.toList();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const UiText('Connections'),
    content: SizedBox(
      width: 430,
      child: wires.isEmpty
          ? const UiText('No wires connected')
          : ListView(
              shrinkWrap: true,
              children: [
                for (final wire in wires)
                  ListTile(
                    dense: true,
                    title: Text(
                      '${wire.$1}  ↔  ${wire.$2}',
                      textDirection: TextDirection.ltr,
                    ),
                    trailing: IconButton(
                      tooltip: tr(context, 'Disconnect'),
                      icon: const Icon(Icons.link_off),
                      onPressed: () {
                        widget.remove(wire);
                        setState(() => wires.remove(wire));
                      },
                    ),
                  ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const UiText('Close'),
      ),
    ],
  );
}

class BoardScene extends CustomPainter {
  final BoardSnapshot state;
  final Map<String, String> pins;
  final int? selected;
  final double yaw, tilt, zoom;
  final bool labMode;
  final String? origin;
  final Offset? cursor;
  final bool hideWires;
  final Offset pan;
  final (String, String)? selectedWire;
  final Color tableColor, gridColor;
  final _wirePoints = <(String, String), List<Offset>>{};
  double scale = 1, focusY = 283;
  final centers = <String, Offset>{};
  String? moving;
  Offset? preview;
  late Offset centerPoint;
  // The wiring canvas has fixed yaw, so pointer and drawing transforms are inverses.
  Offset world(Offset pos) {
    final d = (pos - centerPoint) / scale;
    return Offset(
      d.dx.clamp(-500, 500).toDouble(),
      (d.dy / m.cos(tilt) + focusY).clamp(-78, 644).toDouble(),
    );
  }

  final bays = <int, Offset>{};
  final keys = <(String, int), Offset>{};
  final pads = <String, Offset>{};
  final switchBounds = <String, Rect>{};
  final lamps = <Offset>[];
  final contacts = <int, Offset>{};
  final lights = <Offset>[];
  BoardScene(
    this.state,
    this.pins,
    this.selected,
    this.yaw,
    this.tilt,
    this.zoom,
    this.labMode,
    this.origin,
    this.cursor,
    this.hideWires, {
    this.pan = Offset.zero,
    this.selectedWire,
    this.tableColor = const Color(0xff091624),
    this.gridColor = const Color(0xff193149),
  });
  (String, String)? wireAt(Offset position) {
    var distance = 10.0;
    (String, String)? nearest;
    for (final entry in _wirePoints.entries.toList().reversed) {
      final points = entry.value;
      for (var i = 1; i < points.length; ++i) {
        final a = points[i - 1], b = points[i], delta = b - a;
        final target = position - a;
        final projection = delta.distanceSquared == 0
            ? 0.0
            : ((target.dx * delta.dx + target.dy * delta.dy) /
                      delta.distanceSquared)
                  .clamp(0, 1)
                  .toDouble();
        final gap = (position - (a + delta * projection)).distance;
        if (gap < distance) {
          distance = gap;
          nearest = entry.key;
        }
      }
    }
    return nearest;
  }

  @override
  bool shouldRepaint(BoardScene old) => true;
  @override
  void paint(Canvas c, Size size) {
    contacts.clear();
    pads.clear();
    bays.clear();
    centers.clear();
    keys.clear();
    lamps.clear();
    switchBounds.clear();
    lights.clear();
    _wirePoints.clear();
    c.drawColor(tableColor, BlendMode.src);
    final parts = state.raw['lab']?['parts'] as Map? ?? {};
    final preset =
        labMode &&
        state.exerciseId != null &&
        parts.values.every((slot) => slot == 0);
    focusY = preset ? (parts.isEmpty ? 146 : 225) : 283;
    final k =
        m.min(
          size.width / (labMode ? (preset ? 920 : 1240) : 820),
          size.height /
              (labMode
                  ? (preset ? (parts.isEmpty ? 560 : 715) : 860)
                  : 360 + 480 * yaw.abs()),
        ) *
        zoom;
    scale = k;
    final center = centerPoint = size.center(Offset.zero) + pan;
    final co = m.cos(yaw), si = m.sin(yaw);
    Offset p(num x, num y, [num z = 0]) =>
        center -
        (labMode
            ? Offset(-focusY * si, focusY * co * m.cos(tilt)) * k
            : Offset.zero) +
        Offset(
              x * co - y * si,
              (x * si + y * co) * m.cos(tilt) - z * m.sin(tilt),
            ) *
            k;
    final paint = Paint();
    void line(Offset a, Offset b, int color, [double width = 1]) {
      c.drawLine(
        a,
        b,
        Paint()
          ..color = Color(color)
          ..strokeWidth = width * k
          ..strokeCap = StrokeCap.round,
      );
    }

    void face(List<Offset> pts, Color col) =>
        c.drawPath(Path()..addPolygon(pts, true), paint..color = col);
    void box(num x, num y, num z, num w, num d, num h, int color) {
      final col = Color(color);
      List<Offset> plane(num a) => [
        p(x, y, a),
        p(x + w, y, a),
        p(x + w, y + d, a),
        p(x, y + d, a),
      ];
      final b = plane(z), t = plane(z + h);
      for (final i in [1, 3, 2]) {
        final j = (i + 1) % 4;
        face([
          b[i],
          b[j],
          t[j],
          t[i],
        ], Color.lerp(col, Colors.black, i == 2 ? 0.43 : 0.62)!);
      }
      face(t, col);
      line(t[0], t[1], 0x55ffffff);
    }

    void label(String s, num x, num y, num z, [double fs = 13]) {
      final text = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: const Color(0xffe6f4ff),
            fontFamily: 'monospace',
            fontWeight: FontWeight.w600,
            fontSize: fs * k,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      c.save();
      c.translate(p(x, y, z).dx, p(x, y, z).dy);
      c.rotate(yaw);
      text.paint(c, Offset(-text.width / 2, -text.height / 2));
      c.restore();
    }

    for (int i = -40; i <= 40; i++) {
      line(p(i * 25, -600, -34), p(i * 25, 1000, -34), gridColor.toARGB32());
      line(p(-900, i * 25, -34), p(900, i * 25, -34), gridColor.toARGB32());
    }
    const gold = 0xffefb958, silver = 0xffbacada, chip = 0xff202c39;

    Map<String, Offset> drawEsp01(int x, int y, {required bool powered}) {
      box(x - 86, y - 51, 0, 172, 102, 4, 0xff11191d);
      box(x - 80, y - 45, 4, 160, 90, 1, 0xff1a2224);
      final antenna = [
        (-58, 0),
        (-58, -35),
        (-75, -35),
        (-75, 35),
        (-63, 35),
        (-63, -21),
        (-51, -21),
        (-51, 35),
        (-39, 35),
        (-39, -21),
        (-27, -21),
        (-27, 24),
        (-20, 24),
      ];
      for (var i = 1; i < antenna.length; i++) {
        final a = antenna[i - 1], b = antenna[i];
        line(p(x + a.$1, y + a.$2, 6), p(x + b.$1, y + b.$2, 6), gold, 2.8);
      }
      box(x - 15, y - 21, 5, 33, 35, 3, 0xff090e13);
      for (var i = 0; i < 7; i++) {
        box(x - 15 + i * 5, y - 22, 6, 2, 3, 1, silver);
        box(x - 15 + i * 5, y + 13, 6, 2, 3, 1, silver);
      }
      box(x - 12, y + 24, 5, 25, 12, 3, silver);
      box(x + 24, y - 21, 5, 12, 35, 4, 0xff090e13);
      label('ESP8266EX', x + 1, y - 3, 9, 4.8);
      label('ESP-01S', x + 2, y - 34, 6, 9);
      for (final (dx, dy) in [
        (-18, -12),
        (-17, 18),
        (18, 30),
        (23, -29),
        (37, 24),
      ]) {
        box(x + dx, y + dy, 5, 6, 3, 1, 0xffd5aa75);
      }
      box(x + 24, y + 31, 5, 7, 5, 2, powered ? 0xff4a95ff : 0xff2a3e65);
      box(x + 43, y - 44, 5, 38, 88, 8, 0xff080d12);
      const header = [
        ['GND', 'IO2', 'IO0', 'RX'],
        ['TX', 'EN', 'RST', 'VCC'],
      ];
      final terminals = <String, Offset>{};
      for (var row = 0; row < header.length; row++) {
        for (var col = 0; col < header[row].length; col++) {
          final px = x + 52 + row * 20, py = y - 33 + col * 22;
          final pin = header[row][col];
          box(
            px - 6,
            py - 6,
            13,
            12,
            12,
            2,
            row == 0 && col == 0 ? silver : gold,
          );
          box(px - 2, py - 2, 15, 4, 4, 2, 0xff22211b);
          label(pin, px + (row == 0 ? -13 : 19), py, 17, 7);
          terminals[pin] = p(px, py, 17);
        }
      }
      return terminals;
    }

    for (final x in [
      -350,
      if (state.uart1?['espEnabled'] == true &&
          state.uart1?['espDevice'] == null)
        181,
    ]) {
      final w = x < 0 ? 450 : 170;
      face([
        p(x, -104, -30),
        p(x + w, -104, -30),
        p(x + w, 112, -30),
        p(x, 112, -30),
      ], const Color(0x88000000));
    }
    for (int i = 0; i < 20; i++) {
      for (final y in [-98, 92]) {
        box(-338 + 22 * i, y, -28, 5, 6, 29, gold);
      }
    }
    box(-350, -110, -7, 450, 220, 7, 0xff0864a1);
    for (int i = 0; i < 20; i++) {
      for (final row in [-1, 1]) {
        final n = row == 1 ? i + 1 : 40 - i, x = -336 + 22 * i, y = row * 95;
        final name = pins['$n'];
        final a = name?.substring(1).split('.');
        final v = a == null
            ? null
            : BoardSnapshot.pinState(
                state.gpioPorts,
                int.parse(a.first),
                int.parse(a.last),
              );
        line(p(x, y), p(x * .48 - 67, row * 22), 0xff2083bc, 1.5);
        box(x - 6, y - 6, 0, 12, 12, 2, n == selected ? 0xffffffff : gold);
        box(
          x - 3,
          y - 3,
          2,
          6,
          6,
          5,
          v == null
              ? chip
              : v.value == 1
              ? 0xff61ffbc
              : 0xff35495a,
        );
        contacts[n] = p(x, y, 7);
        label('$n', x, row * 78, 1, 10);
      }
    }
    box(-363, -32, 0, 61, 64, 22, silver);
    box(-364, -24, 14, 43, 48, 9, chip);
    box(-296, -15, 0, 33, 30, 7, silver);
    box(-291, -10, 7, 23, 20, 7, chip);
    label('RESET', -280, 29, 1, 10);
    for (int i = 0; i < 16; i++) {
      final a = i * 5;
      box(-151 + a, -52, 0, 2, 104, 2, silver);
      box(-164, -39 + a, 0, 104, 2, 2, silver);
    }
    box(-158, -46, 2, 92, 92, 9, chip);
    label('NXP', -112, -9, 12, 18);
    label('LPC1768', -112, 12, 12);
    for (int i = 0; i < 7; i++) {
      box(-248 + i * 10, -46, 1, 6, 16, 5, silver);
      box(-248 + i * 10, -42, 6, 6, 8, 1, 0xffdc995a);
    }
    box(-233, -10, 0, 46, 44, 7, chip);
    label('mbed', 18, -42, 2, 23);
    for (int i = 0; i < 4; i++) {
      final x = -29 + 31 * i;
      final led = state.leds.where((l) => l.id == 'LED${i + 1}').firstOrNull;
      box(x - 10, 0, 0, 20, 16, 4, silver);
      final lit = led?.on ?? (led?.output == 1);
      final point = p(x, 8, 10);
      lights.add(point);
      box(
        x - 7,
        1,
        4,
        14,
        14,
        6,
        lit
            ? 0xff41eaff
            : led?.output == 0
            ? 0xff103355
            : 0xff778698,
      );
      if (lit) {
        c.drawCircle(
          point,
          24 * k,
          Paint()
            ..shader = RadialGradient(
              colors: const [Color(0xe044eaff), Color(0x0000bfff)],
            ).createShader(Rect.fromCircle(center: point, radius: 24 * k)),
        );
        c.drawCircle(point, 5 * k, Paint()..color = Colors.white);
      }
      label('L${i + 1}', x, 36, 2, 12);
    }
    if (state.uart1?['espEnabled'] == true &&
        state.uart1?['espDevice'] == null) {
      final header = drawEsp01(264, 0, powered: true);
      for (final (dip, signal, color) in [
        (13, 'RX', 0xffffad47),
        (14, 'TX', 0xff48e3d4),
        (1, 'GND', 0xff8194af),
      ]) {
        final start = contacts[dip]!, end = header[signal]!;
        final path = Path()..moveTo(start.dx, start.dy);
        final a = p(dip == 1 ? -305 : 45, 189, 60), b = p(147, 170, 114);
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, end.dx, end.dy);
        c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * k
            ..color = Color(color),
        );
      }
    }
    if (!labMode) return;
    if (preset &&
        state.uart1?['espEnabled'] != true &&
        parts.isEmpty &&
        (state.exerciseId == 'led_ratio' || state.exerciseId == 'button_led')) {
      final levels = state.raw['lab']?['levels'];
      box(136, -72, 0, 202, 144, 5, 0xff14344c);
      label('GPIO', 250, -47, 6, 14);
      label('EXT', 306, -47, 6, 14);
      for (int i = 1; i <= 2; i++) {
        final id = 'LED$i';
        final led = state.leds.where((l) => l.id == id).firstOrNull;
        final y = -44 + i * 39;
        label('L$i', 158, y, 6, 16);
        label(led?.gpio ?? '—', 203, y, 6, 12);
        for (final (x, v) in [(250, led?.output), (306, levels?[id])]) {
          c.drawCircle(
            p(x, y, 6),
            12 * k,
            Paint()
              ..color = Color(
                v == 1 ? (x == 250 ? 0xff41eaff : 0xffffcf47) : 0xff091624,
              ),
          );
          if (v == 1) {
            c.drawCircle(p(x, y, 6), 5 * k, Paint()..color = Colors.white);
          } else {
            label(v == 0 ? '0' : '–', x, y, 6, 14);
          }
        }
      }
    }
    if (parts.isEmpty &&
        state.uart1?['espEnabled'] != true &&
        (state.exerciseId == 'uart0' || state.exerciseId == 'ethernet')) {
      final uart = state.exerciseId == 'uart0';
      final rate = state.raw['uarts']?['0']?['baud'] as num?;
      box(136, -57, 0, 202, 110, 5, 0xff14344c);
      label(uart ? 'UART0' : 'Ethernet', 237, -31, 6, 19);
      label(
        uart
            ? (rate == null ? '—' : '${rate.round()} baud')
            : (state.raw['ethernet']?['link'] == true
                  ? 'LINK UP'
                  : 'LINK DOWN'),
        237,
        -2,
        6,
        15,
      );
      label(uart ? 'Hardware / Serial' : 'Hardware / Buses', 237, 28, 6, 14);
    }
    final lab = state.raw['lab'] as Map? ?? {};
    final values = lab['levels'] as Map? ?? {};
    final shorts = lab['conflicts'] as List? ?? [];
    for (final n in contacts.keys) {
      if (pins.containsKey('$n')) pads['P$n'] = contacts[n]!;
    }
    box(-348, 179, -25, 696, 223, 13, 0xffa4b8c5);
    box(-348, 179, -12, 696, 218, 10, 0xffe6edf2);
    box(-335, 283, -2, 420, 12, 2, 0xff758ba1);
    void pad(String name, num x, num y) {
      final pt = p(x, y, 1);
      pads[name] = pt;
      box(x - 6, y - 6, -2, 12, 12, 2, 0xff98a8b7);
      box(
        x - 4,
        y - 4,
        0,
        8,
        8,
        1,
        values[name] == 1 ? 0xff00b887 : 0xff15283b,
      );
    }

    for (int col = 1; col <= 16; col++) {
      final x = -303 + (col - 1) * 24;
      box(x - 9, 181, -2, 18, 18, 1, 0xff425970);
      label('$col', x, 190, 1, 11);
      for (int row = 0; row < 6; row++) {
        final y = 218 + row * 23 + (row >= 3 ? 24 : 0);
        final id = 'ABCDEF'[row];
        if (col == 1) {
          box(-342, y - 9, -2, 18, 18, 2, 0xff425970);
          label(id, -333, y, 1, 12);
        }
        if (row % 3 == 0) line(p(x, y), p(x, y + 46), 0xff8aacc2, 3);
        pad('$id$col', x, y);
      }
    }
    for (int i = 0; i < 2; i++) {
      final x = 154 + i * 120;
      final led = 'LED${i + 1}', sw = 'S${i + 1}';
      final on = values[led] == 1;
      final closed = lab['switches']?[sw] == 1;
      box(x - 51, 193, -2, 102, 178, 4, 0xff14344c);
      pad(led, x - 32, 228);
      line(p(x - 26, 228, 3), p(x + 11, 228, 3), gold, 3);
      box(x - 17, 223, 3, 14, 10, 4, 0xffd0a977);
      for (final dx in [-14, -10, -6])
        box(x + dx, 223, 7, 2, 10, 1, 0xff583428);
      final pos = p(x + 21, 228, 14);
      lamps.add(pos);
      c.drawCircle(pos, 16 * k, Paint()..color = const Color(0xff081629));
      if (on)
        c.drawCircle(
          pos,
          29 * k,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xaaffb528), Color(0x00ff9800)],
            ).createShader(Rect.fromCircle(center: pos, radius: 29 * k)),
        );
      c.drawCircle(
        pos,
        12 * k,
        Paint()
          ..color = Color(
            on
                ? 0xffffcf47
                : values[led] == 0
                ? 0xff75442c
                : 0xff405063,
          ),
      );
      c.drawCircle(
        pos + Offset(-3, -4) * k,
        3 * k,
        Paint()..color = Colors.white54,
      );
      label('EXT $led', x, 259, 3, 12);
      pad(sw, x - 32, 298);
      switchBounds[sw] = Rect.fromPoints(p(x - 14, 280), p(x + 42, 317));
      line(p(x - 26, 298), p(x - 13, 298), gold, 3);
      box(x - 13, 286, 2, 52, 24, 5, 0xff061625);
      box(
        x + (closed ? 15 : -10),
        289,
        7,
        20,
        18,
        7,
        closed ? 0xff41edbc : silver,
      );
      label('$sw  ${closed ? 1 : 0}', x, 326, 3, 12);
      final rail = i == 0 ? 'V' : 'G';
      pad(rail, x - 32, 351);
      label(i == 0 ? '3.3V' : 'GND', x + 11, 351, 3);
    }
    final placed = lab['parts'] as Map? ?? {};
    final direct = <String>{
      for (final wire in lab['wires'] ?? [])
        for (final end in wire)
          if (end.startsWith('P') &&
              end.contains('.') &&
              int.tryParse(end[1]) != null)
            end,
    };
    // Only the mapped GPIOs are physically available on the 40-pin DIP.
    // Group internal signals on a separate, explicitly virtual probe strip.
    final probes = <String>[];
    for (final id in direct) {
      final dip = pins.entries.where((e) => e.value == id).firstOrNull;
      final contact = dip == null ? null : pads['P${dip.key}'];
      if (contact != null) {
        pads[id] = contact;
      } else {
        probes.add(id);
      }
    }
    if (probes.isNotEmpty) {
      const lampPositions = {'P2.10': 78, 'P1.18': 122, 'P1.20': 242};
      final lampsOnly = probes.every(lampPositions.containsKey);
      final left = lampsOnly ? 48 : -349;
      final right = lampsOnly
          ? 340
          : m.min(348, left + probes.length * 54 + 135);
      box(left, 115, -2, right - left, 38, 3, 0xff433452);
      line(p(left, 115, 2), p(right, 115, 2), 0xffd5a5ff, 2);
      label('VIRTUAL', right - 42, 127, 3, 12);
      label('GPIO', right - 42, 141, 3, 11);
      for (final (i, id) in probes.indexed) {
        final x = lampsOnly ? lampPositions[id]! : left + 27 + (i % 11) * 54;
        final y = 141 + (i ~/ 11) * 34;
        label(id, x, y - 15, 3, 12);
        pad(id, x, y);
      }
    }
    Offset legacy(int slot) =>
        Offset(-234.0 + 234 * (slot % 3), 485.0 + 146 * (slot ~/ 3));
    for (int i = 0; i < 6; i++) bays[i] = p(legacy(i).dx, legacy(i).dy);
    for (final id in [
      ...placed.keys.where((id) => id != moving),
      if (placed.containsKey(moving)) moving!,
    ]) {
      final name = _kind(id);
      final suffix = id.substring(name.length);
      final bank = suffix.isEmpty ? lab : lab['banks']?[suffix];
      final pos = placed[id];
      final at = id == moving && preview != null
          ? preview!
          : pos is int
          ? legacy(pos)
          : Offset(pos[0].toDouble(), pos[1].toDouble());
      final x = at.dx.round(), y = at.dy.round();
      centers[id] = p(x, y);
      box(
        x - _halfWidth(id),
        y - 68,
        -18,
        2 * _halfWidth(id),
        137,
        14,
        id == moving ? 0xff33d8ab : 0xff708ba7,
      );
      box(
        x - _halfWidth(id) + 3,
        y - 65,
        -4,
        2 * _halfWidth(id) - 6,
        131,
        4,
        0xff172c42,
      );
      if (name != 'LED' && suffix.isNotEmpty)
        label(suffix, x + 93, y + 53, 7, 12);
      // Order the header like the DIP row to keep each signal traceable.
      final pins = switch (name) {
        'SPI' => 'SI SO CLK CS',
        'BT' => 'RX TX',
        _ => sockets[name]!,
      }.split(' ');
      if (name != 'ESP') {
        for (int i = 0; i < pins.length; i++) {
          final px = x + (i - (pins.length - 1) / 2) * 25;
          pad('$id.${pins[i]}', px, y - 50);
          if (name != 'LED') label(pins[i], px, y - 32, 3, 11);
        }
      }
      bool high(String pin) => values['$id.$pin'] == 1;
      if (name == 'LED') {
        final on = high('IN');
        final pt = p(x, y + 12, 6);
        final wire = (lab['wires'] as List? ?? const [])
            .where((w) => w.contains('$id.IN'))
            .firstOrNull;
        final source = wire == null
            ? '—'
            : wire.firstWhere((v) => v != '$id.IN');
        label(id, x - 33, y - 28, 4, 12);
        label(source, x + 30, y - 28, 4, 11);
        label('R  ·  GND', x, y + 52, 3, 12);
        if (on)
          c.drawCircle(
            pt,
            35 * k,
            Paint()
              ..color = const Color(0x66ff513d)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
          );
        c.drawCircle(pt, 25 * k, Paint()..color = const Color(0xff08121f));
        c.drawCircle(
          pt,
          21 * k,
          Paint()..color = Color(on ? 0xffff4937 : 0xff662c32),
        );
        c.drawCircle(
          pt - Offset(6 * k, 7 * k),
          6 * k,
          Paint()..color = Color(on ? 0xffffe8be : 0xff905055),
        );
      } else if (name == 'ESP') {
        final port = lab['espPorts']?[id];
        final header = drawEsp01(
          x - 3,
          y - 4,
          powered: port != null || values['$id.VCC'] == 1,
        );
        for (final terminal in header.entries) {
          pads['$id.${terminal.key}'] = terminal.value;
        }
        label(port == null ? 'ESP8266' : 'UART$port', x, y + 56, 6, 10);
      } else if (name == 'BT') {
        box(x - 70, y - 15, 0, 140, 62, 4, 0xff225965);
        label('${modules[name]}$suffix', x, y + 6, 6, 17);
        final port = lab['bluetoothPorts']?[id];
        label(port == null ? 'TX ↔ RX' : 'UART$port', x, y + 31, 6, 13);
      } else if (name == 'LCD') {
        box(x - 99, y - 21, 0, 198, 74, 7, 0xff086561);
        box(x - 94, y - 16, 7, 188, 65, 4, 0xff10263d);
        for (int i = 0; i < 2; i++)
          label(
            (lab['displays']?[id] ?? lab['lcd'])[i],
            x,
            y + 6 + i * 25,
            12,
            16,
          );
      } else if (name == 'RGB') {
        final led = Color.fromARGB(
          255,
          high('R') ? 255 : 31,
          high('G') ? 255 : 31,
          high('B') ? 255 : 31,
        );
        final mid = p(x, y + 15, 6);
        c.drawCircle(mid, 36 * k, Paint()..color = led.withValues(alpha: .21));
        c.drawCircle(mid, 26 * k, Paint()..color = led);
        label('RGB', x - 70, y + 17, 3);
      } else if (name == 'SEG') {
        const segments = [
          [0, 0, 1, 0],
          [1, 0, 1, 1],
          [1, 1, 1, 2],
          [0, 2, 1, 2],
          [0, 1, 0, 2],
          [0, 0, 0, 1],
          [0, 1, 1, 1],
        ];
        for (int i = 0; i < 7; i++) {
          final t = segments[i];
          Offset point(int j) =>
              p(x - 16 + t[j] * 32, y - 15 + t[j + 1] * 32, 5);
          line(point(0), point(2), high(pins[i]) ? 0xffff6451 : 0xff482e39, 6);
        }
        c.drawCircle(
          p(x + 32, y + 49, 4),
          4 * k,
          Paint()..color = Color(high('DP') ? 0xffff6451 : 0xff482e39),
        );
      } else if (name == 'KEY') {
        for (int i = 0; i < 16; i++) {
          final xx = x - 64 + (i % 4) * 43, yy = y - 13 + i ~/ 4 * 20;
          box(
            xx - 18,
            yy - 9,
            0,
            36,
            17,
            5,
            lab['controls']?[id] == i ? 0xff059886 : 0xff425978,
          );
          label('123A456B789C*0#D'[i], xx, yy, 6, 12);
          keys[(id, i)] = p(xx, yy, 6);
        }
      } else if (name == 'POT') {
        final angle = lab['controls'][id] * .04712 - 3.927;
        final center = p(x, y + 13, 5);
        c.drawCircle(center, 28 * k, Paint()..color = const Color(0xff4199e0));
        line(
          center,
          center + Offset(m.cos(angle), m.sin(angle)) * 25 * k,
          0xffffffff,
          4,
        );
        label(
          '${(lab["controls"][id] * .033).toStringAsFixed(2)} V',
          x + 65,
          y + 15,
          6,
          12,
        );
      } else if (['I2C', 'SPI', 'CAN'].contains(name)) {
        final routes = state.raw['buses']?['routes'] as Map? ?? {};
        final connected = routes.entries
            .where(
              (e) =>
                  e.value == 'Connected' &&
                  state.raw['buses']?['devices']?[id]?.contains(e.key) ==
                      true &&
                  (name == 'SPI'
                      ? e.key.startsWith('S')
                      : e.key.startsWith(name)),
            )
            .firstOrNull;
        for (int i = 0; i < 6; i++)
          box(x - 61 + i * 23, y - 13, 1, 9, 65, 2, silver);
        box(x - 79, y - 9, 3, 158, 56, 8, 0xff0a1622);
        final address =
            0x50 + (suffix.isEmpty ? 0 : int.parse(suffix.substring(1)) - 1);
        label(
          name == 'I2C'
              ? 'EEPROM 0x${address.toRadixString(16)}'
              : name == 'SPI' &&
                    state.raw['buses']?['spiModes']?[id] == 'register'
              ? 'SPI register'
              : modules[name]!,
          x,
          y + 6,
          12,
          16,
        );
        label(connected?.key ?? 'OFFLINE', x, y + 30, 12, 12);
        c.drawCircle(
          p(x - 65, y + 30, 12),
          4 * k,
          Paint()..color = Color(connected == null ? 0xffffa13a : 0xff32ffc7),
        );
      } else if (name == 'SERVO') {
        final angle = bank['tools']['servo'];
        box(x - 68, y - 14, 0, 136, 68, 6, 0xff19569a);
        final mid = p(x, y + 21, 10);
        c.drawCircle(mid, 18 * k, Paint()..color = const Color(0xff10263d));
        if (angle != null) {
          final r = (angle - 180) * m.pi / 180;
          line(
            mid,
            p(x + 43 * m.cos(r), y + 21 + 43 * m.sin(r), 10),
            0xfffceccc,
            9,
          );
        }
        label(angle == null ? '—' : '$angle°', x + 43, y + 39, 8);
      } else if (name == 'DMM' || name == 'GEN') {
        final t = bank['tools'], g = t['generator'];
        final v = t['voltage'];
        box(x - 92, y - 16, 0, 184, 67, 4, 0xff051623);
        label(name == 'DMM' ? 'V − COM' : g['wave'], x, y, 5, 12);
        label(
          name == 'DMM'
              ? (v == null ? '—' : '${v.toStringAsFixed(3)} V')
              : (g['enabled'] ? '${g["hz"]} Hz' : 'OFF'),
          x,
          y + 28,
          7,
          21,
        );
      } else if (name == 'LA') {
        for (int i = 0; i < 8; i++) {
          final v = values['$id.D$i'];
          box(
            x - 96 + i * 25,
            y - 12,
            0,
            17,
            26,
            4,
            v == null
                ? 0xff455770
                : v == 1
                ? 0xff3ceebe
                : 0xff2975bb,
          );
          label(v == null ? 'Z' : '$v', x - 88 + i * 25, y + 33, 2);
        }
      } else if (name == 'SCOPE') {
        box(x - 100, y - 21, 0, 200, 76, 2, 0xff051623);
        final trace = bank['trace'] as List;
        for (int i = 0; i < 10; i++)
          line(
            p(x - 99 + 20 * i, y - 20, 3),
            p(x - 99 + 20 * i, y + 54, 3),
            0xff183c54,
          );
        if (trace.isNotEmpty) {
          final span = m.max(1, (trace.last[0] - trace.first[0]) as int);
          for (int ch = 1; ch <= 2; ch++) {
            final color = ch == 1 ? 0xff44f6bb : 0xffffcd48;
            for (int i = 0; i < trace.length; i++) {
              final a = trace[i],
                  b = i + 1 < trace.length ? trace[i + 1] : null;
              if (a[ch] == null) continue;
              double xpos(dynamic row) =>
                  x - 96 + 192 * (row[0] - trace.first[0]) / span;
              final yy = y + ch * 35 - 20 - a[ch] * 23;
              final end = b == null ? x + 96 : xpos(b);
              line(p(xpos(a), yy, 4), p(end, yy, 4), color, 2);
              if (b != null && b[ch] != null)
                line(
                  p(end, yy, 4),
                  p(end, y + ch * 35 - 20 - b[ch] * 23, 4),
                  color,
                  2,
                );
            }
          }
        }
      }
    }
    // Keep preset jumpers outside the breadboard hole matrix. All bends
    // use board coordinates so zoom, pan and hit testing stay in sync.
    List<Offset>? route(String from, String to, Offset a, Offset b) {
      if (state.exerciseId == null) return null;
      if ((to.startsWith('P') || to == 'G' || to == 'V') &&
          !from.startsWith('P') &&
          from != 'V' &&
          from != 'G') {
        return route(to, from, b, a)?.reversed.toList();
      }
      if (from == 'P2.10' && to == 'S1') return [a, p(91, 163), p(91, 298), b];
      if (from == 'P1.18' && to == 'LED1' || from == 'P1.20' && to == 'LED2') {
        return [a, b];
      }
      final part = to.split('.').first;
      if (placed[part] != 0 || part == moving) return null;
      if (part == 'ESP' && (from == 'V' || from == 'G')) {
        final supply = from == 'V';
        final x = supply ? 122 : 242;
        return [
          a,
          p(x, supply ? 408 : 420),
          p(supply ? -144 : -185, supply ? 408 : 420),
          if (supply) Offset(p(-144, 514).dx, b.dy),
          b,
        ];
      }
      final lane = switch (part) {
        'I2C' => ['P0.27', 'P0.28'].indexOf(from),
        'SPI' => ['P11', 'P12', 'P13', 'P14'].indexOf(from),
        'CAN' || 'BT' || 'ESP' => ['P9', 'P10'].indexOf(from),
        _ => -1,
      };
      if (lane < 0) return null;
      final edge = -402 + lane * 12;
      final top = part == 'I2C' ? 157 + lane * 12 : 123 + lane * 13;
      final bottom = part == 'ESP' ? (lane == 0 ? 565 : 432) : 428 - lane * 7;
      return [
        a,
        Offset(a.dx, p(0, top).dy),
        p(edge, top),
        p(edge, bottom),
        Offset(b.dx, p(0, bottom).dy),
        b,
      ];
    }

    void cable(Offset a, Offset b, int color, {(String, String)? wire}) {
      final bend = Offset(0, -m.min(68.0 * k, (a - b).distance * .26));
      final control = (a + b) / 2 + bend;
      final points =
          (wire == null ? null : route(wire.$1, wire.$2, a, b)) ??
          [
            for (int i = 0; i <= 24; i++)
              Offset.lerp(
                Offset.lerp(a, control, i / 24),
                Offset.lerp(control, b, i / 24),
                i / 24,
              )!,
          ];
      final path = Path()..addPolygon(points, false);
      if (wire != null) _wirePoints[wire] = points;
      final selected = wire != null && wire == selectedWire;
      for (final width in selected ? [12, 7] : [7, 4]) {
        final pen = Paint()
          ..color = Color(
            width == (selected ? 12 : 7)
                ? 0xaa091421
                : selected
                ? 0xffe6eefb
                : color,
          )
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width * k;
        c.drawPath(path, pen);
      }
      for (final end in [a, b]) {
        c.drawCircle(end, 6 * k, Paint()..color = const Color(0xff081629));
        c.drawCircle(end, 4.5 * k, Paint()..color = Color(color));
        c.drawCircle(end, 1.8 * k, Paint()..color = Colors.white);
      }
    }

    for (final pair in hideWires ? [] : lab['wires'] ?? []) {
      final a = pads[pair[0]], b = pads[pair[1]];
      if (a != null && b != null)
        cable(
          a,
          b,
          shorts.any((g) => g.contains(pair[0]))
              ? 0xffff394b
              : values[pair[0]] == 1
              ? 0xff49efb6
              : values[pair[0]] == 0
              ? 0xff498fff
              : 0xffeab154,
          wire: (pair[0] as String, pair[1] as String),
        );
    }
    if (origin != null && pads[origin] != null) {
      final start = pads[origin]!;
      if (cursor != null) cable(start, cursor!, 0xfffdcc5b);
      c.drawCircle(
        start,
        9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.amber,
      );
    }
  }
}
