# LPC1768 OM11043 Student Lab Simulator

A student-laboratory simulator for the **mbed NXP LPC1768 (OM11043)** board.
The CPU/simulation engine, the backend API and the desktop UI are separate
parts:

- **Backend** (`backend/`): the Unicorn-based Cortex-M3 simulator with a Flask
  loopback API, extended for the OM11043 board (`LPC_BOARD_MODEL=om11043`)
  and a UART1 serial bridge for the ESP8266 assignment.
- **Frontend** (`app/`): the Flutter desktop application. It starts the
  backend as a child process bound to loopback, waits for readiness and
  displays only backend-driven state.

## Running the application

Requirements: Python 3.11–3.13 with `backend/requirements.txt` installed and
Flutter for desktop (Linux or Windows target included).

```bash
# Backend (usually started automatically by the Flutter app)
cd backend
export LPC_BOARD_MODEL=om11043
python -m simulator.server        # http://127.0.0.1:8765

# Flutter app
cd app
flutter pub get
flutter run -d linux               # or -d windows
```

The app locates the backend directory automatically (`LPC_BACKEND_DIR`
overrides it) and sets `LPC_BOARD_MODEL=om11043` for the child process.

## Tests

```bash
cd backend
pip install -r requirements.txt
python -m pytest -q -ra

cd ../app
flutter pub get
flutter analyze
flutter test
```

GitHub Actions (`.github/workflows/ci.yml`) runs both suites on every push.

## Project page

`index.html` at the repository root is the web version of the app's
interface: the same navigation rail, dashboard, hardware page with the board
photograph and the verified DIP pin explorer, and the remaining pages with the
app's layout. The palette and interface-mode switches work on the page itself;
firmware execution stays in the desktop app. It needs no build step and is what
the web preview serves.

## What is implemented (backend-tested)

- OM11043 board model: four onboard LEDs (P1.18/P1.20/P1.21/P1.23), 26
  verified DIP GPIO mappings, `/api/info` board identity and per-board
  `/api/state` snapshots. ALS trainer peripherals (LCD, seven-segment,
  jumpers, switches, pots) are rejected or absent for this board.
- UART1 serial bridge (TX P0.15 / DIP 13, RX P0.16 / DIP 14) with a
  16-byte RX FIFO: firmware writes THR, the app reads drained TX via
  `POST /api/uart/transmit/read` and sends bytes via
  `POST /api/uart/receive`.
- Firmware compile (`POST /api/compile`, bundled Zig toolchain), HEX upload
  (`POST /api/firmware`), run/pause/reset (`POST /api/control`) and
  debugging (`POST /api/debug`).

## Flutter UI

- Backend lifecycle banner (starting / ready / error with retry and
  process-output diagnostics).
- **Hardware page**: board photograph (no overlays — no calibrated
  coordinates exist), onboard LED indicators showing GPIO output level
  0/1/unknown (LED active polarity is unverified, so no physical ON/OFF is
  claimed), verified DIP pinout with per-pin inspection, UART1 panel,
  run/pause/reset and an unsupported-peripheral notice.
- **Simulator page**: reference example loading, embedded C compilation,
  Intel HEX upload, run/pause/reset and backend status chips.
- Dashboard: the System Status card shows the backend snapshot (CPU,
  simulation state, loaded firmware, board model) instead of fixed values; the
  recent-project list is labelled MOCK.
- CPU/Memory/Logs/IDE pages are still the original mock UI and are not
  connected to the backend; treat them as visual placeholders.

## UI–backend connection

The Flutter app starts `python -m simulator.server` with
`LPC_BOARD_MODEL=om11043` and `LPC_LAB_PORT` (default 8765), polls
`/api/info` until it answers, then reads `/api/state` every 400 ms. Every
action (`/api/compile`, `/api/firmware`, `/api/control`,
`/api/uart/receive`, `/api/uart/transmit/read`) goes through the same client;
the app keeps no hardware state of its own.

Two contract tests guard that boundary:

- `backend/tests/test_ui_contract.py` reads the routes out of
  `app/lib/core/backend/backend_api.dart` and checks that the Flask app
  serves each of them, that the `/api/info` and `/api/state` payloads contain
  every field the app reads, and that the board mapping asset in
  `app/assets/hardware/mbed_lpc1768/` equals the backend mapping.
- `app/test/backend_api_test.dart` runs a loopback HTTP server that answers
  like the backend and asserts the method, path and JSON body of every client
  call, the error message surfacing, and the snapshot fields the pages render.

The published `index.html` is the static interface model only; a browser page
served over https cannot call `http://127.0.0.1:8765`, and the backend accepts
same-origin loopback requests only.

## Known limitations

- LED "on" is always `null` from the backend: physical polarity was never
  verified, so the UI shows GPIO levels only.
- UART1 is an instantaneous byte pipe; no baud timing, framing or
  interrupts are modeled.
- ADC, PWM, external circuits, Ethernet, Wi-Fi and Bluetooth are not
  implemented and are not presented as working.
- ESP8266 support means UART1 communication and visualization only.
- The full manual desktop workflow (app starting the backend, loading
  firmware, run/pause/reset, LED/UART visualization) is not exercised in
  CI; the backend API surface it uses is covered by the pytest suite.

## Documentation and licensing

Hardware reference material lives in `app/docs/hardware/` (pin mappings and
the board visualization notes) and `backend/board/` (board mapping data).

The backend engine is derived from the upstream
`h4rshupadhyay/LPC1768_simulator` project, which carried no root-level
LICENSE file; `backend/toolchain/LICENSE` covers the toolchain only. Verify
the upstream author's terms or obtain permission before redistributing the
combined project.
