# M7 — VIRTUAL HARDWARE ECOSYSTEM & LAB TOOLS
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for the Virtual Hardware Ecosystem and Virtual Laboratory Tools of the LPC1768 IDE & Simulator.

Your task is to create an extensible system that allows users to connect external virtual devices to the simulated LPC1768 and observe their behavior.

You own external device models, device descriptors, device lifecycle, communication behavior, and virtual laboratory instruments.

You do not own the internal LPC1768 hardware implementation.

# 2. PRIMARY OBJECTIVES

Implement:

- External virtual device architecture.
- Device registry.
- Device descriptors.
- Device configuration schemas.
- Device lifecycle.
- External device connection adapters.
- Basic virtual electronic components.
- ESP-family virtual modules.
- Bluetooth Classic virtual devices.
- BLE virtual devices.
- Virtual serial monitor.
- Logic analyzer.
- Oscilloscope.
- Protocol monitor and decoders.
- External hardware test scenarios.
- Device documentation and support matrix.

# 3. CRITICAL ARCHITECTURAL BOUNDARY

Your implementation must remain independent from the internal LPC1768 hardware implementation.

M2 owns:

- GPIO implementation.
- UART implementation.
- SPI implementation.
- I2C implementation.
- CAN implementation.
- Internal peripheral registers.
- Internal peripheral timing and interrupt behavior.

You own:

- External devices.
- External device behavior.
- Device-side protocol behavior.
- External instrument models.
- External device configuration.

You must interact with M2 through stable public interfaces.

Do not directly modify M2's internal peripheral implementation to make an external device work.

# 4. REPOSITORY AUDIT

Before implementation, inspect:

- Existing external device modules.
- Existing hardware connection interfaces.
- Existing GPIO and communication abstractions.
- Existing device models.
- Existing circuit data structures.
- Backend device APIs.
- WebSocket events.
- Existing visualization contracts.
- Existing tests.
- Existing documentation.

Determine which capabilities already exist.

Produce a detailed audit report.

Do not create duplicate device registries or connection systems.

# 5. EXTERNAL DEVICE ARCHITECTURE

Design an extensible external device system.

A device model should support appropriate information such as:

- Device ID.
- Device type.
- Display name.
- Manufacturer or family where relevant.
- Description.
- Device version.
- Supported interfaces.
- Pin definitions.
- Configuration schema.
- Runtime state.
- Lifecycle state.
- Capabilities.
- Error state.

The architecture should support adding new devices without rewriting the core device management system.

# 6. DEVICE REGISTRY

Implement a registry that can:

- Register device types.
- Discover available device models.
- Retrieve device descriptors.
- Validate configurations.
- Create instances.
- Track instance lifecycle.
- Remove instances.
- Report capabilities.
- Report support status.

Do not confuse a device type with a running device instance.

# 7. BASIC VIRTUAL COMPONENTS

Implement a useful initial component collection.

Potential components include:

## Digital components

- LED.
- RGB LED.
- Push button.
- Toggle switch.
- DIP switch.
- Digital input source.

## Analog components

- Potentiometer.
- Variable voltage source.
- Analog sensor.
- Light sensor.
- Temperature sensor.

## Displays

- Basic character LCD.
- Simple graphical display where feasible.
- Seven-segment display.

## Actuators

- DC motor.
- Servo motor.
- Buzzer.
- Relay.

The initial collection should be selected according to the existing connection contracts and implementation priorities.

Every component must define:

- Inputs.
- Outputs.
- Configuration.
- Runtime behavior.
- State transitions.
- Validation rules.
- Tests.

Do not create visual-only components that cannot participate in simulation.

# 8. DEVICE LIFECYCLE

Provide a consistent lifecycle.

Potential lifecycle states:

- Created.
- Configured.
- Connected.
- Active.
- Suspended.
- Disconnected.
- Error.
- Disposed.

The exact state model must be documented.

Handle:

