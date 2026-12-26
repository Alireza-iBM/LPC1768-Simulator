import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

import '../../../app/app_dependencies.dart';

import 'dart:convert';

class CpuPage extends StatefulWidget {
  const CpuPage({super.key});
  @override
  State<CpuPage> createState() => _Inspector();
}

class _Inspector extends State<CpuPage> {
  String data = '';
  Map registers = {};
  Future<void> read([bool step = false]) async {
    final b = AppDependenciesScope.of(context).backend;
    try {
      final result = await b.inspect({'action': step ? 'step' : 'state'});
      final debug = result['debug'];
      if (mounted)
        setState(() {
          registers = debug['registers'];
          data = const JsonEncoder.withIndent('  ')
              .convert(Map<String, dynamic>.from(debug)..remove('registers'));
        });
    } catch (e) {
      if (mounted)
        setState(() {
          registers = {};
          data = e.toString();
        });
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
              'CPU snapshot',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Row(
              children: [
                FilledButton(
                  onPressed: read,
                  child: const UiText('Read snapshot'),
                ),
                TextButton(
                  onPressed: () => read(true),
                  child: const UiText('Step'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final r in registers.entries)
                  SizedBox(
                    width: 192,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: SelectableText(
                          textDirection: TextDirection.ltr,
                          '${r.key.toString().padRight(6)} 0x${r.value.toRadixString(16).padLeft(8, "0").toUpperCase()}',
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (registers.isNotEmpty)
              ExpansionTile(
                title: const UiText('Symbols, source and breakpoints'),
                children: [
                  SelectableText(
                    textDirection: TextDirection.ltr,
                    data,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ],
              )
            else
              UiText(data),
          ],
        );
      },
    );
  }
}
