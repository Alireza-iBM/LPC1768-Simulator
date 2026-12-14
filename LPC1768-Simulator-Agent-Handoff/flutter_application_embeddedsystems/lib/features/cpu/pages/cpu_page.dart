import 'package:flutter/material.dart';

class CpuPage extends StatelessWidget {
  const CpuPage({super.key});

  @override
  Widget build(BuildContext context) {
    final registers = {
      'R0': '0x00000000',
      'R1': '0x00000001',
      'R2': '0x00000010',
      'R3': '0x00000000',
      'R4': '0x10000000',
      'R5': '0x00001234',
      'R6': '0x00000000',
      'R7': '0x00000000',
      'R8': '0x00000000',
      'R9': '0x00000000',
      'R10': '0x00000000',
      'R11': '0x00000000',
      'R12': '0x00000000',
      'SP': '0x10008000',
      'LR': '0x000010A8',
      'PC': '0x000012A4',
      'xPSR': '0x61000000',
    };

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact =
                constraints.maxWidth < 1050 ||
                constraints.maxHeight < 720;

            if (isCompact) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  24,
                  22,
                  24,
                  32,
                ),
                child: _buildContent(
                  context,
                  registers,
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(
                28,
                22,
                28,
                24,
              ),
              child: _buildDesktopContent(
                context,
                registers,
              ),
            );
          },
        ),
      ),
    );
  }

  // ==========================================================
  // DESKTOP CONTENT
  // ==========================================================

  Widget _buildDesktopContent(
    BuildContext context,
    Map<String, String> registers,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),

        const SizedBox(height: 18),

        // ======================================================
        // OVERVIEW
        // ======================================================

        SizedBox(
          height: 94,
          child: Row(
            children: [
              Expanded(
                child: _InfoCard(
                  title: 'Architecture',
                  value: 'ARM Cortex-M3',
                  icon: Icons.memory,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _InfoCard(
                  title: 'CPU State',
                  value: 'Stopped',
                  icon: Icons.pause_circle_outline,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _InfoCard(
                  title: 'PC',
                  value: '0x000012A4',
                  icon: Icons.location_on_outlined,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // ======================================================
        // CPU REGISTERS
        // ======================================================

        Expanded(
          child: _buildRegistersCard(
            context,
            registers,
            compact: false,
          ),
        ),

        const SizedBox(height: 14),

        // ======================================================
        // CPU STATUS
        // ======================================================

        SizedBox(
          height: 150,
          child: _buildStatusCard(context),
        ),
      ],
    );
  }

  // ==========================================================
  // COMPACT CONTENT
  // ==========================================================

  Widget _buildContent(
    BuildContext context,
    Map<String, String> registers,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),

        const SizedBox(height: 20),

        // ======================================================
        // OVERVIEW
        // ======================================================

        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 750;

            if (wide) {
              return Row(
                children: [
                  Expanded(
                    child: _InfoCard(
                      title: 'Architecture',
                      value: 'ARM Cortex-M3',
                      icon: Icons.memory,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _InfoCard(
                      title: 'CPU State',
                      value: 'Stopped',
                      icon: Icons.pause_circle_outline,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _InfoCard(
                      title: 'PC',
                      value: '0x000012A4',
                      icon: Icons.location_on_outlined,
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: [
                _InfoCard(
                  title: 'Architecture',
                  value: 'ARM Cortex-M3',
                  icon: Icons.memory,
                ),
                const SizedBox(height: 12),
                _InfoCard(
                  title: 'CPU State',
                  value: 'Stopped',
                  icon: Icons.pause_circle_outline,
                ),
                const SizedBox(height: 12),
                _InfoCard(
                  title: 'PC',
                  value: '0x000012A4',
                  icon: Icons.location_on_outlined,
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 16),

        // ======================================================
        // CPU REGISTERS
        // ======================================================

        _buildRegistersCard(
          context,
          registers,
          compact: true,
        ),

        const SizedBox(height: 16),

        // ======================================================
        // CPU STATUS - BELOW REGISTERS
        // ======================================================

        _buildStatusCard(context),
      ],
    );
  }

  // ==========================================================
  // HEADER
  // ==========================================================

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CPU',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'ARM Cortex-M3 CPU state and register viewer',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(width: 16),

        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.memory_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Text(
                'Cortex-M3',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // REGISTERS CARD
  // ==========================================================

  Widget _buildRegistersCard(
    BuildContext context,
    Map<String, String> registers, {
    required bool compact,
  }) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.memory_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 9),
                Text(
                  'CPU Registers',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            if (compact)
              _buildRegisterGrid(
                context,
                registers,
              )
            else
              Expanded(
                child: _buildRegisterGrid(
                  context,
                  registers,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // REGISTER GRID
  // ==========================================================

  Widget _buildRegisterGrid(
    BuildContext context,
    Map<String, String> registers,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int columns = 4;

        if (constraints.maxWidth < 700) {
          columns = 3;
        }

        if (constraints.maxWidth < 450) {
          columns = 2;
        }

        final itemWidth =
            (constraints.maxWidth -
                    ((columns - 1) * 10)) /
                columns;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: registers.entries.map(
            (entry) {
              return SizedBox(
                width: itemWidth,
                height: 58,
                child: _RegisterTile(
                  name: entry.key,
                  value: entry.value,
                ),
              );
            },
          ).toList(),
        );
      },
    );
  }

  // ==========================================================
  // CPU STATUS CARD
  // ==========================================================

  Widget _buildStatusCard(
    BuildContext context,
  ) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CPU Status',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: _StatusRow(
                    label: 'Execution State',
                    value: 'Stopped',
                  ),
                ),
                Expanded(
                  child: _StatusRow(
                    label: 'Core',
                    value: 'Cortex-M3',
                  ),
                ),
                Expanded(
                  child: _StatusRow(
                    label: 'Program Counter',
                    value: '0x000012A4',
                  ),
                ),
                Expanded(
                  child: _StatusRow(
                    label: 'Stack Pointer',
                    value: '0x10008000',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// INFO CARD
// ============================================================

class _InfoCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _InfoCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                icon,
                size: 21,
                color: theme.colorScheme.primary,
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// REGISTER TILE
// ============================================================

class _RegisterTile extends StatelessWidget {
  final String name;
  final String value;

  const _RegisterTile({
    required this.name,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.35,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(
                alpha: 0.10,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              name,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// STATUS ROW
// ============================================================

class _StatusRow extends StatelessWidget {
  final String label;
  final String value;

  const _StatusRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 6,
        horizontal: 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Text(
            value,
            textAlign: TextAlign.right,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontFamily:
                  value.startsWith('0x') ? 'monospace' : null,
            ),
          ),
        ],
      ),
    );
  }
}