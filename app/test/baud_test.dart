import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/features/hardware/pages/baud_panel.dart';

void main() {
  test('UART divider limit, exact fractional rate and common target', () {
    final v = calculateBaud(24000000, 9600);
    expect(v.baud, 9600);
    for (final target in [1, 300, 115200, 1000000, 2000000]) {
      final d = calculateBaud(24000000, target);
      final mul = d.fdr >> 4, add = d.fdr & 15, dl = d.dlm * 256 + d.dll;
      expect(add, lessThan(mul));
      expect(dl, inInclusiveRange(add == 0 ? 1 : 3, 65535));
      expect(24000000 / (16 * dl * (1 + add / mul)), closeTo(d.baud, 0.00001));
      if (target == 115200)
        expect((d.baud - target).abs() / target, lessThan(.002));
    }
    expect(() => calculateBaud(0, 115200), throwsArgumentError);
  });
}
