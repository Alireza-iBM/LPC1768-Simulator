# LPC1768 OM11043 — Visualization Implementation Specification

## 1. Purpose

Implement a hardware visualization page in the existing Flutter application
for the mbed NXP LPC1768 OM11043 development board.

The page must visualize the actual selected board and reflect the state
reported by the existing Unicorn-based simulation backend.

This is a software visualization of the board and its simulated GPIO state.
It is NOT an electrical circuit simulator.

The implementation must reuse the existing Python/Unicorn/Flask backend.
Do not implement another CPU, GPIO engine, or peripheral simulator.

## 2. Target Hardware

Target board:

- Manufacturer: NXP
- Board: mbed NXP LPC1768
- Board model: OM11043
- MCU: LPC1768
- CPU: ARM Cortex-M3

Do not confuse this board with the ALS-SDA-ARMCTXM3-01 trainer board
used by the upstream simulator.

Read these documents before implementation:

- HARDWARE_MAPPING.md
- HARDWARE_VISUALIZATION.md
- AGENT_HANDOFF.md

Hardware assets are located at:

assets/hardware/mbed_lpc1768/

Available assets include:

- board_product_shot.png
- board_dip_pinout.png
- board_mcu_assignments.png
- board_mapping.json
- board_schematic.pdf
- board_schematic.txt
- schematic_page_1.png
- schematic_page_2.png
- schematic_page_3.png

Important asset clarification:

- board_dip_pinout.png is the Ethernet PHY schematic page.
- board_mcu_assignments.png is the DIP Pinout schematic page.
- These two files are not interchangeable.
- board_product_shot.png must be inspected before treating it as a
  usable top-view board photograph.
- Schematic images are reference material, not photographs of the board.

Do not rename or reinterpret an asset based only on its filename.

## 3. Main Visualization Layout

Create or complete a dedicated Hardware / Board Visualization page
inside the existing Flutter application.

The page should contain the following logical areas:

1. Board visualization area.
2. GPIO / DIP pin information.
3. Onboard LED status.
4. Simulation controls or a clear link to the existing simulation controls.
5. UART1 / ESP8266 serial communication panel.
6. Backend connection and simulation status.

Use the existing application theme, navigation, and reusable widgets.
Do not create a second application shell or duplicate navigation.

Suggested responsive layout:

- Desktop: board visualization as the main area, with GPIO and
  peripheral panels alongside or below it.
- Narrow screens: vertically stacked panels.
- The board image must preserve its aspect ratio.
- The user must be able to inspect the board without the image being
  stretched or distorted.

Use Flutter-native widgets. A Stack over an appropriately scaled image
is suitable for drawing state indicators and pin markers.

InteractiveViewer may be used for zooming and panning when necessary.
Do not make normal page navigation or basic controls depend on zoom.

## 4. Board Image and Overlay Coordinate System

The board photograph is the visual background.
All overlay positions must be measured from the actual image selected
for the final board view.

Do not invent pixel coordinates.

For every overlay element, store normalized coordinates:

- x: horizontal position in the range 0.0 to 1.0
- y: vertical position in the range 0.0 to 1.0

Coordinates are relative to the displayed image content, not the
entire screen or the surrounding Flutter layout.

Recommended conceptual data structure:

- id
- label
- normalizedX
- normalizedY
- elementType
- associated GPIO or hardware identifier
- whether the element is interactive

The implementation may use Dart models, JSON, or another simple
maintainable representation.

Requirements:

1. Inspect the source image dimensions.
2. Determine whether the image shows the actual board from a useful angle.
3. Identify the board's visible orientation.
4. Measure overlay positions from the actual image.
5. Keep overlays aligned when the widget is resized.
6. Keep overlays aligned when the user zooms or pans.
7. Do not place an indicator on a schematic image and describe it as
   being on the physical board.
8. If no suitable board photograph is available, report this clearly
   and keep the visualization architecture ready for a replacement image.

Do not use arbitrary timer-driven movement or decorative blinking.

## 5. Onboard LEDs

The board has four onboard LEDs.

Verified GPIO assignments:

| LED | GPIO |
|-----|------|
| LED-1 | P1.18 |
| LED-2 | P1.20 |
| LED-3 | P1.21 |
| LED-4 | P1.23 |

The MCU package pin numbers are not DIP header pin numbers.

The backend snapshot is the source of truth for the LED output state.

Expected behavior:

1. Read the current LED output values from the backend state.
2. Associate each LED with its verified GPIO assignment.
3. Update the LED indicator when a new backend state is received.
4. Show a distinct visual representation for output 0 and output 1.
5. Show unknown/unavailable state when the backend cannot provide it.
6. Do not create a local animation that changes LED state independently
   of the backend.

Important electrical limitation:

The active electrical polarity of the onboard LEDs has not been verified.

Therefore:

- Do not assume GPIO HIGH means physically ON.
- Do not assume GPIO LOW means physically ON.
- Do not label the output as a confirmed physical ON/OFF state.
- Prefer labels such as "GPIO output: 1" and "GPIO output: 0".
- If the backend reports `on: null`, preserve the unknown state.

