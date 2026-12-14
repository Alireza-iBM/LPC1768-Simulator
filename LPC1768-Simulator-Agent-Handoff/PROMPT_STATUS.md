# Original Prompt Assessment

## Purpose

This document evaluates the nine archived original prompts against the
current LPC1768 OM11043 + Unicorn + Flask + Flutter handoff.

The files under `original_prompts/` are preserved verbatim. They are
historical source material and must not override the current architecture.

## Current Architecture — Source of Truth

- MCU board: mbed NXP LPC1768 OM11043.
- CPU/simulation engine: existing Unicorn-based reference implementation.
- Backend: existing Python/Flask implementation.
- Frontend: existing Flutter application.
- Hardware state: backend is authoritative.
- Communication: existing HTTP API; do not introduce a replacement API
  architecture without a demonstrated requirement.
- ESP8266: UART1 bridge/visualization only; no Wi-Fi or network simulation.
- No login, multi-session, cloud service, or database requirement.
- Reuse existing tested code. Do not create parallel CPU, GPIO, or
  peripheral implementations.

## Prompt-by-Prompt Assessment

### 1. `actual master prompt.md`

Status: PARTIALLY VALID — historical product vision.

Keep as reference for:
- Overall LPC1768 IDE vision.
- Separation of concerns.
- Explicit contracts and interfaces.
- Incremental development.
- Deterministic behavior.
- Honest reporting of supported and unsupported capabilities.
- Testing, documentation, and engineering discipline.

Do not blindly restore:
- The original QEMU-based architecture.
- FastAPI-specific architecture.
- The original seven-person ownership structure.
- Features not included in the current limited-time scope.

### 2. `actual m1.md`

Status: SUPERSEDED — QEMU-specific implementation prompt.

Potentially reusable concepts:
- Simulation lifecycle.
- Firmware execution correctness.
- Debugging and observability.
- Resource cleanup.
- Regression testing.

Do not implement:
- QEMU integration or QEMU process management.
- A second CPU execution engine.
- QEMU-specific monitor or debugging interfaces.

The existing Unicorn implementation is the current execution foundation.

### 3. `actual m2.md`

Status: PARTIALLY VALID — hardware requirements reference.

Potentially reusable concepts:
- LPC1768 memory-map correctness.
- GPIO register behavior.
- Peripheral register semantics.
- Interrupt and timing correctness.
- Pin mapping and hardware documentation.
- Tests against authoritative hardware documentation.

Restrictions:
- Do not assume every LPC1768 peripheral is implemented.
- Do not add ADC, PWM, SPI, I2C, CAN, or other peripherals merely
  because they appear in this prompt.
- Implement only features required by the current scope and supported
  by the existing simulator architecture.
- Do not invent OM11043 pin mappings or electrical behavior.

### 4. `actual m3.md`

Status: SUPERSEDED — FastAPI-specific backend prompt.

Potentially reusable concepts:
- Stable API contracts.
- Input validation and error handling.
- Backend/frontend separation.
- Process lifecycle and security.
- State serialization and testing.

Do not implement:
- A new FastAPI backend.
- A replacement for the existing Flask server.
- WebSocket infrastructure merely because the old prompt requests it.
- Session, project, database, or cloud architecture outside the current scope.

Reuse and extend the existing Flask API only when required.

### 5. `actual m4.md`

Status: VALID AS A SELECTIVE UI REFERENCE.

Potentially reusable concepts:
- Desktop IDE workflow.
- Code editing and build experience.
- Simulation controls.
- Debugging presentation.
- Clear diagnostics and UI consistency.
- Flutter/backend integration.

Restrictions:
- Preserve the existing Flutter project.
- Do not build a second frontend.
- Do not implement screens for unsupported backend capabilities.
- Do not implement circuit or device behavior independently inside Flutter.

### 6. `actual m5.md`

Status: PARTIALLY VALID — visualization reference.

Potentially reusable concepts:
- Accurate board representation.
- Correct pin labels and mappings.
- Clear connection visualization.
- Separation between visual presentation and hardware behavior.

Current implementation boundary:
- Use the selected mbed NXP LPC1768 OM11043 board.
- Follow `HARDWARE_MAPPING.md` and `HARDWARE_VISUALIZATION.md`.
- Use the actual board image and documented pin mapping.
- Show onboard LED states only when driven by backend state.
- Do not claim functional external circuits unless their behavior is
  implemented and tested.

Do not blindly implement a complete circuit designer or device registry.

### 7. `actual m6.md`

Status: PARTIALLY VALID — toolchain and debugging reference.

Potentially reusable concepts:
- Correct Cortex-M3 firmware compilation.
- Startup and linker correctness.
- Build diagnostics.
- Firmware loading and validation.
- Debugging workflow and test reproducibility.

Restrictions:
- Inspect and reuse the existing compiler/build integration first.
- Do not introduce another toolchain backend without a demonstrated need.
- A successful host-side build alone is not proof of correct firmware
  execution on the simulated target.

### 8. `actual m72.md`

Status: SUPERSEDED — earlier M7 virtual hardware prompt.

Potentially reusable concepts:
- UART-based external-device communication.
- Clear boundaries between MCU peripherals and external devices.
- Serial monitoring and honest capability reporting.
- Separation of device behavior from the frontend.

Do not implement as current requirements:
- Full ESP-AT behavior.
- Virtual Wi-Fi or networking.
- Bluetooth Classic or BLE.
- A general virtual hardware ecosystem.
- Oscilloscope, logic analyzer, or protocol analyzer.
- Device persistence or a broad external-device framework.

Use only requirements explicitly retained by the current handoff.

### 9. `actual m7 revised.md`

Status: PARTIALLY VALID — later M7 reference, but architecture-specific.

Potentially reusable concepts:
- External-device integration boundaries.
- UART communication.
- Serial monitor concepts.
- Integration testing.
- Explicit unsupported states.
- Reproducible testing and engineering discipline.

Not current implementation requirements:
- QEMU-based architecture.
- FastAPI backend.
- Seven-module team coordination.
- Database/persistence MVP.
- Virtual Wi-Fi and networking.
- Full Bluetooth implementation.
- Broad virtual-device ecosystem.
- Full laboratory instrumentation suite.

ESP8266 support in the current handoff is limited to the documented
UART1 communication path and its visualization.

## Cross-Cutting Rules

1. Current handoff documents take precedence over archived prompts.
2. Existing backend implementation and tests must be inspected before
   claiming a feature is supported.
3. Do not reimplement functionality already provided by Unicorn or the
   existing backend.
4. Do not invent pin mappings, electrical behavior, or peripheral support.
5. Do not represent a visual-only component as a functioning simulation.
6. Unsupported features must be reported honestly.
7. Prefer the smallest tested implementation that satisfies the current
   course-lab requirements.
8. Preserve archived prompts unchanged.

## Document Precedence

For implementation decisions, follow:

1. `AGENT_START_PROMPT.md`
2. `AGENT_INSTRUCTIONS.md`
3. `VISUALIZATION_IMPLEMENTATION_SPEC.md`
4. `AGENT_HANDOFF.md`
5. `HARDWARE_MAPPING.md`
6. `HARDWARE_VISUALIZATION.md`
7. This assessment document
8. `original_prompts/` — compatible historical context only

If actual code behavior contradicts a document, inspect and test the code.
Report the discrepancy; do not invent functionality.

