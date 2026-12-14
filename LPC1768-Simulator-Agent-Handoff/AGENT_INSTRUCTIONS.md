# Instructions for the Coding Agent

## Mission

Finish the LPC1768 Simulator as a usable student laboratory application.
The user interface must be Flutter. Reuse the existing Python/Unicorn/Flask backend.

The user has limited remaining time. Prefer the smallest reliable implementation.
Inspect before changing files. Avoid parallel implementations and unnecessary refactoring.

## Mandatory decisions

1. Target board: mbed NXP LPC1768 OM11043.
2. Frontend: the supplied Flutter project.
3. Backend: the supplied upstream Unicorn simulator with the OM11043 patch.
4. Reuse the Flask API; do not use its browser UI as the final frontend.
5. No login, multi-user sessions, cloud services, or database are required.
6. Do not create another CPU, GPIO, or peripheral emulator.
7. ESP8266 support means UART1 communication only. Do not claim to simulate Wi-Fi or network connectivity.
8. Do not assume onboard LED active polarity. The backend reports LED output state; `on` may be null.
9. Preserve existing ALS board behavior unless a change is demonstrably necessary.

## First actions

1. Read the supplied hardware documents:
   - flutter_application_embeddedsystems/docs/hardware/AGENT_HANDOFF.md
   - flutter_application_embeddedsystems/docs/hardware/HARDWARE_MAPPING.md
   - flutter_application_embeddedsystems/docs/hardware/HARDWARE_VISUALIZATION.md
2. Inspect the Flutter app structure and current pages before changing the UI.
3. Inspect the backend routes and Runtime implementation.
4. Reconstruct the backend using README.md, then run its tests.
5. Verify the OM11043 model is selected with `LPC_BOARD_MODEL=om11043`.

## Backend integration

The Flask backend listens on loopback, normally:
- Host: 127.0.0.1
- Port: 8765

Relevant API routes include:
- GET /api/info
- GET /api/state
- GET /api/examples/<name>
- POST /api/compile
- POST /api/firmware
- POST /api/control
- POST /api/debug
- POST /api/physical (ALS-specific; do not assume OM11043 support)
- POST /api/check (ALS-specific; do not assume OM11043 support)
- POST /api/uart/receive
- POST /api/uart/transmit/read

Implement Flutter-to-backend integration:
1. Start the Python server as a child process from Flutter.
2. Set `LPC_BOARD_MODEL=om11043` in the child process environment.
3. Wait for the backend health/info endpoint before enabling simulation controls.
4. Poll or refresh `/api/state` without blocking the UI.
5. Handle startup failure, backend termination, and HTTP errors.
6. Stop the child process when the application exits, where supported.
7. Keep the backend bound to loopback; do not expose it to the LAN.

Do not assume the API contract. Inspect actual route handlers and response structures.

## Hardware model

The verified DIP GPIO mappings are documented in HARDWARE_MAPPING.md.
Do not invent mappings for unverified DIP pins.

Onboard LEDs:
- LED-1: P1.18
- LED-2: P1.20
- LED-3: P1.21
- LED-4: P1.23

UART1:
- TX: P0.15 / DIP pin 13
- RX: P0.16 / DIP pin 14

UART1 is a serial bridge only. No Wi-Fi simulation is implemented.

The OM11043 board does not have the upstream ALS trainer's LCD, seven-segment display, jumper, potentiometer, or switch model. Do not display those as working OM11043 hardware.

## Board visualization

Use the supplied board assets and mapping documents.
Inspect the actual image before positioning overlays; do not assume board_product_shot.png is a top-view image.

The board view should:
- Show the actual board image.
- Show onboard LED states from backend GPIO state.
- Do not show external GPIO connections as functional unless the backend implements and tests the connection behavior.
- Keep visual state driven by backend state, never by a decorative timer or random animation.
- Avoid claiming electrical-level simulation where none exists.

## Course-first priorities

Prioritize a small working path:
1. Compile or load firmware.
2. Run, pause, and reset the simulation.
3. Display backend-driven GPIO and onboard LED states.
4. Support GPIO output exercises. Do not claim external GPIO input simulation unless the OM11043 backend implements and tests it.
5. Expose UART1 RX/TX for the ESP8266 serial assignment.
6. Add ADC/PWM only after checking whether the backend actually implements the required OM11043 behavior.

Do not present unsupported peripherals as functional.

## Utilities

The requested utility concepts are:
- Baud Rate Calculator.
- Frequency Monitor.

Implement only if the core compile/run/state/board workflow is stable.

## Known limitations

- `physical` and `check` have ALS-specific behavior and may reject unsupported OM11043 operations.
- OM11043 LED active polarity is not established; do not convert output values into an asserted physical ON/OFF state without evidence.
- External LED wiring/connection visualization must not be presented as working unless implemented and tested.
- The Flutter project was not yet connected to the backend when this handoff was prepared.

## Completion criteria

A successful handoff result should demonstrate:
- Flutter starts the backend.
- Flutter detects backend readiness and reports errors clearly.
- Firmware can be loaded and simulation can be started/stopped/reset.
- The UI displays the selected OM11043 board.
- GPIO state shown in Flutter matches `/api/state`.
- Onboard LED indicators are driven by backend GPIO state.
- UART1 data can be sent/received through the API.
- Existing backend tests continue to pass.
- Flutter tests and analysis are run, with remaining warnings documented.

Keep the implementation focused. Report what is genuinely implemented and tested, and clearly label anything still unsupported.

## Mandatory Visualization Specification

Before implementing or modifying the hardware visualization page, read:

flutter_application_embeddedsystems/docs/hardware/VISUALIZATION_IMPLEMENTATION_SPEC.md

This document is the detailed implementation contract for:

- Board visualization layout
- Board image selection and coordinate calibration
- Onboard LED overlays
- DIP pin visualization and selection
- Backend-driven GPIO state
- UART1 / ESP8266 serial panel
- Unsupported hardware behavior
- Error handling
- Implementation order
- Visualization acceptance tests

Follow this specification together with HARDWARE_MAPPING.md and
HARDWARE_VISUALIZATION.md. Do not invent missing pin mappings,
overlay coordinates, electrical behavior, or unsupported peripherals.


## Original Prompt Archive and Document Precedence

The directory `original_prompts/` contains the nine original project
prompt files copied verbatim from the user's authoritative prompt
directory.

Read these files to understand the original product vision, intended
features, engineering responsibilities, and historical requirements.

They are historical source material, not a command to restore the
superseded QEMU/FastAPI architecture or the original seven-person
implementation plan.

Do not blindly implement requirements from these prompts.

For the current handoff, use this precedence:

1. AGENT_START_PROMPT.md
2. This AGENT_INSTRUCTIONS.md
3. VISUALIZATION_IMPLEMENTATION_SPEC.md
4. AGENT_HANDOFF.md
5. HARDWARE_MAPPING.md
6. HARDWARE_VISUALIZATION.md
7. Original prompts, only for compatible requirements and context.

If documents conflict, follow the higher-priority current document.
If the actual backend behavior conflicts with a document, inspect and
test the backend, then report the discrepancy instead of inventing
functionality.

Do not modify the original prompt files.
