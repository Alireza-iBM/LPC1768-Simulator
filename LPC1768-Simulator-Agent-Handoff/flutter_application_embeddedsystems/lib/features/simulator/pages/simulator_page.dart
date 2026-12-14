
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/backend/backend_api.dart';
import '../../../core/backend/backend_controller.dart';

/// Simulation workspace backed by the running Flask backend.
///
/// Compile, firmware upload and run/pause/reset all go through the backend
/// API; the displayed status always comes from the backend snapshot.
class SimulatorPage extends StatefulWidget {
  const SimulatorPage({super.key});

  @override
  State<SimulatorPage> createState() => _SimulatorPageState();
}

class _SimulatorPageState extends State<SimulatorPage> {
  final TextEditingController _sourceController = TextEditingController();

  List<({String id, String title})> _examples = const [];

  String? _selectedExample;

  bool _busy = false;

  String? _message;

  String? _error;

  BackendController get _backend =>
      AppDependenciesScope.of(context).backend;

  BoardSnapshot get _snapshot => _backend.board;

  @override
  void initState() {
    super.initState();

    unawaited(_loadCatalog());
  }

  Future<void> _loadCatalog() async {
    // The exercises catalog is fetched from /api/info once the backend is
    // ready; until then the selector stays empty instead of guessing.
    for (var attempt = 0; attempt < 60; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));

      if (!mounted) {
        return;
      }

      if (!_backend.isReady) {
        continue;
      }

      try {
        final info = await _backend.getInfo();

        if (!mounted) {
          return;
        }

        // /api/info carries the exercise catalog as part of its payload.
        final exercises = info['exercises'] is List
            ? info['exercises'] as List
            : const [];

        setState(() {
          _examples = [
            for (final item in exercises)
              if (item is Map<String, dynamic> &&
                  item['id'] is String &&
                  item['title'] is String)
                (
                  id: item['id'] as String,
                  title: item['title'] as String,
                ),
          ];
        });

        return;
      } catch (_) {
        // Keep retrying until the deadline; no fake catalog is shown.
      }
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
      _error = null;
    });

    try {
      await action();
    } on ApiException catch (error) {
      setState(() {
        _error = error.message;
      });
    } catch (error) {
      setState(() {
        _error = '$error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _loadExampleSource() async {
    final id = _selectedExample;

    if (id == null) {
      return;
    }

    await _run(() async {
      final result = await _backend.getExample(id);

      final source = result['source'];

      setState(() {
        _sourceController.text = source is String ? source : '';
        _message = 'Reference source loaded into the editor. It targets the '
            'ALS trainer GPIO assignments — adapt the pins for the '
            'OM11043 DIP mapping before compiling.';
      });
    });
  }

  Future<void> _compile() async {
    await _run(() async {
      final result = await _backend.compile(_sourceController.text);

      final diagnostics = result['diagnostics'] as String? ?? '';

      setState(() {
        _message = diagnostics.isEmpty
            ? 'Compiled and loaded firmware.'
            : diagnostics;
      });
    });
  }

  Future<void> _uploadHex() async {
    await _run(() async {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['hex'],
      );

      final file = result?.files.single;

      if (file == null || (file.path ?? '').isEmpty) {
        return;
      }

      final hex = await File(file.path!).readAsString();

      await _backend.loadFirmware(hex, file.name);

      setState(() {
        _message = 'Firmware uploaded: ${file.name}';
      });
    });
  }

  Future<void> _control(String action) async {
    await _run(() async {
      await _backend.control(action);
    });
  }

  @override
  void dispose() {
    _sourceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _backend,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Simulator',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Compile, upload and run firmware on the backend simulator',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              _buildFirmwareCard(theme),
              const SizedBox(height: 20),
              _buildEditorCard(theme),
              const SizedBox(height: 20),
              _buildControlCard(theme),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFirmwareCard(ThemeData theme) {
    final board = _snapshot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.memory, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Backend firmware state',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatusChip(
                  label: 'Backend',
                  value: _backend.isReady ? 'ready' : 'disconnected',
                ),
                _StatusChip(label: 'Status', value: board.status),
                _StatusChip(
                  label: 'Firmware',
                  value: board.loaded
                      ? (board.firmwareName ?? 'loaded')
                      : 'none loaded',
                ),
                _StatusChip(
                  label: 'PC',
                  value: board.programCounter ?? 'unavailable',
                ),
              ],
            ),
            if (board.diagnostics != null && board.diagnostics!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                board.diagnostics!,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (board.error != null && board.error!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Runtime error: ${board.error}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEditorCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Firmware source',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 360,
                  child: DropdownButtonFormField<String>(
                    initialValue: _selectedExample,
                    decoration: const InputDecoration(
                      labelText: 'Reference example',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final example in _examples)
                        DropdownMenuItem(
                          value: example.id,
                          child: Text(
                            '${example.id} — ${example.title}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectedExample = value),
                  ),
                ),
                OutlinedButton(
                  onPressed:
                      _selectedExample != null && !_busy && _backend.isReady
                          ? () => unawaited(_loadExampleSource())
                          : null,
                  child: const Text('Load source'),
                ),
                OutlinedButton.icon(
                  onPressed: !_busy && _backend.isReady
                      ? () => unawaited(_uploadHex())
                      : null,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Upload HEX'),
                ),
                FilledButton.icon(
                  onPressed: !_busy && _backend.isReady
                      ? () => unawaited(_compile())
                      : null,
                  icon: const Icon(Icons.build),
                  label: const Text('Compile & load'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sourceController,
              enabled: !_busy,
              maxLines: 16,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
              decoration: const InputDecoration(
                labelText: 'Embedded C source',
                border: OutlineInputBorder(),
                hintText: 'Write or paste firmware C source here…',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'The reference examples were written for the ALS trainer '
              'board GPIO assignments. Adapt pin usage to the verified '
              'OM11043 DIP mapping (Hardware page) before compiling for '
              'the onboard LEDs.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                'Error: $_error',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildControlCard(ThemeData theme) {
    final ready = _backend.isReady && !_busy;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Simulation control',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: ready ? () => unawaited(_control('run')) : null,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Run'),
                ),
                OutlinedButton.icon(
                  onPressed: ready ? () => unawaited(_control('pause')) : null,
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                ),
                OutlinedButton.icon(
                  onPressed: ready ? () => unawaited(_control('reset')) : null,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Run starts the backend CPU worker, pause stops it between '
              'instruction slices and reset reloads the firmware. Status '
              'chips above reflect the backend snapshot only.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.value});

  final String label;

  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.4,
        ),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Text(
        '$label: $value',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
