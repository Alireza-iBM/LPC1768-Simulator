# Visual Board - Flutter Implementation Contract

## 1. Goal

Display a clean top-view image of the NXP mbed LPC1768 OM11043 board.
The image is a static background. Flutter widgets overlay the board to
represent indicators, external components, connection points and wires.

The visualization must reflect the actual emulator state.

## 2. Board image and assets

Board asset directory:

assets/hardware/mbed_lpc1768/

Expected board image:

assets/hardware/mbed_lpc1768/board_product_shot.png

Machine-readable mapping:

assets/hardware/mbed_lpc1768/board_mapping.json

Do not use the old trainer-board image or its LED/pin layout as the
OM11043 board layout.

## 3. Visual layers

Recommended widget structure:

VisualBoard
  Stack
    BoardBackground
    OnboardLedOverlay
    ExternalConnectionOverlay
    ExternalComponentOverlay
    PinLabelOverlay
    BoardInteractionOverlay

The board image must preserve its aspect ratio. Overlay coordinates
should use normalized values (0.0 to 1.0) relative to the image area,
not hard-coded screen pixels.

## 4. On-board indicators

Show four indicators for the board's built-in LEDs:

- LED1 -> P1.18
- LED2 -> P1.20
- LED3 -> P1.21
- LED4 -> P1.23

Their visual state must be derived from the corresponding GPIO output
state returned by the backend.

Do not use independent periodic Flutter timers to animate LEDs.

The active electrical level must be configurable from board_mapping.json.
Until verified, do not assume active-high or active-low behavior.

## 5. External components

Students must be able to add external components such as:

- LED
- Push button
- Switch
- Other simple GPIO components when supported

Each external component must have a stable component ID and an explicit
connection to a board pin/GPIO.

An external LED is not an on-board LED. Its state must be calculated
from its own configured GPIO connection and polarity.

## 6. Wire representation

A wire should contain at least:

- id
- source component/pin
- destination component/pin
- color (visual property only)

The Flutter layer draws wires between normalized anchor positions.
The backend validates or stores logical connections where required.

Do not treat a drawn wire as proof that the MCU pin is electrically
connected. The logical connection model and visual representation
must remain synchronized.

## 7. Runtime data flow

Expected flow:

Firmware
  -> Compiler
  -> Firmware image
  -> Flask API
  -> Unicorn / LPC1768 runtime
  -> GPIO and peripheral state
  -> Flutter polling/state update
  -> Visual Board widgets

The backend is the source of truth for simulation state.

Flutter may animate transitions for presentation, but it must never
invent GPIO state or simulate firmware behavior independently.

## 8. Backend integration

Reuse the existing Flask API and inspect its actual response schema
before implementing the Flutter data model.

Relevant existing endpoints include:

- GET /api/info
- GET /api/state
- POST /api/compile
- POST /api/firmware
- POST /api/control
- POST /api/physical

The existing /api/physical behavior and board layout belong to the
reference trainer board. Do not assume its physical pin layout or
connection rules are correct for OM11043.

Adapt or add board-specific connection handling only where required.
Do not create a second CPU or GPIO implementation.

## 9. Minimum acceptance tests

1. Board image loads and scales without distortion.
2. Four on-board LED overlays are positioned on the correct board LEDs.
3. GPIO state changes in the backend update the corresponding indicators.
4. An external LED can be connected to a supported GPIO.
5. Running firmware that toggles the external LED changes its displayed state.
6. Pausing the emulator freezes firmware-driven state changes.
7. Reset returns the visualization to the backend's reset state.
8. No decorative timer can make an LED blink when the firmware is not toggling it.
9. Existing CPU/runtime tests continue to pass.
10. The OM11043 pin map is not mixed with the reference trainer-board map.

---

## 10. Current OM11043 Backend Limitations and Clarifications

This section supersedes any earlier statement in this document that
suggests the following features are already implemented.

### Current implementation status

- OM11043 board identification is implemented.
- Four onboard LED GPIO assignments are available.
- LED GPIO output values are reported by the backend when available.
- GPIO port direction, latch, and sampled value are exposed in the state.
- Verified DIP-to-GPIO mappings are documented separately.
- UART1 serial communication is implemented.
- External component connections are not currently implemented
  for the OM11043 model.
- External LED simulation must not be presented as a working feature.
- Wi-Fi, TCP/IP, and ESP8266 firmware simulation are not implemented.
- ADC, PWM, and Ethernet functionality must not be advertised as
  supported OM11043 board features without separate verification.

### LED state interpretation

The backend reports the following fields for each onboard LED:

- gpio
- port
- pin
- output
- on
- active_level

The active electrical polarity has not been verified.

When output is null, display the state as unavailable or not configured.
When on is null, do not infer physical illumination.

Do not convert GPIO output values into confirmed physical ON/OFF
states unless the LED polarity has been verified.

### GPIO state interpretation

The backend reports GPIO state separately for each port.

Direction, latch, and value have different meanings and must not
be treated as interchangeable.

Do not assume that a sampled GPIO value proves that an external
electrical circuit is connected.

### External components

External LED, switch, button, and wire visualization are future work.

They must remain disabled or clearly labeled as unsupported until
the OM11043 backend has an explicit, tested connection model.

A visual wire alone does not establish an electrical connection.

### UART1 and ESP8266

UART1 serial communication is supported.

The UART1 panel may provide serial input/output through the backend.

ESP8266 must be treated as an external UART device only.
Do not claim Wi-Fi or network simulation.

### Source of truth

The actual backend implementation and its JSON responses are
authoritative.

For detailed implementation requirements, read:

VISUALIZATION_IMPLEMENTATION_SPEC.md

That specification takes precedence over older, conflicting
visualization suggestions in this document.
