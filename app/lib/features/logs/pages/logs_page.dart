import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

import '../../../app/app_dependencies.dart';

class LogsPage extends StatelessWidget {
  const LogsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final b = AppDependenciesScope.of(context).backend;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final logs = b.processLogs.trim().split('\n');
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            UiText(
              'Process logs',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            for (final info in [
              b.lastError,
              b.board.error,
              b.board.diagnostics,
            ].whereType<String>())
              SelectableText(textDirection: TextDirection.ltr, info),
            const Divider(),
            SelectableText(
              textDirection: TextDirection.ltr,
              logs.skip(logs.length > 16 ? logs.length - 16 : 0).join('\n'),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            if (logs.length > 16)
              ExpansionTile(
                title: UiText('Earlier output · ${logs.length - 16} lines'),
                children: [
                  SelectableText(
                    textDirection: TextDirection.ltr,
                    logs.take(logs.length - 16).join('\n'),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