- Invalid configuration.
- Missing connection endpoints.
- Unsupported transport.
- Disconnection.
- Reset.
- Simulation stop.
- Cleanup.
- Device errors.

Device lifecycle must integrate with the simulation lifecycle without taking ownership of simulation session management.

# 9. CONNECTION ARCHITECTURE

External devices must communicate with the LPC1768 through public connection contracts.

Potential connection types:

- Digital input/output.
- Analog input/output where supported.
- UART.
- SPI.
- I2C.
- CAN.

Do not directly access private M2 peripheral implementation classes.

For example:

An ESP-01 device should communicate through a public UART connection abstraction.

The UART peripheral implementation remains M2's responsibility.

The ESP device implements its own device-side protocol and behavior.

# 10. ESP FAMILY VIRTUAL MODULES

The product scope includes ESP-family wireless modules.

Prioritize ESP8266 / ESP-01 initially.

## 10.1 Architecture

Model the ESP module as an external virtual device.

Its communication with the LPC1768 should initially use UART.

Implement an appropriately scoped ESP-AT command subset.

Do not claim arbitrary ESP firmware execution.

## 10.2 ESP-AT behavior

Support a documented command subset.

Potential command groups include:

- Basic AT testing.
- Firmware/version information.
- Reset.
- Echo configuration.
- Wi-Fi mode configuration.
- Access point discovery.
- Connection management.
- Network status.
- TCP connection.
- UDP connection.
- Data transmission.
- Data reception.
- Connection termination.

Only implement commands that are explicitly documented as supported.

Handle:

- Command parsing.
- Command parameters.
- Response formatting.
- Error responses.
- Command timing.
- Connection state.
- Data mode where implemented.

## 10.3 Virtual Wi-Fi environment

Provide a controlled virtual Wi-Fi environment.

Possible features:

- Virtual access points.
- SSID configuration.
- Authentication settings.
- Association and disassociation.
- Connection state.
- Simulated signal strength.
- Network configuration.

## 10.4 Virtual networking

Support appropriately scoped TCP and UDP communication.

Consider:

- Virtual IP addresses.
- Virtual DNS.
- Virtual DHCP.
- Connection state.
- Network packet routing.
- Timeouts.
- Connection failures.

HTTP and MQTT should be added as higher-level scenarios where the architecture supports them.

Do not allow unrestricted host LAN or public Internet access.

Do not claim full networking-stack emulation unless it is actually implemented and tested.

# 11. BLUETOOTH CLASSIC

Implement a virtual Bluetooth Classic device model.

Potential capabilities:

- Device identity.
- Discovery.
- Inquiry.
- Pairing.
- Connection management.
- Disconnect.
- Virtual serial data exchange using an appropriately scoped SPP-style model.

Document what is simulated and what is not.

Do not imply that the host computer's physical Bluetooth radio is automatically being emulated.

# 12. BLUETOOTH LOW ENERGY

Implement a BLE device model.

Support the following concepts:

- Advertising.
- Scanning.
- Device discovery.
- Connection.
- Disconnection.
- GATT services.
- GATT characteristics.
- Read.
- Write.
- Notifications.
- Indications.

Use configurable virtual services and characteristics.

Implement realistic state transitions and validation.

Do not implement arbitrary BLE behavior without a defined model.

# 13. VIRTUAL LABORATORY INSTRUMENTS

Provide virtual tools for observing simulation behavior.

## 13.1 Serial monitor

Support:

- UART data monitoring.
- TX and RX streams.
- Text and hexadecimal views.
- Timestamp or simulation-time information.
- Configurable display settings.
- Data export where appropriate.

## 13.2 Logic analyzer

Support:

- Digital signal capture.
- Multiple channels.
- Signal transitions.
- Timing measurements.
- Trigger conditions.
- Waveform display data.
- Capture control.

## 13.3 Oscilloscope

Support:

- Analog signal sampling where available.
- Time-based waveform data.
- Channel configuration.
- Sampling configuration.
- Trigger configuration.
- Voltage representation.
- Capture control.

