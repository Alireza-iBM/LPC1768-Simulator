import '../../../app/output_lights.dart';

import 'package:flutter_application_embeddedsystems/app/language.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/backend/backend_api.dart';
import '../../../core/backend/backend_controller.dart';

class SimulatorPage extends StatefulWidget {
  const SimulatorPage({required this.sourceController, super.key});

  final TextEditingController sourceController;

  @override
  State<SimulatorPage> createState() => _SimulatorPageState();
}

class _SimulatorPageState extends State<SimulatorPage> {
  TextEditingController get _sourceController => widget.sourceController;

  bool _busy = false;

  String? _message;

  String? _error;
  String? _exercise;
  String _exerciseFile = 'main.c';
  Map<String, String> _exerciseSources = const {};
  final _exerciseDrafts = <String, Map<String, String>>{};
  final _exerciseController = TextEditingController();

  BackendController get _backend => AppDependenciesScope.of(context).backend;

  BoardSnapshot get _snapshot => _backend.board;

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
      if (!mounted) return;
      setState(() => _error = error.message);
      if (error.statusCode == 409) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: UiText(error.message)));
      }
    } catch (error) {
      if (!mounted) return;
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

  @override
  void dispose() {
    _exerciseController.dispose();
    super.dispose();
  }

  Future<void> _selectExercise(String id) async {
    if (id.isEmpty) {
      setState(() {
        _exercise = null;
        _error = null;
        _message = null;
      });
      return;
    }
    await _run(() async {
      final result = await _backend.getExerciseSource(id);
      if (!mounted) return;
      final files =
          (result['files'] as Map?)?.cast<String, String>() ??
          {'main.c': result['source'] as String};
      final settings = AppDependenciesScope.of(context).settings;
      final saved = settings?.exerciseDraft(id);
      _exerciseDrafts.putIfAbsent(id, () {
        if (saved == null) return {};
        final parsed = jsonDecode(saved) as Map<String, dynamic>;
        return {
          for (final entry in parsed.entries)
            if (files.containsKey(entry.key) && entry.value is String)
              entry.key: entry.value as String,
        };
      });
      setState(() {
        _exercise = id;
        _exerciseSources = files;
        _showExerciseFile('main.c');
      });
    });
  }

  void _showExerciseFile(String file) {
    _exerciseFile = file;
    _exerciseController.value = TextEditingValue(
      text: _exerciseDrafts[_exercise]?[file] ?? _exerciseSources[file]!,
    );
  }

  void _updateExerciseDraft(String value) {
    final files = _exerciseDrafts.putIfAbsent(_exercise!, () => {});
    if (value == _exerciseSources[_exerciseFile]) {
      files.remove(_exerciseFile);
    } else {
      files[_exerciseFile] = value;
    }
  }

  Future<void> _saveExerciseDraft() async {
    final id = _exercise;
    if (id == null) return;
    await _run(() async {
      final settings = AppDependenciesScope.of(context).settings;
      settings?.setExerciseDraft(id, jsonEncode(_exerciseDrafts[id] ?? {}));
      setState(() => _message = 'Exercise draft saved.');
    });
  }

  Future<void> _runExercise(String id) async {
    final edits = _exerciseDrafts[id] ?? const <String, String>{};
    await _run(() async {
      await _backend.runExercise(
        id,
        source: _exerciseSources.length == 1 ? edits['main.c'] : null,
        files: _exerciseSources.length > 1 && edits.isNotEmpty ? edits : null,
      );
    });
  }

  Future<void> _compile() async {
    await _run(() async {
      final result = await _backend.compile(_sourceController.text);

      if (!mounted) return;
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

      if (!mounted) return;
      await _backend.loadFirmware(hex, file.name);
      if (!mounted) return;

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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _backend,
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, bounds) {
            final controls = [
              UiText('Simulator', style: theme.textTheme.headlineMedium),
              _buildControlCard(theme),
              if (_backend.ertsExercises.isNotEmpty) _buildExercises(),
              ExpansionTile(
                title: const UiText('Firmware details'),
                children: [_buildFirmwareCard(theme)],
              ),
            ];
            final twoPanes = bounds.maxWidth >= 1000 && bounds.maxHeight >= 410;
            if (!twoPanes) {
              return ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  ...controls.take(controls.length - 1),
                  _buildEditorCard(
                    theme,
                    lines: bounds.maxHeight < 580 ? 6 : 10,
                  ),
                  controls.last,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                    primary: false,
                    children: controls,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                    child: _buildEditorCard(theme, fill: true),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFirmwareCard(ThemeData theme) {
    final board = _snapshot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.memory, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: UiText(
                    'Backend firmware state',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
              UiText(board.diagnostics!, style: theme.textTheme.bodySmall),
            ],
            if (board.error != null && board.error!.isNotEmpty) ...[
              const SizedBox(height: 8),
              UiText(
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

  Widget _buildExercises() {
    final exercises = _backend.ertsExercises;
    final id = _exercise;
    final active = _snapshot.exerciseId;
    final ready = _backend.isReady && !_busy;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  value: id ?? '',
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: UiText('Custom firmware'),
                    ),
                    for (final item in exercises)
                      DropdownMenuItem(
                        value: item['id'] as String,
                        child: UiText(item['title'] as String),
                      ),
                  ],
                  onChanged: ready
                      ? (value) => unawaited(_selectExercise(value!))
                      : null,
                ),
                if (id != null)
                  FilledButton.icon(
                    onPressed: ready && _snapshot.status != 'running'
                        ? () => unawaited(_runExercise(id))
                        : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const UiText('Load exercise circuit and run'),
                  ),
                if (active != null)
                  OutlinedButton.icon(
                    onPressed: ready
                        ? () => unawaited(
                            _run(() async {
                              await _backend.cancelExercise(active);
                              if (mounted) {
                                setState(() => _message = 'Exercise canceled.');
                              }
                            }),
                          )
                        : null,
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const UiText('Cancel exercise'),
                  ),
                if (active == 'button_led')
                  OutlinedButton(
                    onPressed: ready && _snapshot.status == 'running'
                        ? () => unawaited(
                            _run(() async {
                              final lab = _snapshot.raw['lab'] as Map?;
                              if ((lab?['switches'] as Map?)?['S1'] == 0) {
                                await _backend.patchLab({
                                  'op': 'switch',
                                  'id': 'S1',
                                });
                              }
                              await _backend.patchLab({
                                'op': 'switch',
                                'id': 'S1',
                              });
                            }),
                          )
                        : null,
                    child: const UiText('Press S1'),
                  ),
              ],
            ),
            for (final spec in exercises)
              if (spec['id'] == id) UiText(spec['hint'] as String),
          ],
        ),
      ),
    );
  }

  Widget _buildEditorCard(
    ThemeData theme, {
    int lines = 10,
    bool fill = false,
  }) {
    final viewingExercise = _exercise != null;
    final editor = TextField(
      textDirection: TextDirection.ltr,
      controller: viewingExercise ? _exerciseController : _sourceController,
      onChanged: viewingExercise ? _updateExerciseDraft : null,
      enabled: !_busy,
      maxLines: fill ? null : lines,
      expands: fill,
      textAlignVertical: TextAlignVertical.top,
      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
      decoration: InputDecoration(
        labelText: viewingExercise
            ? _exerciseFile
            : tr(context, 'Embedded C source'),
        border: OutlineInputBorder(),
        hintText: tr(context, 'Write or paste firmware C source here…'),
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Firmware source',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            if (viewingExercise &&
                AppDependenciesScope.of(context).settings != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => unawaited(_saveExerciseDraft()),
                  icon: const Icon(Icons.save_outlined),
                  label: const UiText('Save exercise draft'),
                ),
              ),
            if (viewingExercise && _exerciseSources.length > 1)
              DropdownButton<String>(
                value: _exerciseFile,
                items: [
                  for (final name in _exerciseSources.keys)
                    DropdownMenuItem(
                      value: name,
                      child: Text(name, textDirection: TextDirection.ltr),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (name) => setState(() => _showExerciseFile(name!)),
              ),
            if (!viewingExercise)
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: _busy ? null : _sourceController.clear,
                    child: const UiText('Clear source'),
                  ),
                  OutlinedButton.icon(
                    onPressed: !_busy && _backend.isReady
                        ? () => unawaited(_uploadHex())
                        : null,
                    icon: const Icon(Icons.upload_file),
                    label: const UiText('Upload HEX'),
                  ),
                  FilledButton.icon(
                    onPressed: !_busy && _backend.isReady
                        ? () => unawaited(_compile())
                        : null,
                    icon: const Icon(Icons.build),
                    label: const UiText('Compile & load'),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            if (fill) Expanded(child: editor) else editor,
            const SizedBox(height: 12),
            if (_message != null || _error != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: fill ? 84 : 130),
                child: SingleChildScrollView(
                  primary: false,
                  child: SelectableText(
                    _error ?? tr(context, _message!),
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _error == null ? null : theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlCard(ThemeData theme) {
    final ready = _backend.isReady && !_busy;
    final canRunLoaded =
        ready &&
        _snapshot.loaded &&
        _snapshot.status != 'running' &&
        (_exercise == null || _exercise == _snapshot.exerciseId);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Simulation control',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: canRunLoaded
                      ? () => unawaited(_control('run'))
                      : null,
                  icon: const Icon(Icons.play_arrow),
                  label: const UiText('Run'),
                ),
                OutlinedButton.icon(
                  onPressed: ready ? () => unawaited(_control('pause')) : null,
                  icon: const Icon(Icons.pause),
                  label: const UiText('Pause'),
                ),
                OutlinedButton.icon(
                  onPressed: ready ? () => unawaited(_control('reset')) : null,
                  icon: const Icon(Icons.restart_alt),
                  label: const UiText('Reset'),
                ),
              ],
            ),
            OutputLights(_snapshot),
            const SizedBox(height: 12),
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
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: UiText(
        '$label: $value',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
