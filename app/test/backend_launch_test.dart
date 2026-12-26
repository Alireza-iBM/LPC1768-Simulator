import 'dart:io';

import 'package:flutter_application_embeddedsystems/core/backend/backend_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';

void main() {
  test(
    'launches on a free port and stops the owned OM11043 backend once',
    () async {
      final occupied = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(occupied.close);
      var unrelatedConnections = 0;
      occupied.listen((socket) {
        unrelatedConnections++;
        socket.destroy();
      });
      final server = await BackendProcess.launch(
        port: occupied.port,
        onLog: print,
      );
      addTearDown(server.stop);
      expect(File(server.executable).existsSync(), isTrue);
      expect(server.port, isNot(occupied.port));
      final api = BackendApi(port: server.port, instance: server.instance);
      addTearDown(api.close);
      final info = await api.getInfo();
      expect(info['board']['board']['model'], 'OM11043');
      expect(unrelatedConnections, 0);

      final stop = server.stop();
      expect(server.stop(), same(stop));
      await stop;
      expect(await server.exitCode, 0);
      expect(server.isRunning, isFalse);
      await expectLater(api.getInfo(), throwsA(isA<ApiException>()));
    },
    skip: Platform.environment['LPC_SMOKE_TEST'] != '1',
  );
}
