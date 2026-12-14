
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_dependencies.dart';
import '../../../core/backend/backend_api.dart';
import '../../../core/backend/backend_controller.dart';

/// Hardware visualization for the mbed NXP LPC1768 OM11043 board.
///
/// Everything on this page is driven by the backend snapshot; the Flutter
/// side keeps no independent hardware state. The onboard LED active
/// polarity is not verified, so GPIO output levels are shown as levels,
/// never as confirmed physical ON/OFF illumination.
class HardwarePage extends StatefulWidget {
  const HardwarePage({super.key});

  @override
  State<HardwarePage> createState() => _HardwarePageState();
}

class _HardwarePageState extends State<HardwarePage> {
  static const String _mappingAsset =
      'assets/hardware/mbed_lpc1768/board_mapping.json';

  static const String _boardImage =
      'assets/hardware/mbed_lpc1768/board_product_shot.png';

  Map<String, String> _dipMapping = const {};

  int? _selectedDipPin;

  final TextEditingController _uartText = TextEditingController();

  final List<String> _uartLines = [];

  bool _busy = false;

  String? _operationError;

  @override
  void initState() {
    super.initState();

    unawaited(_loadMapping());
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
            ? (decoded['dip_gpio_mapping'] as Map<String, dynamic>)
                .map((key, value) => MapEntry(key, value.toString()))
            : const <String, String>{};
      });
    } catch (_) {
      // The pinout panel simply shows unverified pins when the asset
      // cannot be read; no invented mappings are shown either way.
    }
  }

  BackendController get _backend =>
      AppDependenciesScope.of(context).backend;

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

  Future<void> _sendUart() async {
    final text = _uartText.text;

    if (text.isEmpty) {
      return;
    }

    await _run(() async {
      final result = await _backend.uartReceive(text);

      final accepted = result['accepted'] is int
          ? result['accepted'] as int
          : 0;
      final dropped = result['dropped'] is int
          ? result['dropped'] as int
          : 0;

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
      final result = await _backend.uartDrainTransmit();

      final bytes = result['bytes'];

      final text = bytes is List && bytes.isNotEmpty
          ? utf8.decode(bytes.cast<int>(), allowMalformed: true)
          : '';

      setState(() {
        _uartLines.add('MCU→  ${text.isEmpty ? '<no data>' : text}');
      });
    });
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
              _buildHeader(theme),
              const SizedBox(height: 24),
              _buildBoardImageCard(theme),
              const SizedBox(height: 20),
              _buildLedCard(theme),
              const SizedBox(height: 20),
              _buildDipCard(theme),
              const SizedBox(height: 20),
              _buildUartCard(theme),
              const SizedBox(height: 20),
              _buildSimulationCard(theme),
              const SizedBox(height: 20),
              _buildUnsupportedCard(theme),
            ],
          ),
        );
      },
    );
  }

  // -----------------------------------------------------------------
  // Header
  // -----------------------------------------------------------------

  Widget _buildHeader(ThemeData theme) {
    final name =
        _backend.boardName ?? _snapshot.boardName ?? 'mbed NXP LPC1768';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Hardware',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$name OM11043 — backend-driven visualization',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // -----------------------------------------------------------------
  // Board photograph
  // -----------------------------------------------------------------

  Widget _buildBoardImageCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.developer_board,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'mbed NXP LPC1768 (OM11043)',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 720 / 405,
                child: Image.asset(
                  _boardImage,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Product photograph (angled view). LED and pin overlays are '
              'intentionally not drawn on this image: no calibrated '
              'coordinates exist for this photograph, and guessed positions '
              'would mislead. The verified DIP pinout is in the panel below.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -----------------------------------------------------------------
  // Onboard LEDs
  // -----------------------------------------------------------------

  Widget _buildLedCard(ThemeData theme) {
    final leds = _snapshot.leds;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Onboard LEDs (backend state)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            if (leds.isEmpty)
              Text(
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
                children: [
                  for (final led in leds) _LedIndicator(led: led),
                ],
              ),
            const SizedBox(height: 12),
            Text(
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

  // -----------------------------------------------------------------
  // DIP pinout
  // -----------------------------------------------------------------

  Widget _buildDipCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'DIP pinout (verified mappings only)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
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

  // -----------------------------------------------------------------
  // UART1 / ESP8266 serial bridge
  // -----------------------------------------------------------------

  Widget _buildUartCard(ThemeData theme) {
    final uart1 = _snapshot.uart1;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'UART1 serial bridge (ESP8266 assignment)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'UART1 TX P0.15 (DIP 13) → ESP8266 RX · UART1 RX P0.16 '
              '(DIP 14) ← ESP8266 TX · common ground. This is a byte-level '
              'serial bridge only; no Wi-Fi, AT-command or network '
              'simulation is implemented.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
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
                  value: uart1 == null
                      ? 'unavailable'
                      : '${uart1['fifoSize'] ?? '?'}',
                ),
                _StateChip(
                  label: 'RX waiting',
                  value: uart1 == null
                      ? 'unavailable'
                      : '${uart1['rxCount'] ?? '?'}',
                ),
                _StateChip(
                  label: 'TX buffered',
                  value: uart1 == null
                      ? 'unavailable'
                      : '${uart1['txCount'] ?? '?'}',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _uartText,
                    enabled: _backend.isReady && !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Serial data to the MCU RX FIFO',
                      hintText: 'For example: AT',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => unawaited(_sendUart()),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: FilledButton(
                    onPressed: _backend.isReady && !_busy
                        ? () => unawaited(_sendUart())
                        : null,
                    child: const Text('Send'),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton(
                    onPressed: _backend.isReady && !_busy
                        ? () => unawaited(_drainUart())
                        : null,
                    child: const Text('Read firmware TX'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 120),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: _uartLines.isEmpty
                  ? Text(
                      'No UART1 traffic yet. Data sent here goes to the '
                      'firmware RX FIFO; firmware output appears via the '
                      'TX drain.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _uartLines.length,
                      itemBuilder: (context, index) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          _uartLines[index],
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
            ),
            if (_operationError != null) ...[
              const SizedBox(height: 12),
              Text(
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

  // -----------------------------------------------------------------
  // Simulation controls
  // -----------------------------------------------------------------

  Widget _buildSimulationCard(ThemeData theme) {
    final ready = _backend.isReady;
    final board = _snapshot;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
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
                  label: const Text('Run'),
                ),
                OutlinedButton.icon(
                  onPressed: ready && !_busy
                      ? () => unawaited(_control('pause'))
                      : null,
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                ),
                OutlinedButton.icon(
                  onPressed: ready && !_busy
                      ? () => unawaited(_control('reset'))
                      : null,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset'),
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
                Text('PC: ${board.programCounter ?? 'unavailable'}'),
                Text('Ticks: ${board.isEmpty ? 'unavailable' : board.ticks}'),
                Text(
                  'Elapsed: '
                  '${board.isEmpty ? 'unavailable' : board.elapsedSeconds.toStringAsFixed(3)} s',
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
            if (_operationError != null) ...[
              const SizedBox(height: 8),
              Text(
                'Operation error: $_operationError',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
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

  // -----------------------------------------------------------------
  // Unsupported peripherals
  // -----------------------------------------------------------------

  Widget _buildUnsupportedCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Not implemented for OM11043',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'ADC input, PWM output, external circuit connection, Ethernet '
              'network, Wi-Fi and Bluetooth simulation are not implemented '
              'and are not shown as working hardware. The ALS trainer\'s '
              'LCD, seven-segment display, jumpers, potentiometer and '
              'switches do not exist on this board and are never displayed.',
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

// ===================================================================
// Small widgets
// ===================================================================

class _LedIndicator extends StatelessWidget {
  const _LedIndicator({required this.led});

  final BoardLed led;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final output = led.output;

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
            color: output == 1
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: output == null ? 0.4 : 1,
                  ),
            border: output == null
                ? Border.all(color: theme.colorScheme.outlineVariant)
                : null,
            boxShadow: output == 1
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
        Text(
          '$id · ${led.gpio ?? '?'}',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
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
              onTap:
                  mapping.containsKey('$pin') ? () => onSelect(pin) : null,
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
                          ? theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.35)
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
                      child: Text(
                        '$pin',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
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
      child: Text(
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
      return Text(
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
        final state =
            BoardSnapshot.pinState(snapshot.gpioPorts, port, pin);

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
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.4,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DIP pin $dipPin — $gpioName',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text('Direction: $direction'),
          Text('Output latch: $latch'),
          Text('Sampled pin value: $value'),
          const SizedBox(height: 6),
          Text(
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