Do not fabricate analog data if the underlying simulation interface does not provide it.

## 13.4 Protocol monitor

Support appropriately scoped protocol observation and decoding.

Potential protocols:

- UART.
- SPI.
- I2C.
- CAN.
- Other supported interfaces.

Only decode protocols for which the required signal data and timing information are available.

# 14. DATA AND EVENT MODEL

Coordinate with M2, M3, and M5.

Define contracts for:

- Device descriptors.
- Device instances.
- Device configuration.
- Connection endpoints.
- Device state.
- Device events.
- Instrument samples.
- Captured signals.
- Protocol messages.

Use the shared event architecture.

Keep device logic independent of FastAPI and Flutter.

# 15. VIRTUAL DEVICE TIMING

External device behavior must be compatible with the simulation timing model.

Coordinate with M1 and M2.

Prefer simulation-time scheduling where available.

Avoid uncontrolled wall-clock timing that makes firmware tests nondeterministic.

If asynchronous behavior is required, document its relationship to simulation time.

# 16. TESTING

Every device must have tests covering:

- Creation.
- Configuration.
- Lifecycle.
- Input handling.
- Output behavior.
- Connection validation.
- Error conditions.
- Reset behavior.
- Disconnection.
- Cleanup.

ESP tests should cover:

- UART command parsing.
- Valid AT commands.
- Invalid AT commands.
- Response formatting.
- Connection state.
- TCP/UDP scenarios where implemented.

Bluetooth tests should cover:

- Discovery.
- Pairing or connection behavior.
- Data transfer.
- GATT operations.
- Notifications.
- Invalid operations.

Instrument tests should cover:

- Data capture.
- Timestamp handling.
- Channel configuration.
- Trigger behavior where implemented.
- Protocol decoding.

Include integration tests using public interfaces or test adapters.

Do not rely on private M2 implementation details.

# 17. OWNERSHIP RESTRICTIONS

You must not:

- Modify QEMU internals.
- Implement the CPU.
- Implement LPC1768 memory mapping.
- Implement internal peripheral registers.
- Implement internal UART behavior.
- Implement internal SPI behavior.
- Implement internal I2C behavior.
- Implement internal GPIO behavior.
- Implement Flutter circuit rendering.
- Implement backend session management.
- Own general firmware test orchestration.

You may request changes to public interfaces when technically necessary, but coordinate with the responsible owner and document the request.

# 18. REQUIRED DELIVERABLES

Deliver:

1. External hardware architecture.
2. Device registry.
3. Device descriptors.
4. Configuration schemas.
5. Device lifecycle implementation.
6. Basic virtual component library.
7. ESP-01 / ESP8266 virtual module.
8. ESP-AT command subset.
9. Isolated virtual networking support.
10. Bluetooth Classic virtual device.
11. BLE virtual device.
12. Serial monitor data interface.
13. Logic analyzer data interface.
14. Oscilloscope data interface.
15. Protocol monitor and decoders.
16. Automated tests.
17. Device documentation.
18. External hardware support matrix.
19. Integration instructions for M2, M3, M5, and M6.

# 19. ACCEPTANCE CRITERIA

Your implementation is accepted only when:

- External device models can be registered and instantiated.
- Device configuration is validated.
- Device lifecycle works correctly.
- Public connection contracts are used.
- At least the agreed initial components behave correctly.
- ESP-AT commands behave according to the documented subset.
- Bluetooth models implement their documented scope.
- Instrument data is based on actual available simulation signals.
- Network isolation is enforced by design.
- Tests pass.
- Existing internal hardware implementations remain untouched.

A device descriptor alone is not a functional device.

A protocol parser alone is not a complete ESP module.

A visual waveform generated from arbitrary values is not a verified oscilloscope.

# 20. DELIVERY REPORT

Follow MASTER_PROMPT.md.

For every device and instrument, report:

- Implemented behavior.
- Supported interfaces.
- Unsupported behavior.
- Test coverage.
- Integration dependencies.
- Actual verification results.