The LED display must distinguish simulated GPIO output from verified
physical LED illumination.

## 6. DIP Pin Visualization

The following DIP header GPIO mappings have been verified:

| DIP pin | GPIO |
|---------|------|
| 5 | P0.9 |
| 6 | P0.8 |
| 7 | P0.7 |
| 8 | P0.6 |
| 9 | P0.0 |
| 10 | P0.1 |
| 11 | P0.18 |
| 12 | P0.17 |
| 13 | P0.15 |
| 14 | P0.16 |
| 15 | P0.23 |
| 16 | P0.24 |
| 17 | P0.25 |
| 18 | P0.26 |
| 19 | P1.30 |
| 20 | P1.31 |
| 21 | P2.5 |
| 22 | P2.4 |
| 23 | P2.3 |
| 24 | P2.2 |
| 25 | P2.1 |
| 26 | P2.0 |
| 27 | P0.11 |
| 28 | P0.10 |
| 29 | P0.5 |
| 30 | P0.4 |

DIP pins 1-4 and 31-40 are not verified in the current mapping.
Do not invent GPIO assignments for these pins.

The visualization must:

- Show the DIP pin number.
- Show the GPIO name only when verified.
- Distinguish verified GPIO pins from unknown/unmapped pins.
- Avoid presenting unknown pins as usable GPIO.
- Display relevant information when a pin is selected.
- Keep the selected pin visually distinguishable.
- Avoid suggesting that clicking a pin changes the real board electrically.

If the actual physical header is not visible in the selected image,
show the pinout in a separate clearly labeled pinout panel rather than
drawing misleading markers over the board photograph.

## 7. Pin Selection and GPIO Information

Selecting a verified pin should show an information panel containing:

- DIP pin number
- GPIO port and pin
- Current direction, if available
- Current output/latch value, if available
- Current sampled input value, if available
- Whether the pin is supported by the current backend model

The information must be derived from the backend state or the verified
hardware mapping.

If a value is unavailable, show "Unavailable" or "Not implemented".
Do not fabricate a value.

Pin selection is initially an inspection interaction.

Do not add a GPIO control action unless the backend exposes a verified
and tested API operation for that action.

If a pin-control action is implemented later:

1. Send the operation to the backend.
2. Wait for the backend response.
3. Refresh the state.
4. Render the returned state.
5. Display errors without pretending the operation succeeded.

## 8. GPIO State and Backend Synchronization

The backend is authoritative.

Flutter must not maintain an independent simulated GPIO state.

The Flutter application should:

1. Start the backend as a child process where supported.
2. Set `LPC_BOARD_MODEL=om11043` for the backend process.
3. Wait for the backend info endpoint before enabling simulation features.
4. Read `/api/info` to identify the active board and backend.
5. Read `/api/state` to obtain the current state.
6. Refresh state after relevant operations.
7. Handle HTTP errors and backend termination.
8. Avoid blocking the Flutter UI while requests are running.
9. Stop the child process on application shutdown where supported.

Default backend address:

- Host: 127.0.0.1
- Port: 8765

Relevant routes to inspect:

- GET /api/info
- GET /api/state
- GET /api/examples/<name>
- POST /api/compile
- POST /api/firmware
- POST /api/control
- POST /api/debug
- POST /api/physical
- POST /api/check
- POST /api/uart/receive
- POST /api/uart/transmit/read

Inspect the actual route handlers and JSON structures before writing
Dart response models.

Do not assume that a field exists just because it is described in this
document. Handle optional or missing fields safely.

The UI must clearly distinguish:

- Backend disconnected
- Backend starting
- Backend ready
- Firmware not loaded
- Firmware loaded
- Simulation running
- Simulation paused
- Simulation stopped
- Backend error

Use actual backend state where available. Do not infer a running state
from a local button press alone.

## 9. UART1 and ESP8266 Panel

UART1 is available in the backend.

Verified UART1 pins:

| Signal | GPIO | DIP pin |
|--------|------|---------|
| UART1 TX | P0.15 | 13 |
| UART1 RX | P0.16 | 14 |

UART1 configuration and behavior are implemented in the backend.

Relevant routes:

- POST /api/uart/receive
- POST /api/uart/transmit/read

The UART panel should provide:

- UART1 status
- TX and RX pin information
- Baud rate status as reported by the backend.
- Baud rate is configured by firmware through UART divisor registers; do not invent a Flutter/API baud-rate setter.
- Input field or terminal-style area for serial data
- Send operation
- Received data display
- Clear distinction between transmitted and received data
- Error and unsupported-state reporting

ESP8266 wiring reference:

- MCU UART1 TX / P0.15 -> ESP8266 RX
- MCU UART1 RX / P0.16 <- ESP8266 TX
- Common ground
- 3.3V logic compatibility

This is a UART communication interface only.

Do not claim to implement:

- Wi-Fi access point simulation
- Internet connectivity
- TCP/IP network simulation
- ESP8266 firmware execution
- Wireless signal visualization

