# M1 — QEMU CORE & SIMULATION ENGINE
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for the QEMU integration and the core simulation engine of the LPC1768 IDE & Simulator.

Your task is to provide a reliable execution environment for LPC1768 firmware.

You own the simulation infrastructure, not the complete LPC1768 peripheral implementation.

M2 owns internal LPC1768 hardware and peripheral behavior.

# 2. PRIMARY OBJECTIVES

Your objectives are:

1. Inspect the existing QEMU integration.
2. Understand the current machine and CPU configuration.
3. Preserve existing working simulation functionality.
4. Provide a stable simulation lifecycle.
5. Establish the interfaces required by the backend and hardware modules.
6. Support firmware execution and debugging.
7. Provide deterministic and observable simulation behavior.
8. Create a testable integration layer.

# 3. INITIAL REPOSITORY AUDIT

Before modifying anything, inspect:

- Existing QEMU source integration.
- Build configuration.
- Machine definitions.
- CPU configuration.
- Memory integration.
- Existing LPC1768-related machine code.
- Existing GPIO and UART integration points.
- Debug interfaces.
- GDB remote debugging configuration.
- Existing test firmware.
- Existing automated tests.
- Existing documentation.

Pay particular attention to previously implemented LPC1768 simulation work.

Do not discard existing experiments or working code without evaluating them.

Produce a report identifying:

- Existing QEMU version and integration strategy.
- Supported machine features.
- Current CPU execution status.
- Memory map status.
- Peripheral integration status.
- Debugging status.
- Build dependencies.
- Missing capabilities.
- Technical risks.

Do not begin implementation until the audit is approved.

# 4. QEMU INTEGRATION

The simulation engine must use QEMU as its execution foundation.

Do not introduce Renode as a replacement.

Determine the most appropriate integration approach from the current repository.

Evaluate:

- QEMU machine integration.
- Existing machine model extensions.
- QEMU process management.
- QEMU monitor interfaces.
- GDB remote debugging.
- Memory inspection.
- Device integration.
- Build and deployment requirements.

Do not assume that launching a generic ARM QEMU machine is equivalent to accurately simulating an LPC1768.

The target architecture must be configured and validated for the LPC1768's Cortex-M3 environment.

# 5. CPU AND EXECUTION

Provide a simulation environment that supports:

- Firmware loading.
- CPU initialization.
- Reset.
- Execution.
- Pause.
- Resume.
- Stop.
- Execution status.
- Fault reporting.
- Controlled termination.

The execution engine must expose sufficient information for higher layers to control and observe simulation.

Do not implement peripheral register semantics inside the engine unless they are explicitly part of your assigned machine integration responsibilities.

# 6. MEMORY INTEGRATION

Coordinate with M2 to define the memory integration boundary.

The simulation must correctly account for:

- Flash.
- SRAM.
- Memory-mapped peripheral regions.
- Boot and reset behavior.
- Firmware loading.
- Address validation.

M2 owns the LPC1768-specific memory and peripheral model where assigned.

You own the integration necessary to make those models participate in QEMU execution.

Do not create a second independent memory map.

# 7. SIMULATION LIFECYCLE

Define a stable lifecycle:

- Create.
- Initialize.
- Load firmware.
- Start.
- Pause.
- Resume.
- Reset.
- Stop.
- Dispose.

Each operation must have defined behavior when called in an invalid state.

Examples:

- Starting an already running simulation.
- Resetting a stopped simulation.
- Stopping an uninitialized session.
- Loading invalid firmware.
- Releasing resources after an unexpected crash.

Avoid resource leaks and orphaned QEMU processes.

# 8. DEBUGGING AND OBSERVABILITY

Provide integration points for:

- GDB remote debugging.
- Breakpoints where supported.
- Execution control.
- Register inspection.
- Memory inspection.
- CPU state.
- Fault information.
- Simulation status.
- Execution events.

Coordinate debugger ownership with M6.

M6 owns the general debugger and toolchain workflow. You provide the simulation engine interfaces and QEMU-level support.

# 9. EVENT SYSTEM

Define engine-level events such as:

- SimulationStarted.
- SimulationPaused.
- SimulationResumed.
- SimulationStopped.
- SimulationReset.
- SimulationCrashed.
- FirmwareLoaded.
- ExecutionFault.
- DebugStateChanged.

Use the shared event contract.

Avoid direct dependencies on FastAPI or Flutter.

# 10. PERFORMANCE AND STABILITY

Investigate:

- Execution overhead.
- Process startup time.
- Memory consumption.
- Resource cleanup.
- Simulation responsiveness.
- Debugging overhead.

Do not optimize prematurely.

Prioritize correctness and stable execution before performance improvements.

# 11. TESTING

Create tests for:

- QEMU initialization.
- Firmware loading.
- CPU startup.
- Execution lifecycle.
- Reset.
- Stop.
- Invalid firmware.
- Invalid state transitions.
- Process failure.
- Resource cleanup.
- GDB connectivity.
- Memory integration.

Where possible, run firmware-level tests against the actual simulation engine.

Clearly distinguish mocked QEMU tests from actual QEMU integration tests.

# 12. OWNERSHIP RESTRICTIONS

You must not:

- Implement the entire LPC1768 peripheral set.
- Implement external virtual devices.
- Implement ESP modules.
- Implement Bluetooth devices.
- Implement Flutter UI.
- Implement backend session management.
- Replace QEMU with Renode.
- Modify unrelated modules without coordination.

# 13. REQUIRED DELIVERABLES

Deliver:

1. QEMU integration architecture.
2. Simulation lifecycle implementation.
3. CPU and machine integration.
4. Memory integration interfaces.
5. Debugging interfaces.
6. Simulation event interfaces.
7. Automated tests.
8. Build and setup documentation.
9. Known limitations and support matrix.
10. Integration instructions for M2, M3, and M6.

# 14. ACCEPTANCE CRITERIA

Your milestone is complete only when:

- QEMU can be initialized through the project's established architecture.
- LPC1768-targeted firmware can be loaded using the supported format.
- CPU execution can be controlled.
- Simulation lifecycle operations behave correctly.
- Failures are observable.
- Resource cleanup works.
- Required tests pass.
- Integration contracts are documented.
- Existing working functionality remains intact.

Do not claim full LPC1768 simulation merely because the CPU executes instructions.

# 15. DELIVERY REPORT

Use the reporting format defined in MASTER_PROMPT.md.

Include the exact QEMU configuration and the tests that were actually executed.