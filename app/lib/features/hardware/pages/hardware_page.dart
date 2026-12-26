import 'package:flutter_application_embeddedsystems/app/language.dart';

import 'bus_monitor.dart';

import 'dart:io';

import 'bench.dart';
import 'baud_panel.dart';
import 'board_scene.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/backend/backend_api.dart';
import '../../../core/backend/backend_controller.dart';

class HardwarePage extends StatefulWidget {
  const HardwarePage({super.key});

  @override
  State<HardwarePage> createState() => _HardwarePageState();
}

class _HardwarePageState extends State<HardwarePage> {
  static const String _mappingAsset =
      'assets/hardware/mbed_lpc1768/board_mapping.json';

  Map<String, String> _dipMapping = const {};

  int? _selectedDipPin;

  final TextEditingController _uartText = TextEditingController();

  final Map<int, List<String>> _serialLines = {};
  int _serialPort = 1;
  bool _serialPortInitialized = false;
  List<String> get _uartLines =>
      _serialLines.putIfAbsent(_serialPort, () => []);

  bool _busy = false;

  String? _operationError;

  @override
  void initState() {
    super.initState();

    unawaited(_loadMapping());
  }

  String? _serialExercise;
  void _syncSerialPort() {
    if (_serialPortInitialized && _serialExercise == _snapshot.exerciseId) {
      return;
    }
    _serialExercise = _snapshot.exerciseId;
    _serialPortInitialized = true;
    final lab = _snapshot.raw['lab'] as Map?;
    final bluetooth = (lab?['bluetoothPorts'] as Map?)?.values.whereType<int>();
    final esp = (lab?['espPorts'] as Map?)?.values.whereType<int>();
    _serialPort = switch (_snapshot.exerciseId) {
      'uart0' => 0,
      'bluetooth' || 'wifi' => 3,
      _ => bluetooth?.firstOrNull ?? esp?.firstOrNull ?? 1,
    };
  }

  Future<void> _loadMapping() async {
    try {
      final text = await rootBundle.loadString(_mappingAsset);
      final decoded = const JsonDecoder().convert(text) as Map<String, dynamic>;

      if (!mounted) {
        return;
      }

      setState(() {
        _dipMapping = decoded['dip_gpio_mapping'] is Map<String, dynamic>
            ? (decoded['dip_gpio_mapping'] as Map<String, dynamic>).map(
                (key, value) => MapEntry(key, value.toString()),
              )
            : const <String, String>{};
      });
    } catch (_) {}
  }

  BackendController get _backend => AppDependenciesScope.of(context).backend;

