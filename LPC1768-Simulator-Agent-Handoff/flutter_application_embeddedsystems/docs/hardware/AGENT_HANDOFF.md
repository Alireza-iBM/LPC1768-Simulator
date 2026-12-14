# Agent Handoff - LPC1768 OM11043 Visual Board

## Objective

Integrate the existing LPC1768 Unicorn simulator backend with the
existing Flutter application and add an OM11043-specific Visual Board.

The goal is a working student lab simulator, not a complete electrical
engineering simulator.

## Mandatory architecture decisions

1. Reuse the existing Unicorn CPU/emulator implementation.
2. Reuse the existing Flask local API where possible.
3. Keep the existing Flutter application and navigation.
4. Do not rebuild the UI from scratch.
5. Do not introduce a second CPU, GPIO or peripheral implementation.
6. Do not use the reference trainer-board pin layout for OM11043.
7. Use board_mapping.json as the machine-readable OM11043 mapping.
8. Keep the application single-user and single-active-simulation.
9. Do not add login, cloud services or a database unless a demonstrated
   requirement makes one necessary.
10. Do not claim ESP8266 Wi-Fi simulation. UART1 serial support is not
    a Wi-Fi implementation.

## Required first actions

Before editing code:

1. Inspect the Flutter project structure and current HardwarePage.
2. Inspect the reference backend API response schemas.
3. Inspect Runtime GPIO state and how firmware writes GPIO registers.
4. Inspect existing board layout and physical connection handling.
5. Identify which code is MCU-level and reusable, and which code is
   specific to the reference trainer board.
6. Check the reference repository's applicable license before copying
   code or assets.

Do not assume the API schema. Read the actual implementation and tests.

## Implementation order

### Phase A - Backend state contract

- Confirm how GPIO direction and output values are exposed.
- Ensure /api/state exposes enough information for Flutter to display
  GPIO output state.
- Keep the existing runtime as the source of truth.
- Add only the minimum OM11043-specific mapping/connection support.

### Phase B - Flutter backend connection

- Add an HTTP client dependency if one is not already present.
- Start the local Flask backend as a child process.
- Wait for its health/info endpoint before enabling simulation controls.
- Poll /api/state at a reasonable interval while the simulation is active.
- Handle backend exit, timeout and malformed responses.
- Stop the child process when the Flutter app exits.

### Phase C - OM11043 Visual Board

- Register the board assets in pubspec.yaml.
- Display board_product_shot.png as the static board background.
- Add normalized-position overlays for built-in LEDs.
- Add external component widgets and pin labels.
- Draw simple wires between connection anchors.
- Keep visual state synchronized with backend state.

### Phase D - Validation

- Compile and load a small firmware sample.
- Toggle one supported GPIO.
- Confirm that the backend state changes.
- Confirm that the corresponding Visual Board indicator changes.
- Test pause, resume and reset.
- Test two or more GPIO outputs.
- Run the existing backend test suite.

## Course-first scope

Prioritize the course exercises and fixtures already identified
in the project context:

- GPIO output and LED blinking.
- Multiple LEDs with different blinking periods.
- Push-button input and LED response.
- ADC and ADC display exercises.
- PWM exercises.
- UART1 serial communication.

Do not spend time implementing unrelated peripherals unless a required
course exercise cannot run without them.

## ESP8266 boundary

The ESP8266 can be shown as a separate static module with a serial
connection panel.

UART1 mapping:
- LPC1768 P0.15 / DIP13 = TX
- LPC1768 P0.16 / DIP14 = RX

A UART bridge is not a full ESP8266 emulator. Do not claim Wi-Fi,
TCP/IP or wireless network behavior unless implemented and tested.

## Completion criteria

The task is complete when a student can:

1. Open a project in the existing Flutter IDE.
2. Compile firmware using the existing backend/toolchain.
3. Load and run the firmware.
4. See the OM11043 board.
5. Connect an external LED to a supported GPIO in the UI.
6. Observe the LED respond to actual firmware execution.
7. Pause and reset the simulation reliably.

Keep changes small, testable and documented.
Do not add speculative features.


---

## 7. Mandatory Scope Corrections and Current Implementation Boundary

This section supersedes conflicting requirements in earlier sections
of this document. The Agent must also follow:

- `AGENT_INSTRUCTIONS.md`
- `HARDWARE_MAPPING.md`
- `HARDWARE_VISUALIZATION.md`
- `VISUALIZATION_IMPLEMENTATION_SPEC.md`

### External components and wiring

External LED, button, switch, and wire interaction are NOT current
completion requirements.

The current OM11043 backend does not implement an external component
connection model. Do not spend the remaining project time implementing
a separate electrical simulator.

Do not claim that a drawn wire or external component is electrically
connected to the MCU.

These features may be documented as future work, but must remain
disabled or explicitly marked unsupported in the delivered application.

### Current course-first implementation scope

Prioritize only functionality supported by the actual backend:

1. Backend startup and readiness detection.
2. Firmware compilation and loading.
3. Run, pause, resume, stop, and reset.
4. Backend-driven GPIO state display.
5. Four onboard LED GPIO output indicators, without assuming
   physical ON/OFF polarity.
6. Verified DIP pin mapping and pin inspection.
7. UART1 serial communication through the existing API.

ADC, PWM, Ethernet, Wi-Fi, Bluetooth, external electrical components,
and circuit simulation are not completion requirements unless their
OM11043 implementation is independently verified and tested.

### UART1 boundary

UART1 serial communication is supported.

The backend reports UART status and baud rate. Firmware configures
the UART baud rate through its peripheral registers. Do not add a
baud-rate setter to Flutter unless a real backend API is implemented.

ESP8266 remains an external serial-device visualization only.
Do not claim ESP8266 firmware execution or Wi-Fi/network simulation.

### Board image and overlays

Inspect the actual board image before placing overlays.

Do not assume `board_product_shot.png` is a suitable top-view image.
If the board or an LED cannot be identified reliably in the image,
report the limitation and avoid fabricated overlay coordinates.

### Completion criteria correction

The application can be considered complete for this handoff when
the supported backend/Flutter workflow works and is tested.

An external LED connection, external wiring, ADC, PWM, or network
simulation is not required for completion.

Report unsupported features honestly.
