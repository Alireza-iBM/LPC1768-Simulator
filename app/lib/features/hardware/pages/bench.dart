import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

import 'dart:math' as math;

class Bench extends StatefulWidget {
  final Map lab;
  final ValueChanged<Map<String, dynamic>> patch;
  final String? initialTool;
  final String? initialPart;
  const Bench(
    this.lab,
    this.patch, {
    super.key,
    this.initialTool,
    this.initialPart,
  });
  @override
  State<Bench> createState() => _BenchState();
}

class _BenchState extends State<Bench> {
  late String active = widget.initialTool ?? 'Logic analyzer';
  Map? frozen;
  late String? selectedId = widget.initialPart;
  int window = 128;
  double? hz, duty;
  String? wave;
  bool? enabled;
  @override
  Widget build(BuildContext context) {
    final parts = widget.lab['parts'] as Map? ?? {};
    final part =
        const {
          'Logic analyzer': 'LA',
          'Scope': 'SCOPE',
          'Meter': 'DMM',
          'Generator': 'GEN',
        }[active] ??
        'SERVO';

    final options = parts.keys
        .where((id) => id.split('#').first == part)
        .toList();
    final selected = options.contains(selectedId)
        ? selectedId
        : options.firstOrNull;
    final suffix = selected?.substring(part.length) ?? '';
    final lab =
        frozen ??
        (suffix.isEmpty
            ? widget.lab
            : {...widget.lab, ...widget.lab['banks'][suffix] as Map});

    final tools = lab['tools'] as Map? ?? {};
    final gen = tools['generator'] as Map? ?? {};
    final pwm = tools['pwm'] as Map? ?? {};
    final logic = active == 'Logic analyzer';
    final data = (logic ? tools['logic'] : lab['trace']) as List? ?? [];
    final trace = data.skip(math.max(0, data.length - window)).toList();
    final unit = logic ? 'ns' : lab['unit'];
    final span = trace.length < 2 ? 0 : trace.last[0] - trace.first[0];
    final meter = tools['voltage'];
    final freq = tools['frequency'];
    final pulse = tools['pulse'];
    final currentHz = hz ?? (gen['hz'] ?? 5).toDouble();
    final currentDuty = duty ?? (gen['duty'] ?? 50).toDouble();
    Widget reading(String value, String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xff0c2032),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(label, style: const TextStyle(color: Color(0xffadc8de))),
          UiText(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              fontSize: 30,
              color: Color(0xff68eccd),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          children: [
            for (final name in [
              'Logic analyzer',
              'Scope',
              'Meter',
              'Generator',
              'PWM & servo',
            ])
              ChoiceChip(
                label: UiText(name),
                selected: active == name,
                onSelected: (_) => setState(() {
                  active = name;
                  selectedId = null;
                  hz = null;
                  duty = null;
                  wave = null;
                  enabled = null;
                  frozen = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (options.length > 1)
          Wrap(
            children: [
              for (final id in options)
                ChoiceChip(
                  label: Text(id),
                  selected: selected == id,
                  onSelected: (_) => setState(() {
                    selectedId = id;
                    frozen = null;
                    hz = null;
                    duty = null;
                    wave = null;
                    enabled = null;
                  }),
                ),
            ],
          ),
        if (part != 'SERVO' && options.isEmpty)
          UiText('Place $part in a board bay and wire its terminals.')
        else if (logic || active == 'Scope') ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              FilledButton.tonal(
                onPressed: () =>
                    setState(() => frozen = frozen == null ? lab : null),
                child: UiText(frozen == null ? 'Freeze' : 'Live'),
              ),
              for (final n in [16, 64, 128, 256])
                ChoiceChip(
                  label: UiText('$n'),
                  selected: window == n,
                  onSelected: (_) => setState(() => window = n),
                ),
              UiText(
                '${trace.length} samples   •   ${unit == 'ns' ? (span / 1e6).toStringAsFixed(3) + ' ms' : '$span ticks'}',
              ),
              IconButton(
                tooltip: tr(context, 'Expand'),
                icon: const Icon(Icons.open_in_full),
                onPressed: () => showDialog(
                  context: context,
                  builder: (ctx) => Dialog.fullscreen(
                    child: Scaffold(
                      appBar: AppBar(
                        title: UiText('$active   ·   captured snapshot'),
                      ),
                      body: SizedBox.expand(
                        child: CustomPaint(
                          painter: TracePlot(trace, logic ? 8 : 2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: logic ? 330 : 210,
            child: CustomPaint(painter: TracePlot(trace, logic ? 8 : 2)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (int i = 1; i <= (logic ? 8 : 2); i++)
                UiText(
                  measure(trace, i, unit),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                ),
            ],
          ),
          const UiText(
            'Gray = floating. Timing follows the simulation clock. Short pulses can be missed.',
          ),
        ] else if (active == 'Meter') ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              reading(
                meter == null ? '—' : '${meter.toStringAsFixed(3)} V',
                'V − COM  /  instantaneous',
              ),
              reading(
                tools['linked'] == true ? 'Closed' : 'Open',
                'Wire continuity',
              ),
              reading(
                freq == null ? '—' : '${freq["hz"].toStringAsFixed(2)} Hz',
                'Square / PWM source at V',
              ),
              reading(
                freq == null ? '—' : '${freq["duty"].toStringAsFixed(2)}%',
                'Duty cycle',
              ),
            ],
          ),
          const UiText(
            'Connect both probes. Continuity checks shared wiring only.',
          ),
        ] else if (active == 'Generator') ...[
          Wrap(
            spacing: 8,
            children: [
              for (final w in ['Square', 'Sine', 'Triangle'])
                ChoiceChip(
                  label: UiText(w),
                  selected: (wave ?? gen['wave']) == w,
                  onSelected: (_) => setState(() => wave = w),
                ),
            ],
          ),
          UiText('Frequency   ${currentHz.round()} Hz'),
          Slider(
            value: math.log(currentHz) / math.ln10,
            min: 0,
            max: 4.000001,
            onChanged: (v) => setState(
              () => hz = math.pow(10, v).round().clamp(1, 10000).toDouble(),
            ),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final n in [1, 5, 10, 50, 100, 1000, 10000])
                TextButton(
                  onPressed: () => setState(() => hz = n.toDouble()),
                  child: UiText('$n Hz'),
                ),
            ],
          ),
          if ((wave ?? gen['wave']) == 'Square') ...[
            UiText('High time   ${currentDuty.round()}%'),
            Slider(
              value: currentDuty,
              min: 1,
              max: 99,
              divisions: 98,
              onChanged: (v) => setState(() => duty = v),
            ),
          ],
          SwitchListTile(
            title: const UiText('Output enabled   ·   0–3.3 V'),
            value: enabled ?? gen['enabled'] ?? false,
            onChanged: (v) => setState(() => enabled = v),
          ),
          FilledButton(
            onPressed: () => widget.patch({
              'op': 'generator',
              'part': selected,
              'settings': {
                'wave': wave ?? gen['wave'],
                'enabled': enabled ?? gen['enabled'],
                'hz': currentHz.round(),
                'duty': currentDuty.round(),
              },
            }),
            child: const UiText('Apply signal'),
          ),
          UiText(
            'Active   ${gen["wave"]}    ${gen["hz"]} Hz    ${tools["genV"]?.toStringAsFixed(2) ?? "OFF"} V',
          ),
        ] else ...[
          if (pwm.isEmpty)
            const UiText(
              'Configure single-edge PWM1 on P26 through P21 in firmware.',
            ),
          for (final entry in pwm.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  reading(
                    '${entry.value["hz"].toStringAsFixed(2)} Hz',
                    entry.key,
                  ),
                  reading('${entry.value["duty"].toStringAsFixed(2)}%', 'Duty'),
                  reading(
                    '${entry.value["us"].toStringAsFixed(1)} µs',
                    'High time',
                  ),
                ],
              ),
            ),
          if (options.isNotEmpty) ...[
            reading(
              tools['servo'] == null ? '—' : '${tools["servo"]}°',
              'Servo target',
            ),
            UiText(
              pulse == null
                  ? 'Connect SIG to PWM or a square source.'
                  : 'Ideal servo   ·   1–2 ms maps to 0–180°   ·   40–60 Hz',
            ),
          ],
        ],
      ],
    );
  }

  String measure(List rows, int i, String unit) {
    final label = active == 'Scope' ? 'CH$i' : 'D${i - 1}';
    num? rise, fall, period, high;
    for (int j = 1; j < rows.length; j++) {
      final a = rows[j - 1], b = rows[j];
      if (b[i] == null) {
        rise = fall = period = high = null;
      }
      if (a[i] == 1 && b[i] == 0) fall = b[0];
      if (a[i] == 0 && b[i] == 1) {
        if (rise != null && fall != null && fall > rise && b[0] > fall) {
          period = b[0] - rise;
          high = fall - rise;
        }
        rise = b[0];
        fall = null;
      }
    }
    if (period == null || high == null) {
      final value = rows.isEmpty ? null : rows.last[i] as num?;
      final reading = value == null
          ? '—'
          : active == 'Scope'
          ? '${(value * 3.3).toStringAsFixed(2)} V'
          : '$value';
      return '$label   $reading';
    }
    return '$label   ${unit == "ns" ? (1e9 / period).toStringAsFixed(2) + " Hz" : "$period ticks"}   ${(high * 100 / period).toStringAsFixed(1)}%';
  }
}

class TracePlot extends CustomPainter {
  final List rows;
  final int channels;
  TracePlot(this.rows, this.channels);
  @override
  bool shouldRepaint(TracePlot old) => true;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xff071624));
    final w = s.width - 62, h = s.height / channels;
    for (int i = 0; i <= 10; i++)
      c.drawLine(
        Offset(50 + w * i / 10, 0),
        Offset(50 + w * i / 10, s.height),
        Paint()..color = const Color(0xff20374c),
      );
    final span = rows.isEmpty
        ? 1
        : math.max(1, (rows.last[0] - rows.first[0]) as int);
    double x(dynamic row) => 50 + w * (row[0] - rows.first[0]) / span;
    for (int i = 1; i <= channels; i++) {
      final color =
          Colors.primaries[(i * 4 + 2) % Colors.primaries.length].shade200;
      final label = TextPainter(
        text: TextSpan(
          text: channels == 2 ? 'CH$i' : 'D${i - 1}',
          style: TextStyle(color: color, fontSize: 15),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(c, Offset(9, (i - .5) * h - 9));
      double y(dynamic row) {
        final value = row[i] as num?;
        return (i - (value == null ? .5 : .2 + .6 * value.clamp(0, 1))) * h;
      }

      final pen = Paint()..strokeWidth = 2;
      for (int j = 0; j < rows.length; j++) {
        final a = rows[j], b = j + 1 < rows.length ? rows[j + 1] : null;
        final end = b == null ? s.width - 12 : x(b);
        pen.color = a[i] == null ? Colors.blueGrey : color;
        c.drawLine(Offset(x(a), y(a)), Offset(end, y(a)), pen);
        if (b != null) c.drawLine(Offset(end, y(a)), Offset(end, y(b)), pen);
      }
    }
  }
}
