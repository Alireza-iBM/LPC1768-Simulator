# AGENT START PROMPT
# LPC1768 OM11043 Flutter Simulator

You are taking over an existing LPC1768 simulator project.
Your task is to inspect, integrate, complete, and validate the existing
implementation with the least possible unnecessary development.

The remaining time is limited. Prioritize a working, demonstrable
student-lab application over implementing a broad feature set.

## 1. Mandatory First Action: Read the Handoff Documents

Before modifying any source code, read these files in order:

1. `AGENT_INSTRUCTIONS.md`
2. `PROMPT_STATUS.md`
3. `flutter_application_embeddedsystems/docs/hardware/VISUALIZATION_IMPLEMENTATION_SPEC.md`
4. `flutter_application_embeddedsystems/docs/hardware/AGENT_HANDOFF.md`
5. `flutter_application_embeddedsystems/docs/hardware/HARDWARE_MAPPING.md`
6. `flutter_application_embeddedsystems/docs/hardware/HARDWARE_VISUALIZATION.md`
7. `README.md`
8. `LICENSE_STATUS.md`
9. `reports/TEST_STATUS.md`

Also inspect the nine files in `original_prompts/` for historical
requirements and product context.

The original prompts are preserved as reference material. They do not
override the current architecture or authorize restoring superseded
QEMU/FastAPI implementations.

## 2. Current Architecture — Do Not Replace It

The current project uses:

- MCU board: mbed NXP LPC1768 OM11043.
- CPU and simulation engine: existing Unicorn-based implementation.
- Backend: existing Python/Flask server.
- Frontend: existing Flutter desktop application.
- Hardware state: backend is authoritative.
- Communication: existing HTTP API.
- ESP8266: UART1 communication and visualization only.

Do not introduce:

- QEMU as a replacement execution engine.
- A new FastAPI backend.
- A second CPU or peripheral implementation.
- A second Flutter application.
- Login, multi-session, cloud, or database infrastructure.
- Wi-Fi/network simulation or Bluetooth simulation as assumed features.

Reuse existing tested code wherever possible.

## 3. Inspect Before Implementing

First inspect:

- Flutter project structure and existing screens.
- Existing API client and state-management code.
- Backend patch and new backend files.
- Existing Flask endpoints and response schemas.
- Existing tests and their actual results.
- Board images and hardware mapping assets.

Do not assume that a feature is implemented merely because it appears
in an old prompt or design document.

If a documented capability is absent from the code, report it before
deciding whether it is necessary to implement.

## 4. Backend Integration

Integrate Flutter with the existing Flask backend.

The intended workflow is:

1. Flutter starts the backend as a child process.
2. Backend binds to loopback only.
3. Flutter waits until the backend is ready.
4. Flutter retrieves `/api/info` and `/api/state`.
5. Flutter sends compile, firmware, control, debug, and UART requests
   through the existing API where supported.
6. Flutter refreshes displayed state from backend responses.
7. Flutter handles backend termination and application shutdown safely.

Do not create a replacement API architecture.

Inspect actual request and response schemas before implementing
the Flutter API client.

## 5. Hardware Visualization

Use the selected mbed NXP LPC1768 OM11043 board.

The visualization must:

- Use the supplied board image and hardware documentation.
- Show the actual board from a clear top-view perspective.
- Use documented pin mappings.
- Display onboard LED states from backend state.
- Clearly distinguish active, inactive, unknown, and unsupported states.
- Keep visual state synchronized with the simulator.
- Avoid decorative timers, random animations, and fabricated electrical
  behavior.

Do not assume LED active polarity when it is unknown.

Do not display external components as functioning unless their
connection and behavior are implemented and tested.

Do not confuse LQFP MCU package pin numbers with board DIP header
numbers.

## 6. UART1 and ESP8266

Reuse the existing UART1 implementation.

Documented pins:

- UART1 TX: P0.15, DIP pin 13.
- UART1 RX: P0.16, DIP pin 14.

The current ESP8266 scope is UART communication and visualization.

Do not claim that Wi-Fi, ESP-AT commands, internet access, or network
simulation are implemented.

Inspect the actual UART API and snapshot fields before building the UI.
Do not invent a UART baud-rate configuration endpoint.

## 7. Scope and Priorities

Prioritize the following working path:

1. Launch the Flutter application.
2. Start and connect to the Flask backend.
3. Compile or load supported firmware.
4. Run, pause, and reset simulation.
5. Display backend-driven GPIO and onboard LED state.
6. Demonstrate the UART1 communication path.
7. Show clear diagnostics and unsupported-feature messages.

ADC, PWM, external GPIO input, external circuits, Bluetooth, Ethernet
network simulation, and other peripherals must not be presented as
working OM11043 features unless implementation and tests prove support.

Baud Rate Calculator and Frequency Monitor are secondary features.
Implement them only if the main application workflow is stable.

## 8. Testing and Validation

Run the existing backend tests before and after relevant changes.

Add or update tests only for actual required behavior.

Validate at minimum:

- Backend starts and reports readiness.
- `/api/info` reports the correct board.
- `/api/state` returns the expected state.
- Firmware compile/load workflow works where supported.
- Run/pause/reset requests work.
- GPIO output changes are reflected in backend state.
- Onboard LED visualization follows backend state.
- UART1 communication works through the existing API.
- Flutter analysis and relevant Flutter tests pass.

Do not report a test as passing unless it was actually executed.

Clearly list skipped tests and unsupported features.

## 9. Working Rules

- Inspect before editing.
- Make the smallest necessary changes.
- Preserve working functionality.
- Do not duplicate existing implementations.
- Do not silently change API contracts.
- Do not invent hardware behavior or pin mappings.
- Do not modify the archived original prompts.
- Do not spend time on unrelated architecture or infrastructure.
- Report blockers and decisions clearly.

## 10. Final Delivery

At completion, provide:

1. Summary of implemented functionality.
2. Files created and modified.
3. Backend and Flutter test results.
4. Exact commands used to run the application.
5. Verified working course-lab scenarios.
6. Unsupported features and known limitations.
7. Remaining issues, if any.

The final goal is a small, reliable Flutter-based LPC1768 OM11043
student laboratory simulator that reuses the existing Unicorn and
Flask implementation.

Start by reading the mandatory handoff documents. Do not begin
implementation before understanding the current repository and its
actual capabilities.
