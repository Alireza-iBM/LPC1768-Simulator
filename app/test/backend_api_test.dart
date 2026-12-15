import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_embeddedsystems/core/backend/backend_api.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';

Map<String, dynamic> om11043Snapshot({bool running = false}) {
  return {
    'boardModel': 'om11043',
    'boardName': 'mbed NXP LPC1768',
    'status': running ? 'running' : 'ready',
    'loaded': false,
    'firmwareName': 'No firmware loaded',
    'diagnostics': 'Compile Embedded C or upload an Intel HEX file.',
    'error': null,
    'pc': '0x00000000',
    'ticks': 0,
    'elapsedSeconds': 0.0,
    'leds': [
      {'id': 'LED1', 'gpio': 'P1.18', 'output': 1, 'on': null},
      {'id': 'LED2', 'gpio': 'P1.20', 'output': 0, 'on': null},
      {'id': 'LED3', 'gpio': 'P1.21', 'output': 0, 'on': null},
      {'id': 'LED4', 'gpio': 'P1.23', 'output': 1, 'on': null},
    ],
    'gpio': [
      for (var port = 0; port < 5; port++)
        {
          'port': port,
          'direction': port == 1 ? '0x00040000' : '0x00000000',
          'latch': port == 1 ? '0x00040000' : '0x00000000',
          'value': port == 1 ? '0x00040000' : '0x00000000',
        },
    ],
    'uart1': {'fifoSize': 16, 'rxCount': 0, 'txCount': 0},
  };
}

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  final requests = <String>[];
  var rejectControl = false;
  late HttpServer server;
  late BackendApi api;

  setUp(() async {
    requests.clear();
    rejectControl = false;

    await HttpOverrides.runWithHttpOverrides(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

      api = BackendApi(host: '127.0.0.1', port: server.port);
    }, _RealHttpOverrides());

    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add('${request.method} ${request.uri.path} $body');

      final response = request.response
        ..headers.contentType = ContentType.json;
      var status = HttpStatus.ok;
      Map<String, dynamic> payload;

      switch (request.uri.path) {
        case '/api/info':
          payload = {
            'board': {
              'board': {'name': 'mbed NXP LPC1768', 'model': 'OM11043'},
              'dip_gpio_mapping': {'13': 'P0.15', '14': 'P0.16'},
              'onboard_leds': [
                {'id': 'LED1', 'gpio': 'P1.18', 'active_level': null},
              ],
              'uart': {
                'UART1': {
                  'tx': {'gpio': 'P0.15', 'dip': 13},
                  'rx': {'gpio': 'P0.16', 'dip': 14},
                },
              },
            },
            'compiler': {'name': 'zig'},
            'exercises': [
              {'id': 'lab6_blink', 'title': 'Blink LD2-LD9'},
            ],
            'backend': 'Unicorn 2.1.4 / Cortex-M3',
          };
          break;
        case '/api/state':
          payload = om11043Snapshot();
          break;
        case '/api/examples/lab6_blink':
          payload = {'source': 'int main(void) { return 0; }'};
          break;
        case '/api/compile':
          payload = {
            'state': om11043Snapshot(),
            'hex': ':00000001FF\n',
            'diagnostics': 'Compiled C program',
          };
          break;
        case '/api/firmware':
          payload = om11043Snapshot();
          break;
        case '/api/control':
          if (rejectControl || !body.startsWith('{"action":"')) {
            status = HttpStatus.badRequest;
            payload = {'error': 'Unknown runtime control.'};
          } else {
            payload = om11043Snapshot(running: body.contains('"run"'));
          }
          break;
        case '/api/uart/receive':
          payload = {
            ...om11043Snapshot(),
            'accepted': 2,
            'dropped': 0,
          };
          break;
        case '/api/uart/transmit/read':
          payload = {
            ...om11043Snapshot(),
            'bytes': [79],
          };
          break;
        default:
          status = HttpStatus.notFound;
          payload = {'error': 'Not found.'};
      }

      response.statusCode = status;
      response.write(jsonEncode(payload));
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('calls every backend route with the expected JSON body', () async {
    final info = await api.getInfo();
    final board = info['board'] as Map<String, dynamic>;
    expect((board['board'] as Map<String, dynamic>)['model'], 'OM11043');

    final example = await api.getExample('lab6_blink');
    expect(example['source'], 'int main(void) { return 0; }');

    final compiled = await api.compile('int main(void) { return 0; }');
    expect(compiled['diagnostics'], 'Compiled C program');

    await api.loadFirmware(':00000001FF\n', 'idle.hex');
    final run = await api.control('run');
    expect(run['status'], 'running');
    await api.control('pause');
    await api.control('reset');

    final received = await api.uartReceive('AT\r\n');
    expect(received['accepted'], 2);

    final drained = await api.uartDrainTransmit();
    expect(drained['bytes'], [79]);

    expect(requests, [
      'GET /api/info ',
      'GET /api/examples/lab6_blink ',
      'POST /api/compile '
          '{"source":"int main(void) { return 0; }","language":"c"}',
      r'POST /api/firmware {"hex":":00000001FF\n","name":"idle.hex"}',
      'POST /api/control {"action":"run"}',
      'POST /api/control {"action":"pause"}',
      'POST /api/control {"action":"reset"}',
      r'POST /api/uart/receive {"text":"AT\r\n"}',
      'POST /api/uart/transmit/read {}',
    ]);
  });

  test('surfaces the backend error message', () async {
    rejectControl = true;

    await expectLater(
      api.control('bogus'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 400)
            .having(
              (error) => error.message,
              'message',
              'Unknown runtime control.',
            ),
      ),
    );
  });

  test('reads the OM11043 fields the pages render', () async {
    final board = BoardSnapshot(await api.getState());

    expect(board.boardModel, 'om11043');
    expect(board.boardName, 'mbed NXP LPC1768');
    expect(board.status, 'ready');
    expect(board.loaded, isFalse);
    expect(board.error, isNull);
    expect(board.programCounter, '0x00000000');
    expect(board.ticks, 0);
    expect(board.elapsedSeconds, 0.0);

    expect(board.leds.map((led) => led.output).toList(), [1, 0, 0, 1]);
    expect(board.leds.map((led) => led.gpio).toList(), [
      'P1.18',
      'P1.20',
      'P1.21',
      'P1.23',
    ]);
    expect(board.leds.every((led) => led.on == null), isTrue);

    expect(board.uart1?['fifoSize'], 16);
    expect(board.uart1?['rxCount'], 0);
    expect(board.uart1?['txCount'], 0);

    final pin = BoardSnapshot.pinState(board.gpioPorts, 1, 18);
    expect(pin, isNotNull);
    expect(pin!.output, isTrue);
    expect(pin.level, isTrue);
    expect(pin.value, 1);

    final input = BoardSnapshot.pinState(board.gpioPorts, 0, 0);
    expect(input!.output, isFalse);
    expect(input.value, 0);
  });
}
