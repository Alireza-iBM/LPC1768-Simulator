# OM11043 Hardware Mapping

## 1. Board identity

- Board: mbed NXP LPC1768
- Board model: OM11043
- MCU: NXP LPC1768
- CPU core: ARM Cortex-M3
- CPU clock configured for this board: 96 MHz
- Flash: 512 KB
- SRAM: 64 KB
- Physical board connector: 40-pin DIP-style layout

The MCU itself is an LQFP device. The 40-pin DIP-style connector
belongs to the board layout; it is not the MCU package.

## 2. DIP-to-GPIO mapping

| Board DIP pin | LPC1768 GPIO | Notes |
|---:|---|---|
| 5 | P0.9 | GPIO |
| 6 | P0.8 | GPIO |
| 7 | P0.7 | GPIO |
| 8 | P0.6 | GPIO |
| 9 | P0.0 | GPIO |
| 10 | P0.1 | GPIO |
| 11 | P0.18 | GPIO |
| 12 | P0.17 | GPIO |
| 13 | P0.15 | UART1 TX alternate function |
| 14 | P0.16 | UART1 RX alternate function |
| 15 | P0.23 | GPIO |
| 16 | P0.24 | GPIO |
| 17 | P0.25 | GPIO |
| 18 | P0.26 | GPIO |
| 19 | P1.30 | GPIO |
| 20 | P1.31 | GPIO |
| 21 | P2.5 | GPIO |
| 22 | P2.4 | GPIO |
| 23 | P2.3 | GPIO |
| 24 | P2.2 | GPIO |
| 25 | P2.1 | GPIO |
| 26 | P2.0 | GPIO |
| 27 | P0.11 | GPIO |
| 28 | P0.10 | GPIO |
| 29 | P0.5 | GPIO |
| 30 | P0.4 | GPIO |

Only the listed mappings are currently approved for GPIO use in this
project. Do not infer the remaining DIP pin functions.

## 3. On-board LEDs

The board schematic identifies four on-board LEDs:

| LED | GPIO | Series resistor |
|---|---|---:|
| LED1 | P1.18 | 220 ohm |
| LED2 | P1.20 | 220 ohm |
| LED3 | P1.21 | 220 ohm |
| LED4 | P1.23 | 220 ohm |

These are physical indicators already present on the board.
They are distinct from external LEDs that a student connects to GPIO pins.

The active electrical level is intentionally unspecified in
board_mapping.json until verified against the schematic and runtime tests.

## 4. UART1

| Signal | GPIO | Board DIP |
|---|---|---:|
| TX | P0.15 | 13 |
| RX | P0.16 | 14 |

UART1 is a serial peripheral. Its availability does not imply that
an ESP8266 or Wi-Fi network is simulated.

For an external serial module, TX and RX are crossed:
- LPC1768 TX -> module RX
- LPC1768 RX <- module TX
- GND -> GND

Verify voltage compatibility before connecting physical hardware.

## 5. Source of truth

- backend/board/mbed_om11043_mapping.json: backend machine-readable mapping.
- assets/hardware/mbed_lpc1768/board_mapping.json: Flutter asset copy.
- board_schematic.pdf: original board schematic.
- schematic_page_3.png: LPC1768 target circuitry.
- board_mcu_assignments.png: DIP pinout sheet.

If a mapping is changed, update board_mapping.json and this document together.
