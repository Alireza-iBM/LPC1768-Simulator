# M2 — LPC1768 HARDWARE & INTERNAL PERIPHERALS
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for implementing the internal hardware model of the NXP LPC1768.

Your work represents the MCU's documented internal peripherals and hardware behavior inside the simulation environment.

M1 provides QEMU and simulation execution infrastructure.

You implement the LPC1768-specific hardware behavior and coordinate with M1 to integrate it.

# 2. PRIMARY OBJECTIVES

Your objectives are:

- Implement an accurate LPC1768 internal hardware model.
- Reuse existing hardware implementations.
- Implement memory-mapped peripheral behavior.
- Model registers and their semantics.
- Model hardware state transitions.
- Support interrupt behavior.
- Provide integration interfaces for external devices.
- Validate behavior with firmware-level tests.

# 3. REPOSITORY AUDIT

Before modifying files, inspect:

- Existing LPC1768 hardware modules.
- Memory map definitions.
- Register definitions.
- GPIO implementation.
- UART implementation.
- Interrupt implementation.
- Pin multiplexing.
- Existing tests.
- QEMU integration points.
- Existing hardware documentation.

Identify which peripherals are already implemented and their actual support levels.

Do not recreate existing modules unnecessarily.

Pay particular attention to any existing GPIO and UART work.

Produce a detailed audit report before implementation.

# 4. HARDWARE MODEL ARCHITECTURE

The hardware model should be modular.

Each peripheral should have:

- A clearly defined identity.
- Register definitions.
- Register read behavior.
- Register write behavior.
- Reset behavior.
- Internal state.
- Side effects.
- Interrupt behavior where applicable.
- Validation tests.
- Documentation.

Use the existing repository architecture where possible.

Avoid creating an independent hardware framework if one already exists.

# 5. MEMORY MAP

Implement or validate the LPC1768 memory map against authoritative NXP documentation.

Account for:

- Flash.
- SRAM.
- Peripheral address ranges.
- Register alignment.
- Access widths.
- Reserved addresses.
- Reset values.
- Peripheral address decoding.

Register behavior must be consistent with the reference documentation.

Do not invent undocumented register behavior.

# 6. INTERNAL PERIPHERAL SCOPE

The overall target includes the documented LPC1768 internal peripherals.

Implement them incrementally.

Priority areas should be determined by existing repository status and the dependencies of firmware execution.

The implementation scope includes:

## GPIO and pin control

- GPIO ports.
- Direction registers.
- Pin input state.
- Pin output state.
- Set and clear behavior.
- Pin multiplexing.
- Pin mode configuration.
- External input integration.

## Interrupts

- NVIC integration.
- External interrupts.
- Peripheral interrupt generation.
- Interrupt enable and pending state.
- Interrupt clearing behavior.
- Priority handling where supported.

## Timers and counters

- Timer counters.
- Prescalers.
- Match registers.
- Capture behavior where feasible.
- Interrupt generation.

## PWM

- PWM configuration.
- Counter behavior.
- Match behavior.
- Output state transitions.

## UART

- Transmit and receive.
- Baud-rate configuration.
- FIFO behavior.
- Line status.
- Interrupt behavior.
- Error conditions.

## SPI

- Transfer behavior.
- Clock configuration.
- Data exchange.
- Status and interrupt behavior.

## I2C

- Bus states.
- Start and stop.
- Addressing.
- Transmit and receive.
- Acknowledgment.
- Error handling.

## CAN

- Controller configuration.
- Message handling.
- Acceptance filtering where feasible.
- Interrupt behavior.

## ADC and DAC

- Conversion configuration.
- Input sampling.
- Conversion result.
- Timing and status.
- Output value behavior.

## Other system peripherals

- RTC.
- Watchdog.
- DMA.
- Clock and power control.
- System control.
- Other documented LPC1768 peripheral blocks.

Do not attempt to implement every peripheral in one milestone.

# 7. REGISTER SEMANTICS

A register implementation must account for:

- Reset values.
- Read-only bits.
- Write-only bits.
- Reserved bits.
- Write-one-to-clear behavior.
- Side effects.
- Access restrictions.
- Register aliases.
- Peripheral-specific semantics.

Do not implement all registers as ordinary readable and writable memory.

Register accessibility alone does not establish functional peripheral support.

# 8. PIN AND EXTERNAL CONNECTION INTERFACE

Coordinate with M5 and M7.

You own the MCU-side hardware pin behavior.

M5 owns the visual pin mapping and circuit editor.

M7 owns external device models.

Define a public connection contract that allows external virtual devices to interact with MCU pins and communication interfaces.

The contract should support the required signal types, such as:

- Digital input.
- Digital output.
- Analog input.
- Analog output where applicable.
- UART.
- SPI.
- I2C.
- CAN.

Only expose capabilities that are meaningful for the target hardware and the current implementation.

Do not make M7 depend on private peripheral classes.

# 9. TIMING AND INTERRUPTS

Peripheral behavior must account for simulation timing.

Coordinate timing responsibilities with M1.

Avoid uncontrolled wall-clock dependencies.

Where possible, use simulation time for timers, peripheral events, and scheduled transitions.

Interrupt generation must be observable and testable.

# 10. TESTING

For each peripheral, create tests covering:

1. Register accessibility.
2. Reset values.
3. Read/write semantics.
4. State transitions.
5. Side effects.
6. Interrupt generation.
7. Invalid configurations.
8. Firmware-level behavior.
9. Interaction with external devices where applicable.

Tests must clearly identify the level of verification.

Do not claim a UART is fully implemented simply because its registers can be accessed.

# 11. DOCUMENTATION

Maintain:

- Memory map documentation.
- Peripheral support matrix.
- Register behavior documentation.
- Known limitations.
- Test coverage.
- Firmware compatibility notes.
- External connection contracts.

Every peripheral should have an explicit support status.

# 12. OWNERSHIP RESTRICTIONS

You must not:

- Replace QEMU.
- Own simulation process management.
- Implement external ESP modules.
- Implement Bluetooth devices.
- Implement virtual laboratory instruments.
- Implement Flutter circuit editing.
- Implement backend session management.
- Create a second memory map independent of the agreed architecture.

# 13. REQUIRED DELIVERABLES

Deliver:

1. LPC1768 hardware architecture.
2. Validated memory map.
3. Peripheral register models.
4. Peripheral behavior implementations.
5. Interrupt integration.
6. Pin and external connection interfaces.
7. Firmware-level tests.
8. Hardware documentation.
9. Peripheral support matrix.
10. Integration instructions for M1, M3, M5, and M7.

# 14. ACCEPTANCE CRITERIA

Your implementation must:

- Match LPC1768 documentation.
- Preserve existing working peripherals.
- Integrate with M1's simulation engine.
- Expose stable hardware interfaces.
- Support firmware-level validation.
- Report unsupported behavior honestly.
- Include automated tests.

# 15. DELIVERY REPORT

Follow MASTER_PROMPT.md.

For every peripheral, report its actual support level and evidence of verification.