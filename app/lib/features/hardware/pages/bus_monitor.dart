import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:flutter/material.dart';

class BusMonitor extends StatefulWidget {
  final Map data;
  final ValueChanged<Map<String, dynamic>> patch;
  final Map ethernet;
  final bool canPing;
  const BusMonitor(
    this.data,
    this.patch, {
    this.ethernet = const {},
    this.canPing = false,
    super.key,
  });
  @override
  State<BusMonitor> createState() => _BusMonitorState();
}

class _BusMonitorState extends State<BusMonitor> {
  String filter = 'All', channel = 'CAN1', id = '321', payload = '01 02 03 04';
  bool extended = false, remote = false;
  String? error;
  Map? frozen;
  String sourceIp = '192.168.1.10', targetIp = '192.168.1.100';
  void send() {
    final ident = int.tryParse(
      id.trim().replaceFirst(RegExp(r'^0[xX]'), ''),
      radix: 16,
    );
    final data = payload.trim().replaceAll(RegExp(r'[ ,:-]'), '');
    if (ident == null ||
        ident < 0 ||
        ident > (extended ? 0x1fffffff : 0x7ff) ||
        data.length > 16 ||
        data.length.isOdd ||
        !RegExp(r'^[0-9a-fA-F]*$').hasMatch(data)) {
      setState(
        () => error = 'Check the hex ID and enter up to eight whole hex bytes.',
      );
      return;
    }
    setState(() {
      error = null;
      frozen = null;
    });
    widget.patch({
      'op': 'canRx',
      'channel': channel,
      'id': ident,
      'extended': extended,
      'rtr': remote,
      'bytes': [
        for (int i = 0; i < data.length; i += 2)
          int.parse(data.substring(i, i + 2), radix: 16),
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = frozen ?? widget.data;
    final routes = data['routes'] as Map? ?? {};
    final events = (data['events'] as List? ?? []).reversed
        .where(
          (row) =>
              filter == 'All' ||
              (filter == 'SPI'
                  ? row[1].startsWith('S')
                  : row[1].startsWith(filter)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final name in ['All', 'I2C', 'SPI', 'CAN'])
              ChoiceChip(
                label: UiText(name),
                selected: filter == name,
                onSelected: (_) => setState(() => filter = name),
              ),
            TextButton(
              onPressed: () =>
                  setState(() => frozen = frozen == null ? widget.data : null),
              child: UiText(frozen == null ? 'Freeze' : 'Live'),
            ),
            TextButton(
              onPressed: () {
                setState(() => frozen = null);
                widget.patch({'op': 'clearBusLog'});
              },
              child: const UiText('Clear log'),
            ),
            UiText('${events.length} shown  /  ${data["count"] ?? 0} events'),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final route in routes.entries)
              if ((filter == 'All' && route.value == 'Connected') ||
                  (filter != 'All' &&
                      (filter == 'SPI'
                          ? route.key.startsWith('S')
                          : route.key.startsWith(filter))))
                UiText(
                  '${route.key}   ${route.value}',
                  style: TextStyle(
                    color: route.value == 'Connected'
                        ? scheme.primary
                        : scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
          ],
        ),
        ExpansionTile(
          title: const UiText('Pin guide & device commands'),
          dense: true,
          children: [
            SelectableText(
              tr(
                context,
                'I2C EEPROM 0x50  ·  8-bit register pointer, 256 bytes\nSDA / SCL → I2C0 P0.27 / P0.28 (virtual GPIO), I2C2 P28 / P27 or I2C1 P9 / P10\n\nSPI RAM  ·  02 write or 03 read, then 16-bit address, MSB first\nCLK / SO / SI → SSP1 P7 / P6 / P5 or SSP0 / SPI P13 / P12 / P11\nCS → GPIO output, low during transfer. Use 8-bit master mode.\n\nCAN peer TX / RX → CAN1 P9 / P10 or CAN2 P30 / P29\nClassic CAN, AFMR=2. IDs and bytes are hex. RTR uses the byte count as DLC.\n\nP = DIP. Select a protocol above to see missing wiring or PINSEL settings.',
              ),
            ),
          ],
        ),
        if (filter == 'All' && widget.ethernet.isNotEmpty)
          ExpansionTile(
            title: UiText(
              widget.ethernet['link'] == true
                  ? 'Ethernet virtual link up'
                  : 'Ethernet virtual link down',
            ),
            initiallyExpanded: true,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 146,
                    child: TextFormField(
                      initialValue: sourceIp,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tr(context, 'Peer IPv4'),
                      ),
                      onChanged: (value) => sourceIp = value,
                    ),
                  ),
                  SizedBox(
                    width: 146,
                    child: TextFormField(
                      initialValue: targetIp,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tr(context, 'Firmware IPv4'),
                      ),
                      onChanged: (value) => targetIp = value,
                    ),
                  ),
                  FilledButton(
                    onPressed:
                        widget.canPing &&
                            widget.ethernet['receiveEnabled'] == true
                        ? () => widget.patch({
                            'op': 'ethernetPing',
                            'source': sourceIp.trim(),
                            'target': targetIp.trim(),
                          })
                        : null,
                    child: const UiText('Send ping'),
                  ),
                  UiText(switch (widget.ethernet['ping']) {
                    'arp' => 'Waiting for ARP reply',
                    'echo' => 'Waiting for ICMP reply',
                    'reply' => 'ICMP echo reply received',
                    'rxFull' => 'Ethernet receive ring unavailable',
                    'timeout' => 'No ping response',
                    _ => '',
                  }),
                ],
              ),
            ],
          ),
        if (filter == 'SPI')
          for (final entry in ((widget.data['spiModes'] as Map?) ?? {}).entries)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(entry.key as String),
                DropdownButton<String>(
                  value: entry.value as String,
                  items: const [
                    DropdownMenuItem(
                      value: 'ram',
                      child: UiText('SPI RAM (16-bit address)'),
                    ),
                    DropdownMenuItem(
                      value: 'register',
                      child: UiText('SPI register slave'),
                    ),
                  ],
                  onChanged: (value) => widget.patch({
                    'op': 'spiMode',
                    'part': entry.key,
                    'mode': value,
                  }),
                ),
              ],
            ),
        if (filter == 'CAN') ...[
          const SizedBox(height: 8),
          Row(
            children: [
              DropdownButton<String>(
                value: channel,
                items: [
                  for (final n in ['CAN1', 'CAN2'])
                    DropdownMenuItem(value: n, child: UiText(n)),
                ],
                onChanged: (v) => setState(() => channel = v!),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  textDirection: TextDirection.ltr,
                  initialValue: id,
                  onChanged: (v) => id = v,
                  decoration: InputDecoration(
                    labelText: tr(context, 'ID (hex)'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextFormField(
                  textDirection: TextDirection.ltr,
                  initialValue: payload,
                  onChanged: (v) => payload = v,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Payload (hex)'),
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const UiText('29-bit ID'),
                selected: extended,
                onSelected: (v) => setState(() => extended = v),
              ),
              FilterChip(
                label: const UiText('RTR'),
                selected: remote,
                onSelected: (v) => setState(() => remote = v),
              ),
              FilledButton.icon(
                onPressed: send,
                icon: const Icon(Icons.send),
                label: const UiText('Send CAN'),
              ),
            ],
          ),
          if (error != null)
            UiText(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
        const SizedBox(height: 12),
        Container(
          height: 280,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: events.isEmpty
              ? const Center(child: UiText('Waiting for firmware transfers'))
              : ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: events.length,
                  itemBuilder: (context, i) {
                    final row = events[i];
                    final msg = row[2] as String;
                    final warn =
                        msg.contains('NACK') ||
                        msg.contains('no ACK') ||
                        msg.contains('No device') ||
                        msg.contains('overrun');
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: SelectableText(
                        textDirection: TextDirection.ltr,
                        '${row[0].toString().padLeft(5)}    ${row[1].toString().padRight(6)}   $msg',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 15,
                          color: warn ? scheme.error : scheme.onSurface,
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        const UiText(
          'Newest first  ·  64-event buffer  ·  register transactions, no physical bus timing',
        ),
      ],
    );
  }
}
