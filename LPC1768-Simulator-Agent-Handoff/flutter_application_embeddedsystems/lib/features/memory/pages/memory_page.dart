import 'package:flutter/material.dart';

class MemoryPage extends StatelessWidget {
  const MemoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact =
            constraints.maxWidth < 950 ||
            constraints.maxHeight < 700;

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
              compact: true,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            28,
            22,
            28,
            20,
          ),
          child: _buildDesktopContent(context),
        );
      },
    );
  }

  // ==========================================================
  // DESKTOP CONTENT
  // ==========================================================

  Widget _buildDesktopContent(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // HEADER
        Text(
          'Memory',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          'LPC1768 memory overview and inspection',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 16),

        // ======================================================
        // FLASH / SRAM
        // ======================================================

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _MemoryInfoCard(
                title: 'Flash',
                address: '0x00000000',
                size: '512 KB',
                icon: Icons.memory_outlined,
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: _MemoryInfoCard(
                title: 'SRAM',
                address: '0x10000000',
                size: '32 KB',
                icon: Icons.storage_outlined,
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // ======================================================
        // MEMORY REGIONS
        // ======================================================

        _buildMemoryRegionsCard(
          context,
          compact: false,
        ),

        const SizedBox(height: 14),

        // ======================================================
        // MEMORY VIEWER
        // ======================================================

        _buildMemoryViewerCard(context),
      ],
    );
  }

  // ==========================================================
  // COMPACT CONTENT
  // ==========================================================

  Widget _buildContent(
    BuildContext context, {
    required bool compact,
  }) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // HEADER
        Text(
          'Memory',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          'LPC1768 memory overview and inspection',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 20),

        // ======================================================
        // FLASH / SRAM
        // ======================================================

        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 700) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _MemoryInfoCard(
                      title: 'Flash',
                      address: '0x00000000',
                      size: '512 KB',
                      icon: Icons.memory_outlined,
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: _MemoryInfoCard(
                      title: 'SRAM',
                      address: '0x10000000',
                      size: '32 KB',
                      icon: Icons.storage_outlined,
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: [
                _MemoryInfoCard(
                  title: 'Flash',
                  address: '0x00000000',
                  size: '512 KB',
                  icon: Icons.memory_outlined,
                ),

                const SizedBox(height: 12),

                _MemoryInfoCard(
                  title: 'SRAM',
                  address: '0x10000000',
                  size: '32 KB',
                  icon: Icons.storage_outlined,
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 16),

        // ======================================================
        // MEMORY REGIONS
        // ======================================================

        _buildMemoryRegionsCard(
          context,
          compact: true,
        ),

        const SizedBox(height: 16),

        // ======================================================
        // MEMORY VIEWER
        // ======================================================

        _buildMemoryViewerCard(context),
      ],
    );
  }

  // ==========================================================
  // MEMORY REGIONS CARD
  // ==========================================================

  Widget _buildMemoryRegionsCard(
    BuildContext context, {
    required bool compact,
  }) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Memory Regions',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 14),

            // Desktop/table layout
            if (!compact) ...[
              _buildMemoryRegionHeader(context),

              const SizedBox(height: 7),

              _MemoryRegionRow(
                name: 'Flash',
                startAddress: '0x00000000',
                endAddress: '0x0007FFFF',
                size: '512 KB',
                compact: false,
              ),

              _MemoryRegionRow(
                name: 'SRAM',
                startAddress: '0x10000000',
                endAddress: '0x10007FFF',
                size: '32 KB',
                compact: false,
              ),

              _MemoryRegionRow(
                name: 'Peripheral',
                startAddress: '0x20000000',
                endAddress: '0x2009FFFF',
                size: 'Peripheral Space',
                compact: false,
              ),
            ]

            // Compact layout
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  // اگر عرض هنوز برای جدول مناسب باشد،
                  // همان جدول را نگه می‌داریم.
                  if (constraints.maxWidth >= 650) {
                    return Column(
                      children: [
                        _buildMemoryRegionHeader(context),

                        const SizedBox(height: 7),

                        _MemoryRegionRow(
                          name: 'Flash',
                          startAddress: '0x00000000',
                          endAddress: '0x0007FFFF',
                          size: '512 KB',
                          compact: false,
                        ),

                        _MemoryRegionRow(
                          name: 'SRAM',
                          startAddress: '0x10000000',
                          endAddress: '0x10007FFF',
                          size: '32 KB',
                          compact: false,
                        ),

                        _MemoryRegionRow(
                          name: 'Peripheral',
                          startAddress: '0x20000000',
                          endAddress: '0x2009FFFF',
                          size: 'Peripheral Space',
                          compact: false,
                        ),
                      ],
                    );
                  }

                  // فقط در عرض خیلی کم، ردیف‌ها می‌شکنند.
                  return Column(
                    children: [
                      _MemoryRegionRow(
                        name: 'Flash',
                        startAddress: '0x00000000',
                        endAddress: '0x0007FFFF',
                        size: '512 KB',
                        compact: true,
                      ),

                      _MemoryRegionRow(
                        name: 'SRAM',
                        startAddress: '0x10000000',
                        endAddress: '0x10007FFF',
                        size: '32 KB',
                        compact: true,
                      ),

                      _MemoryRegionRow(
                        name: 'Peripheral',
                        startAddress: '0x20000000',
                        endAddress: '0x2009FFFF',
                        size: 'Peripheral Space',
                        compact: true,
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==========================================================
  // MEMORY REGION HEADER
  // ==========================================================

  Widget _buildMemoryRegionHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 4,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'Region',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          Expanded(
            flex: 2,
            child: Text(
              'Start Address',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          Expanded(
            flex: 2,
            child: Text(
              'End Address',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          Expanded(
            child: Text(
              'Size',
              textAlign: TextAlign.end,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // MEMORY VIEWER
  // ==========================================================

  Widget _buildMemoryViewerCard(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Memory Viewer',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              'Memory inspection will be connected to the backend later.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 14),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                children: [
                  _HexRow(
                    address: '0x00000000',
                    data: '00 00 00 00 00 00 00 00',
                  ),
                  _HexRow(
                    address: '0x00000008',
                    data: '00 00 00 00 00 00 00 00',
                  ),
                  _HexRow(
                    address: '0x00000010',
                    data: '00 00 00 00 00 00 00 00',
                  ),
                  _HexRow(
                    address: '0x00000018',
                    data: '00 00 00 00 00 00 00 00',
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
// MEMORY INFO CARD
// ============================================================

class _MemoryInfoCard extends StatelessWidget {
  final String title;
  final String address;
  final String size;
  final IconData icon;

  const _MemoryInfoCard({
    required this.title,
    required this.address,
    required this.size,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: theme.colorScheme.primary,
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    address,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: 1),

                  Text(
                    size,
                    style: theme.textTheme.bodySmall,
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
// MEMORY REGION ROW
// ============================================================

class _MemoryRegionRow extends StatelessWidget {
  final String name;
  final String startAddress;
  final String endAddress;
  final String size;
  final bool compact;

  const _MemoryRegionRow({
    required this.name,
    required this.startAddress,
    required this.endAddress,
    required this.size,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // حالت عادی:
    // Region | Start | End | Size
    if (!compact) {
      return Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.3,
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: theme.colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

            Expanded(
              flex: 2,
              child: Text(
                startAddress,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),

            Expanded(
              flex: 2,
              child: Text(
                endAddress,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),

            Expanded(
              child: Text(
                size,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      );
    }

    // فقط برای عرض خیلی کم
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.3,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant,
        ),
      ),
      child: Wrap(
        spacing: 28,
        runSpacing: 8,
        children: [
          _CompactField(
            label: 'Region',
            value: name,
          ),
          _CompactField(
            label: 'Start',
            value: startAddress,
          ),
          _CompactField(
            label: 'End',
            value: endAddress,
          ),
          _CompactField(
            label: 'Size',
            value: size,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// COMPACT FIELD
// ============================================================

class _CompactField extends StatelessWidget {
  final String label;
  final String value;

  const _CompactField({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily:
                label == 'Start' || label == 'End'
                    ? 'monospace'
                    : null,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// HEX ROW
// ============================================================

class _HexRow extends StatelessWidget {
  final String address;
  final String data;

  const _HexRow({
    required this.address,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 5,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              address,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: theme.colorScheme.primary,
              ),
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Text(
              data,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}