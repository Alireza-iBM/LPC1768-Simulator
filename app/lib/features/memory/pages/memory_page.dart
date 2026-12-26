import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

import '../../../app/app_dependencies.dart';

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key});
  @override
  State<MemoryPage> createState() => _Inspector();
}

class _Inspector extends State<MemoryPage> {
  String address = '0x10000000', data = '';
  Future<void> read([bool step = false]) async {
    final b = AppDependenciesScope.of(context).backend;
    try {
      final result = await b.inspect({
        'action': 'memory',
        'address': address,
        'length': 64,
      });
      final block = result['debug']['memory'];
      final bytes = (block['bytes'] as List).cast<int>();
      String hex(int value, int width) =>
          value.toRadixString(16).padLeft(width, '0').toUpperCase();
      if (mounted)
        setState(
          () => data = [
            for (int i = 0; i < bytes.length; i += 8)
              '0x${hex(block["address"] + i, 8)}   ${bytes.skip(i).take(8).map((v) => hex(v, 2)).join(" ")}   ${String.fromCharCodes(bytes.skip(i).take(8).map((v) => v >= 32 && v < 127 ? v : 46))}',
          ].join('\n'),
        );
    } catch (e) {
      if (mounted) setState(() => data = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final backend = AppDependenciesScope.of(context).backend;
    return ListenableBuilder(
      listenable: backend,
      builder: (context, _) {
        if (!backend.board.loaded)
          return const Center(
            child: UiText('Build a project or load firmware to inspect it.'),
          );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            UiText(
              'MEMORY snapshot',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            TextFormField(
              textDirection: TextDirection.ltr,
              initialValue: address,
              onChanged: (v) => address = v,
              decoration: InputDecoration(
                labelText: tr(context, 'Flash or SRAM address · 64 bytes'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: read,
                child: const UiText('Read snapshot'),
              ),
            ),
            SelectableText(
              textDirection: TextDirection.ltr,
              data,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        );
      },
    );
  }
}
