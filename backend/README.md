# Simulator backend

The simulation engine for this project: a Cortex-M3 board model running on
Unicorn, a Flask API on loopback, and a small Zig toolchain for compiling
Cortex-M3 firmware. The Flutter desktop app in `../app` starts this backend
and renders what it reports.

## Requirements

Python 3.11–3.13 with the packages in `requirements.txt`, plus the bundled
Zig compiler (`LPC_COMPILER=zig`, the default). Keil, Clang/LLD and Arm GCC
are optional additional compiler backends (`LPC_COMPILER=keil` with
`KEIL_ARM_ROOT`, and so on).

```sh
pip install -r requirements.txt
python -m simulator.server
```

The server listens on `http://127.0.0.1:8765` (`LPC_LAB_PORT` changes the
port).

## Board models

Two board models share one engine:

- `als` (default): the ALS-SDA-ARMCTXM3-01 lab trainer used by the course
  labs — ribbon cables, patch wires, jumpers, switches, pots, LCD,
  seven-segment display, ADC and PWM.
- `om11043`: the mbed NXP LPC1768 board — four onboard LEDs, the verified
  DIP GPIO mapping and the UART1 serial bridge.

Select one with `LPC_BOARD_MODEL=om11043`. The app sets this automatically.
Board-specific routes (`/api/physical`, `/api/check`, `/api/uart/*`) reject
the model they were not written for.

## API

- `GET /api/info` — board identity, DIP mapping, exercise catalog, compiler
  information.
- `GET /api/state` — authoritative snapshot: status, PC, ticks, GPIO ports,
  onboard LEDs, UART1 FIFO counters.
- `POST /api/compile`, `POST /api/firmware`, `POST /api/control`,
  `POST /api/debug` — compile C, upload Intel HEX, run/pause/reset, debug.
- `POST /api/uart/receive`, `POST /api/uart/transmit/read` — the UART1 byte
  bridge (16-byte RX FIFO, drained TX).

## Tests

```sh
python -m pytest -q -ra
```

The suite covers compiled firmware execution, GPIO and wiring, timers, ADC,
PWM, SysTick, debugging, the UART1 bridge, error recovery and resource
disposal. `LPC_COMPILER=zig` is what CI uses.

## Scope

Timers, PWM and ADC use modeled peripheral timing; CPU execution and software
delays depend on host speed. This is a tested digital subset, not a
cycle-accurate or complete LPC1768 replacement, and no physical-board
equivalence is claimed. The reference firmware corpus under `fixtures/` and
`examples/` comes from the upstream course material.