The assignment requiring UART communication with ESP8266 at 255000 baud
must be treated as a serial communication exercise, not a Wi-Fi simulator.

The UART panel must use the backend's actual supported behavior.
Inspect request and response schemas before connecting Flutter controls.

## 10. External GPIO Components

External LED or other component visualization must not be presented as
functional unless the backend supports the corresponding connection
and behavior.

The current OM11043 board model does not provide the ALS trainer's
jumper, wire, LCD, seven-segment display, potentiometer, or switch model.

Do not display ALS-specific peripherals as OM11043 hardware.

If external GPIO wiring is added later:

- Use an explicit supported connection model.
- Validate GPIO pin selection.
- Reflect the actual backend state.
- Clearly label any purely visual wiring representation.
- Do not claim electrical simulation without an implemented model.

## 11. Unsupported Peripheral Handling

The following features must not be advertised as working on OM11043
unless their backend implementation is inspected, completed, and tested:

- ADC input simulation
- PWM output simulation
- Ethernet network simulation
- Wi-Fi simulation
- Bluetooth simulation
- External electrical circuit simulation

UART1 serial communication is supported as described above.

The upstream backend has ALS-specific behavior for some `physical`
and `check` operations. These operations may reject unsupported
OM11043 behavior.

Show a useful unsupported-feature message instead of silently
falling back to ALS behavior.

## 12. Visual Design and Interaction Quality

Use a clean technical laboratory interface.

Recommended visual hierarchy:

1. Board name and backend status.
2. Large board visualization.
3. LED and GPIO state.
4. Selected pin details.
5. UART1 panel.
6. Simulation controls and diagnostics.

Requirements:

- Reuse the current Flutter theme.
- Keep labels readable at normal desktop scale.
- Provide tooltips or detail panels for small pin targets.
- Use accessible tap/click targets.
- Support keyboard navigation where practical.
- Avoid unnecessary animation.
- Use consistent colors for state categories.
- Do not use color as the only way to communicate state.
- Provide text labels for active, inactive, unknown, and unsupported states.
- Avoid decorative controls that do not perform a real action.

## 13. Error Handling

The UI must handle:

- Backend process cannot start.
- Backend is not ready.
- Wrong board model is active.
- HTTP request timeout.
- Invalid response.
- Firmware compile failure.
- Firmware load failure.
- Simulation runtime error.
- UART communication error.
- Unsupported peripheral operation.

Show meaningful messages and preserve the ability to retry where possible.

Never show a success state before the backend confirms success.

## 14. Implementation Order

Follow this order to avoid building a disconnected visualization:

1. Inspect the existing Flutter navigation and hardware page.
2. Inspect `/api/info` and `/api/state` responses for OM11043.
3. Implement backend process lifecycle and HTTP service.
4. Implement typed state models for the fields actually returned.
5. Display the correct board identity and backend status.
6. Display the board image with responsive scaling.
7. Measure and implement LED overlay positions.
8. Implement verified DIP pin selection and detail display.
9. Implement backend-driven LED/GPIO updates.
10. Implement UART1 panel.
11. Add graceful unsupported-feature states.
12. Run Flutter tests and backend tests.
13. Verify the complete workflow manually.

Do not start by implementing all peripherals at once.

## 15. Acceptance Tests

The implementation is not complete until these checks pass:

### Board identity
- Backend reports OM11043.
- Flutter displays mbed NXP LPC1768 OM11043.
- ALS-specific board components are not shown as OM11043 components.

### Board image
- Image aspect ratio is preserved.
- Overlays remain aligned after resizing.
- Zoom/pan does not detach overlays from their corresponding board locations.
- No schematic is presented as a physical board photograph.

### LEDs
- Four onboard LED assignments are correct.
- Displayed GPIO output values match backend state.
- A backend state change updates the UI.
- Unknown physical active polarity is not presented as confirmed ON/OFF.

### DIP pins
- Verified DIP mappings match HARDWARE_MAPPING.md.
- Unknown pins are not assigned invented GPIO names.
- Selecting a pin shows the correct information.
- Selection does not claim to alter physical hardware.

### Backend
- Backend startup and failure states are handled.
- State refresh does not block the UI.
- Flutter does not invent local GPIO values.
- The backend process is cleaned up where supported.

### UART1
- TX and RX pin labels are correct.
- UART data is sent through the backend API.
- Received data is displayed from backend output.
- Unsupported ESP8266 network features are not claimed.

### Regression
- Existing Flutter tests pass.
- Flutter analysis has no new errors.
- Existing backend tests continue to pass.
- OM11043-specific tests pass.

## 16. Final Reporting

At completion, report:

- Which UI pages were modified or added.
- Which backend routes are connected.
- Which visual overlays were calibrated.
- Which hardware interactions are implemented.
- Which features remain unsupported.
- Flutter test and analysis results.
- Backend test results.
- Any assumptions or hardware details that still require verification.

Do not mark an item complete merely because its UI has been drawn.
A feature is complete only when its behavior is connected to the backend
and validated.
