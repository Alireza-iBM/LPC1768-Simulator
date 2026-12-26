import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

typedef Divisors = ({int dll, int dlm, int fdr, double baud});

Divisors calculateBaud(int pclk, int target) {
  if (pclk <= 0 || target <= 0 || pclk > 1000000000 || target > 1000000000)
    throw ArgumentError('Invalid rate');
  Divisors? best;
  for (int mul = 1; mul <= 15; mul++) {
    for (int add = 0; add < mul; add++) {
      final base = pclk * mul / (16 * (mul + add));
      final ideal = base / target;
      for (final n in [ideal.floor(), ideal.ceil()]) {
        final dl = n.clamp(add == 0 ? 1 : 3, 65535);
        final baud = base / dl;
        if (best == null ||
            (baud - target).abs() < (best.baud - target).abs()) {
          best = (dll: dl & 255, dlm: dl >> 8, fdr: mul * 16 + add, baud: baud);
        }
      }
    }
  }
  return best!;
}

class BaudPanel extends StatefulWidget {
  final Map<String, dynamic>? uart;
  const BaudPanel(this.uart, {super.key});
  @override
  State<BaudPanel> createState() => _BaudState();
}

class _BaudState extends State<BaudPanel> {
  String hz = '24000000', rate = '115200';
  @override
  Widget build(BuildContext context) {
    final clock = int.tryParse(hz) ?? 0, goal = int.tryParse(rate) ?? 0;
    final settings =
        clock > 0 && goal > 0 && clock <= 1000000000 && goal <= 1000000000
        ? calculateBaud(clock, goal)
        : null;
    final uart = widget.uart;
    String hex(int n) =>
        '0x${n.toRadixString(16).padLeft(2, '0').toUpperCase()}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'UART1 · Baud rate calculator',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const UiText('Enter the UART peripheral clock in Hz.'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    textDirection: TextDirection.ltr,
                    initialValue: hz,
                    decoration: InputDecoration(
                      labelText: tr(context, 'PCLK (Hz)'),
                    ),
                    onChanged: (v) => setState(() => hz = v.trim()),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    textDirection: TextDirection.ltr,
                    initialValue: rate,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Target baud'),
                    ),
                    onChanged: (v) => setState(() => rate = v.trim()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (settings == null)
              const UiText('Use positive integers up to 1,000,000,000.')
            else ...[
              UiText(
                '${settings.baud.toStringAsFixed(2)} baud   •   error ${((settings.baud / goal - 1) * 100).toStringAsFixed(3)}%   •   ${(1e6 / settings.baud).toStringAsFixed(3)} µs/bit',
              ),
              SelectableText(
                textDirection: TextDirection.ltr,
                'DLL ${hex(settings.dll)}   DLM ${hex(settings.dlm)}   FDR ${hex(settings.fdr)}   MULVAL ${settings.fdr >> 4}   DIVADDVAL ${settings.fdr & 15}',
              ),
              SelectableText(
                textDirection: TextDirection.ltr,
                'LPC_UART1->LCR = 0x83;\nLPC_UART1->DLL = ${hex(settings.dll)}; LPC_UART1->DLM = ${hex(settings.dlm)};\nLPC_UART1->FDR = ${hex(settings.fdr)}; LPC_UART1->LCR = 0x03;',
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ],
            if (uart?['dll'] != null)
              UiText(
                "Firmware registers     DLL ${hex(uart!['dll'])}   DLM ${hex(uart['dlm'])}   FDR ${hex(uart['fdr'])}",
              ),
          ],
        ),
      ),
    );
  }
}
