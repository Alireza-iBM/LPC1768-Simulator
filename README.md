# LPC1768 OM11043 Student Lab Simulator

A small, reliable student-laboratory simulator for the **mbed NXP LPC1768
(OM11043)** board. The CPU/simulation engine, backend API and desktop UI
are separated:

- **Backend** (`backend/`): the Unicorn-based Cortex-M3 simulator with a
  Flask loopback API, extended for the OM11043 board (`LPC_BOARD_MODEL=om11043`)
  and a UART1 serial bridge for the ESP8266 assignment.
- **Frontend** (`LPC1768-Simulator-Agent-Handoff/flutter_application_embeddedsystems/`):
  the Flutter desktop application. It starts the backend as a child process
  bound to loopback, waits for readiness, and displays only backend-driven
  state.

The handoff material (agent instructions, hardware documentation, original
prompt archive, patches and reports) is preserved under
`LPC1768-Simulator-Agent-Handoff/`.

## Running the application

Requirements: Python 3.11–3.13 with `backend/requirements.txt` installed,
and Flutter for desktop (Linux or Windows target included).

```bash
# Backend (usually started automatically by the Flutter app)
cd backend
export LPC_BOARD_MODEL=om11043
python -m simulator.server        # http://127.0.0.1:8765

# Flutter app
cd LPC1768-Simulator-Agent-Handoff/flutter_application_embeddedsystems
flutter pub get
flutter run -d linux              # or -d windows
```

The app locates the backend directory automatically (`LPC_BACKEND_DIR`
overrides it) and sets `LPC_BOARD_MODEL=om11043` for the child process.

## Tests

```bash
cd backend
pip install -r requirements.txt
python -m pytest -q -ra

cd ../LPC1768-Simulator-Agent-Handoff/flutter_application_embeddedsystems
flutter pub get
flutter analyze
flutter test
```

GitHub Actions (`.github/workflows/ci.yml`) runs both suites on every push.

## What is implemented (backend-tested)

- OM11043 board model: four onboard LEDs (P1.18/P1.20/P1.21/P1.23), 26
  verified DIP GPIO mappings, `/api/info` board identity, per-board
  `/api/state` snapshots. ALS trainer peripherals (LCD, seven-segment,
  jumpers, switches, pots) are rejected or absent for this board.
- UART1 serial bridge (TX P0.15 / DIP 13, RX P0.16 / DIP 14) with a
  16-byte RX FIFO: firmware writes THR, the app reads drained TX via
  `POST /api/uart/transmit/read`; the app sends bytes via
  `POST /api/uart/receive`.
- Firmware compile (`POST /api/compile`, bundled Zig toolchain), HEX
  upload (`POST /api/firmware`), run/pause/reset (`POST /api/control`),
  debugging (`POST /api/debug`).

## Flutter UI

- Backend lifecycle banner (starting / ready / error with retry and
  process-output diagnostics).
- **Hardware page**: board photograph (no invented overlays — no
  calibrated coordinates exist), onboard LED indicators showing GPIO
  output level 0/1/unknown (LED active polarity is unverified, so no
  physical ON/OFF is claimed), verified DIP pinout with per-pin
  inspection, UART1 panel, run/pause/reset, unsupported-peripheral notice.
- **Simulator page**: reference example loading, embedded C compilation,
  Intel HEX upload, run/pause/reset, backend status chips.
- CPU/Memory/Logs/IDE pages are still the original mock UI and are not
  connected to the backend; treat them as visual placeholders.

## Honest limitations

- LED "on" is always `null` from the backend: physical polarity was never
  verified, so the UI shows GPIO levels only.
- UART1 is an instantaneous byte pipe; no baud timing, framing or
  interrupts are modeled.
- ADC, PWM, external circuits, Ethernet, Wi-Fi and Bluetooth are not
  implemented and are not presented as working.
- ESP8266 support means UART1 communication and visualization only.

## About the previous QEMU/FastAPI scaffolding

This repository previously held an in-progress QEMU + FastAPI scaffolding
(`apps/`, `engine/`, `protocol/`, `docs/`, `firmware/`, `tools/mock_server/`).
That architecture was superseded: the handoff documents in
`LPC1768-Simulator-Agent-Handoff/` select the existing Unicorn/Flask engine,
and the completed OM11043 simulator described above is the current product.
The scaffolding is removed in this branch and remains available in Git
history and in the archived prompt files under `original_prompts/`.

See `LPC1768-Simulator-Agent-Handoff/AGENT_INSTRUCTIONS.md` and
`docs/hardware/` in the Flutter project for the full contracts.