  BoardSnapshot get _snapshot => _backend.board;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) {
      return;
    }

    setState(() {
      _busy = true;
      _operationError = null;
    });

    try {
      await action();
    } on ApiException catch (error) {
      setState(() {
        _operationError = error.message;
      });
    } catch (error) {
      setState(() {
        _operationError = '$error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _boardQueue = Future<void>.value();

  void _patchBoard(Map<String, dynamic> operation) {
    final backend = _backend;
    _boardQueue = _boardQueue.then((_) async {
      if (!mounted || !backend.isReady) return;
      try {
        await backend.patchLab(operation);
        if (mounted && _operationError != null) {
          setState(() => _operationError = null);
        }
      } catch (error) {
        if (mounted) setState(() => _operationError = error.toString());
      }
    });
  }

  Future<void> _sendUart() async {
    final text = _uartText.text;

    if (text.isEmpty) {
      return;
    }

    await _run(() async {
      final result = await _backend.uartReceive(text, port: _serialPort);

      final accepted = result['accepted'] is int
          ? result['accepted'] as int
          : 0;
      final dropped = result['dropped'] is int ? result['dropped'] as int : 0;

      setState(() {
        _uartLines.add(
          '→MCU  $text${dropped == 0 ? '' : '  (FIFO full: sent '
                    '$accepted, dropped $dropped)'}',
        );
        _uartText.clear();
      });
    });
  }

  Future<void> _drainUart() async {
    await _run(() async {
      final result = await _backend.uartDrainTransmit(port: _serialPort);

      final bytes = result['bytes'];

      final text = bytes is List && bytes.isNotEmpty
          ? utf8.decode(bytes.cast<int>(), allowMalformed: true)
          : '';

      setState(() {
        _uartLines.add('MCU→  ${text.isEmpty ? '<no data>' : text}');
      });
    });
  }

  String tab = 'Board';
  String? fileMessage;
  Directory get folder => Directory(
    '${Platform.environment["LOCALAPPDATA"] ?? Directory.current.path}/LPC1768/Circuits',
  );
  Future<void> save() async {
    final lab = _snapshot.raw['lab'] as Map;
    final config = {
      'version': 1,
      'spiModes': (_snapshot.raw['buses'] as Map?)?['spiModes'] ?? {},
      for (final k in ['parts', 'wires', 'switches', 'key', 'pot', 'controls'])
        k: lab[k],
      'inputs': _snapshot.raw['inputs'],
      'generator': lab['tools']['generator'],
      'esp': _snapshot.uart1?['espEnabled'] == true,
    };
    await folder.create(recursive: true);
    final name =
        'Circuit-${DateTime.now().toIso8601String().replaceAll(":", "-")}.json';
    final f = File('${folder.path}/$name');
    await f.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config),
      flush: true,
    );
    if (mounted) setState(() => fileMessage = 'Saved $name');
  }

  Future<void> load() async {
    final files = await folder.exists()
        ? await folder
              .list(followLinks: false)
              .where((f) => f is File && f.path.endsWith('.json'))
              .toList()
        : <FileSystemEntity>[];
    files.sort((a, b) => b.path.compareTo(a.path));
    if (!mounted) return;
    final choice = await showDialog<FileSystemEntity>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const UiText('Load circuit'),
        content: SizedBox(
          width: 500,
          height: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(textDirection: TextDirection.ltr, folder.path),
              const UiText(
                'Replaces the current wiring and inputs. Firmware stays loaded.',
              ),
              Expanded(
                child: files.isEmpty
                    ? const Center(child: UiText('No saved circuits'))
                    : ListView(
                        children: [
                          for (final f in files)
                            ListTile(
                              leading: const Icon(Icons.memory),
                              title: UiText(f.uri.pathSegments.last),
                              onTap: () => Navigator.pop(ctx, f),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const UiText('Cancel'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    final file = File(choice.path);
    if (await file.length() > 65536)
      throw const FormatException('Circuit too large.');
    await _backend.patchLab({
      'op': 'restore',
      'config': jsonDecode(await file.readAsString()),
    });
    if (mounted)
      setState(() {
        fileMessage = 'Loaded ${choice.uri.pathSegments.last}';
        _selectedDipPin = null;
        tab = 'Board';
      });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: _backend,
      builder: (context, _) {
        _syncSerialPort();
        final lab = _snapshot.raw['lab'] as Map? ?? {};
        final ready = _backend.isReady && !_busy && !_snapshot.isEmpty;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _toolbar(ready),
              if (fileMessage != null) UiText(fileMessage!, maxLines: 1),
              if (_operationError != null)
                UiText(
                  _operationError!,
                  maxLines: 2,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              Expanded(
                child: tab == 'Board'
                    ? _buildScene()
                    : SingleChildScrollView(
                        key: PageStorageKey(tab),
                        padding: const EdgeInsets.only(top: 6, bottom: 12),
                        child: switch (tab) {
                          'Buses' => RepaintBoundary(
                            key: const ValueKey('bus-monitor'),
                            child: BusMonitor(
                              _snapshot.raw['buses'] as Map? ?? {},
                              (op) => _run(() async {
                                await _backend.patchLab(op);
                              }),
                              ethernet: _snapshot.raw['ethernet'] as Map? ?? {},
                              canPing: ready && _snapshot.status == 'running',
                            ),
                          ),
                          'Instruments' => RepaintBoundary(
                            key: const ValueKey('instruments'),
                            child: Bench(
                              lab,
                              (op) => _run(() async {
                                await _backend.patchLab(op);
                              }),
                              key: ValueKey(_activeInstrument),
                              initialTool: _activeInstrument?.$1,
                              initialPart: _activeInstrument?.$2,
                            ),
                          ),
                          'GPIO' => Column(
                            children: [
                              _buildLedCard(theme),
                              _buildDipCard(theme),
                            ],
                          ),
                          'Serial' => _buildUartCard(theme),
                          'Baud' => BaudPanel(_snapshot.uart1),
                          _ => Column(
                            children: [
                              _buildHeader(theme),
                              _buildSimulationCard(theme),
                              ExpansionTile(
                                title: const UiText('Model limits'),
                                children: [_buildUnsupportedCard(theme)],
                              ),
                            ],
                          ),
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  (String, String)? _activeInstrument;

  Future<void> _connectInstrument() async {
    const tools = {
      'SCOPE': 'Scope',
      'LA': 'Logic analyzer',
      'DMM': 'Meter',
      'GEN': 'Generator',
      'SERVO': 'PWM & servo',
    };
    var kind = 'SCOPE';
    var pin = '';
    final choice = await showDialog<(String, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const UiText('Connect lab instrument'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<String>(
                  isExpanded: true,
                  value: kind,
                  items: [
                    for (final tool in tools.entries)
                      DropdownMenuItem(
                        value: tool.key,
                        child: UiText(tool.value),
                      ),
                  ],
                  onChanged: (value) => update(() => kind = value!),
                ),
                DropdownButton<String>(
                  isExpanded: true,
                  value: pin,
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: UiText('Automatic pin selection'),
                    ),
                    for (final entry in _dipMapping.entries)
                      DropdownMenuItem(
                        value: 'P${entry.key}',
                        child: Text(
                          'P${entry.key} · ${entry.value}',
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                    for (final led in _snapshot.leds)
                      if (led.raw['gpio'] case final String gpio)
                        DropdownMenuItem(
                          value: gpio,
                          child: Text(
                            '${led.id} · $gpio',
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                  ],
                  onChanged: (value) => update(() => pin = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, (kind, pin)),
              child: const UiText('Connect and monitor'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    await _run(() async {
      final result = await _backend.patchLab({
        'op': 'connectInstrument',
        'kind': choice.$1,
        if (choice.$2.isNotEmpty) 'pin': choice.$2,
      });
      if (!mounted) return;
      setState(() {
        _activeInstrument = (
          tools[choice.$1]!,
          result['connectedInstrument'] as String,
        );
        tab = 'Instruments';
        fileMessage = null;
      });
    });
  }

  Widget _toolbar(bool ready) {
    const tabs = [
      'Board',
      'Instruments',
      'Buses',
      'GPIO',
      'Serial',
      'Baud',
      'Status',
    ];
    void select(String value) => setState(() {
      tab = value;
      fileMessage = null;
    });
    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow =
            bounds.maxWidth < 830 * MediaQuery.textScalerOf(context).scale(1);
        return Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (narrow)
              DropdownButton<String>(
                value: tab,
                items: [
                  for (final name in tabs)
                    DropdownMenuItem(value: name, child: UiText(name)),
                ],
                onChanged: (value) => select(value!),
              )
            else
              for (final name in tabs)
                ChoiceChip(
                  showCheckmark: false,
                  label: UiText(name),
                  selected: tab == name,
                  onSelected: (_) => select(name),
                ),
            if (tab == 'Board' || tab == 'Instruments')
              FilledButton.tonalIcon(
                onPressed: _backend.isReady && !_busy
                    ? _connectInstrument
                    : null,
                icon: const Icon(Icons.cable),
                label: const UiText('Connect lab instrument'),
              ),
            if (tab == 'Board') ...[
              if (narrow)
                IconButton(
                  tooltip: tr(context, 'Save circuit'),
                  onPressed: ready ? () => _run(save) : null,
                  icon: const Icon(Icons.save_outlined),
                )
              else
                TextButton(
                  onPressed: ready ? () => _run(save) : null,
                  child: const UiText('Save circuit'),
                ),
              if (narrow)
                IconButton(
                  tooltip: tr(context, 'Load circuit'),
                  onPressed: ready ? () => _run(load) : null,
                  icon: const Icon(Icons.folder_open),
                )
              else
                TextButton(
                  onPressed: ready ? () => _run(load) : null,
                  child: const UiText('Load circuit'),
                ),
            ],
            if (tab != 'Status') ...[
              TextButton(
                onPressed: ready
                    ? () => _control(
                        _snapshot.status == 'running' ? 'pause' : 'run',
                      )
                    : null,
                child: UiText(_snapshot.status == 'running' ? 'Pause' : 'Run'),
              ),
              IconButton(
                tooltip: tr(context, 'Reset'),
                onPressed: ready ? () => _control('reset') : null,
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildHeader(ThemeData theme) {
    final name =
        _backend.boardName ?? _snapshot.boardName ?? 'mbed NXP LPC1768';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiText(
          'Hardware',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        UiText(
          '$name OM11043 — backend-driven visualization',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildScene() {
    final dip = _selectedDipPin;
    final name = _dipMapping['$dip'];
    final a = name?.substring(1).split('.');
    final pin = a == null
        ? null
        : BoardSnapshot.pinState(
            _snapshot.gpioPorts,
            int.parse(a.first),
            int.parse(a.last),
          );
    return Column(
      children: [
        Expanded(
          child: BoardView(
            _snapshot,
            _dipMapping,
            dip,
            (n) => setState(() => _selectedDipPin = n),
            _patchBoard,
            key: ValueKey(_snapshot.exerciseId),
            backend: _backend,
          ),
        ),
        if (dip != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              UiText(
                'DIP $dip   ${name ?? "Unmapped"}   ${pin == null
                    ? ""
                    : pin.output
                    ? "OUT"
                    : "IN"}   ${pin?.value ?? ""}   ',
              ),
              if (pin != null && !pin.output)
                for (final level in [0, 1, null])
                  TextButton(
                    onPressed: _busy || !_backend.isReady
                        ? null
                        : () => _run(() async {
                            await _backend.drive(dip, level);
                          }),
                    child: UiText(level == null ? 'Release' : 'Drive $level'),
                  ),
            ],
          ),
      ],
    );
  }

  Widget _buildLedCard(ThemeData theme) {
    final leds = _snapshot.leds;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Onboard LEDs (backend state)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            if (leds.isEmpty)
              UiText(
                _backend.isReady
                    ? 'No LED state available in the backend snapshot.'
                    : 'Backend not connected — no LED state is shown.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 28,
                runSpacing: 20,
                children: [for (final led in leds) _LedIndicator(led: led)],
              ),
            const SizedBox(height: 12),
            UiText(
              'LED active polarity is not verified for this board, so the '
              'indicators show the simulated GPIO output level (0/1/unknown), '
              'not a confirmed physical illumination state.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDipCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'DIP pinout (verified mappings only)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            UiText(
              'DIP pins 1–4 and 31–40 are unverified in the hardware '
              'mapping; they are shown without GPIO names. Selecting a '
              'verified pin inspects its state — it does not change the '
              'hardware.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _DipColumn(
                    pins: List.generate(20, (index) => index + 1),
                    mapping: _dipMapping,
                    selectedPin: _selectedDipPin,
                    onSelect: (pin) => setState(() => _selectedDipPin = pin),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: _DipColumn(
                    pins: List.generate(20, (index) => index + 21),
                    mapping: _dipMapping,
                    selectedPin: _selectedDipPin,
                    onSelect: (pin) => setState(() => _selectedDipPin = pin),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _PinDetails(
              dipPin: _selectedDipPin,
              gpio: _dipMapping['${_selectedDipPin ?? ''}'],
              snapshot: _snapshot,
              backendReady: _backend.isReady,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUartCard(ThemeData theme) {
    final uart =
        (_snapshot.raw['uarts'] as Map?)?['$_serialPort'] as Map? ??
        (_serialPort == 1 ? _snapshot.uart1 : null);
    final baud = uart?['baud'] as num?;
    final lab = _snapshot.raw['lab'] as Map?;
    final bluetooth =
        (lab?['bluetoothPorts'] as Map?)?.containsValue(_serialPort) ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 14,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<int>(
                  value: _serialPort,
                  items: [
                    for (final port in [0, 1, 2, 3])
                      DropdownMenuItem(value: port, child: Text('UART$port')),
                  ],
                  onChanged: _busy
                      ? null
                      : (port) => setState(() => _serialPort = port!),
                ),
                if (uart?['powered'] == true && baud != null)
                  Text(
                    '${baud.toStringAsFixed(2)} baud',
                    textDirection: TextDirection.ltr,
                  ),
                if (_serialPort == 3 &&
                    !bluetooth &&
                    uart?['espDevice'] == null)
                  FilterChip(
                    label: const UiText('Direct ESP8266 adapter'),
                    selected: uart?['espEnabled'] == true,
                    onSelected: _backend.isReady && !_busy
                        ? (enabled) => unawaited(
                            _run(() async {
                              await _backend.connectEsp(enabled, port: 3);
                            }),
                          )
                        : null,
                  ),
              ],
            ),
            if (bluetooth) const UiText('Bluetooth'),
            if (uart?['espEnabled'] == true) ...[
              UiText(
                uart?['espDevice'] == null
                    ? 'ESP8266 · Virtual network'
                    : "${uart?['espDevice']} · UART$_serialPort",
              ),
              const UiText(
                'LAB access point · echo.lab TCP port 7 · offline AT emulation',
              ),
              UiText(
                "Wi-Fi ${uart?['joined'] == true ? 'LAB' : 'offline'}   TCP ${uart?['link'] == true ? 'connected' : 'closed'}",
              ),
            ],
            Text(
              const [
                'TX P0.2 / RX P0.3',
                'TX P0.15 (DIP 13) / RX P0.16 (DIP 14)',
                'TX P0.10 / RX P0.11',
                'TX P0.0 (DIP 9) / RX P0.1 (DIP 10)',
              ][_serialPort],
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StateChip(
                  label: 'Backend',
                  value: _backend.isReady ? 'ready' : 'disconnected',
                ),
                _StateChip(
                  label: 'FIFO size',
                  value: uart == null
                      ? 'unavailable'
                      : '${uart['fifoSize'] ?? '?'}',
                ),
                _StateChip(
                  label: 'RX waiting',
                  value: uart == null
                      ? 'unavailable'
                      : '${uart['rxCount'] ?? '?'}',
                ),
                _StateChip(
                  label: 'TX buffered',
                  value: uart == null
                      ? 'unavailable'
                      : '${uart['txCount'] ?? '?'}',
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              textDirection: TextDirection.ltr,
              controller: _uartText,
              enabled: _backend.isReady && !_busy,
              decoration: InputDecoration(
                labelText: tr(context, 'Serial data to the MCU RX FIFO'),
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => unawaited(_sendUart()),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: _backend.isReady && !_busy
                      ? () => unawaited(_sendUart())
                      : null,
                  child: const UiText('Send'),
                ),
                OutlinedButton(
                  onPressed: _backend.isReady && !_busy
                      ? () => unawaited(_drainUart())
                      : null,
                  child: const UiText('Read firmware TX'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 100, maxHeight: 230),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: _uartLines.isEmpty
                  ? UiText(
                      'No serial traffic yet.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      primary: false,
                      reverse: true,
                      itemCount: _uartLines.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          textDirection: TextDirection.ltr,
                          _uartLines[_uartLines.length - 1 - index],
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
            ),
            if (_operationError != null) ...[
              const SizedBox(height: 12),
              UiText(
                'UART error: $_operationError',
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

  Widget _buildSimulationCard(ThemeData theme) {
    final ready = _backend.isReady;
    final board = _snapshot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Simulation',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: ready && !_busy
                      ? () => unawaited(_control('run'))
                      : null,
                  icon: const Icon(Icons.play_arrow),
                  label: const UiText('Run'),
                ),
                OutlinedButton.icon(
                  onPressed: ready && !_busy
                      ? () => unawaited(_control('pause'))
                      : null,
                  icon: const Icon(Icons.pause),
                  label: const UiText('Pause'),
                ),
                OutlinedButton.icon(
                  onPressed: ready && !_busy
                      ? () => unawaited(_control('reset'))
                      : null,
                  icon: const Icon(Icons.restart_alt),
                  label: const UiText('Reset'),
                ),
                _StateChip(label: 'Status', value: board.status),
                _StateChip(
                  label: 'Firmware',
                  value: board.loaded
                      ? (board.firmwareName ?? 'loaded')
                      : 'none loaded',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                UiText('PC: ${board.programCounter ?? 'unavailable'}'),
                UiText('Ticks: ${board.isEmpty ? 'unavailable' : board.ticks}'),
                UiText(
                  'Elapsed: '
                  '${board.isEmpty ? 'unavailable' : board.elapsedSeconds.toStringAsFixed(3)} s',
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
            if (_operationError != null) ...[
              const SizedBox(height: 8),
              UiText(
                'Operation error: $_operationError',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            UiText(
              'Firmware is compiled or uploaded on the Simulator page; '
              'the backend is the source of truth for all state shown here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _control(String action) async {
    await _run(() => _backend.control(action));
  }

  Widget _buildUnsupportedCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Not implemented for OM11043',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            UiText(
              'Ethernet runs on an isolated virtual link. Wi-Fi and Bluetooth '
              'exercises use the virtual UART interfaces.',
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

class _LedIndicator extends StatelessWidget {
  const _LedIndicator({required this.led});

  final BoardLed led;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final output = led.output;
    final lit = led.on ?? (output == 1);

    final label = output == 1
        ? 'GPIO output: 1'
        : output == 0
        ? 'GPIO output: 0'
        : 'GPIO output: unknown';

    final id = led.id ?? 'LED';

    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: lit
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: output == null ? 0.4 : 1,
                  ),
            border: output == null
                ? Border.all(color: theme.colorScheme.outlineVariant)
                : null,
            boxShadow: lit
                ? [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: output == null
              ? Icon(
                  Icons.help_outline,
                  size: 22,
                  color: theme.colorScheme.onSurfaceVariant,
                )
              : null,
        ),
        const SizedBox(height: 8),
        UiText(
          '$id · ${led.gpio ?? '?'}',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        UiText(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: output == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}

class _DipColumn extends StatelessWidget {
  const _DipColumn({
    required this.pins,
    required this.mapping,
    required this.selectedPin,
    required this.onSelect,
  });

  final List<int> pins;

  final Map<String, String> mapping;

  final int? selectedPin;

  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        for (final pin in pins)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: mapping.containsKey('$pin') ? () => onSelect(pin) : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: selectedPin == pin
                      ? theme.colorScheme.primary.withValues(alpha: 0.18)
                      : mapping.containsKey('$pin')
                      ? theme.colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.35,
                        )
                      : Colors.transparent,
                  border: Border.all(
                    color: selectedPin == pin
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: UiText(
                        '$pin',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: UiText(
                        mapping['$pin'] ?? 'unverified',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: mapping.containsKey('$pin')
                              ? null
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (pin == 13) _PinTag(theme: theme, label: 'UART1 TX'),
                    if (pin == 14) _PinTag(theme: theme, label: 'UART1 RX'),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PinTag extends StatelessWidget {
  const _PinTag({required this.theme, required this.label});

  final ThemeData theme;

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: theme.colorScheme.primary.withValues(alpha: 0.14),
      ),
      child: UiText(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PinDetails extends StatelessWidget {
  const _PinDetails({
    required this.dipPin,
    required this.gpio,
    required this.snapshot,
    required this.backendReady,
  });

  final int? dipPin;

  final String? gpio;

  final BoardSnapshot snapshot;

  final bool backendReady;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (dipPin == null) {
      return UiText(
        'Select a verified DIP pin to inspect its state.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    final gpioName = gpio ?? 'unverified';

    String direction = 'unavailable';
    String latch = 'unavailable';
    String value = 'unavailable';

    final name = gpio ?? '';

    if (name.startsWith('P') && name.contains('.')) {
      final port = int.tryParse(name.substring(1, name.indexOf('.')));
      final pin = int.tryParse(name.substring(name.indexOf('.') + 1));

      if (port != null && pin != null) {
        final state = BoardSnapshot.pinState(snapshot.gpioPorts, port, pin);

        if (state != null) {
          direction = state.output ? 'output' : 'input';
          latch = state.level ? '1' : '0';
          value = '${state.value}';
        }
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            'DIP pin $dipPin — $gpioName',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          UiText('Direction: $direction'),
          UiText('Output latch: $latch'),
          UiText('Sampled pin value: $value'),
          const SizedBox(height: 6),
          UiText(
            backendReady && direction == 'unavailable'
                ? 'State unavailable in the current backend snapshot.'
                : 'Inspection only: this panel reports backend state and the '
                      'verified hardware mapping; it does not alter hardware.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.label, required this.value});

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
