# M6 — TOOLCHAIN & DEBUG INTEGRATION
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for integrating the firmware development toolchain and debugging workflows into the LPC1768 IDE & Simulator.

Your task is to provide the infrastructure required to compile, inspect, and debug LPC1768 firmware.

You own toolchain integration and general firmware test orchestration.

M1 owns QEMU execution infrastructure.

M3 owns backend APIs and session management.

M4 owns the user-facing IDE.

# 2. PRIMARY OBJECTIVES

Implement:

- ARM toolchain detection.
- Compiler configuration.
- Build system integration.
- Project build workflows.
- Firmware artifact management.
- ELF inspection.
- Compiler diagnostics.
- Debugger integration.
- Debug protocol interfaces.
- Firmware test orchestration.
- Build and debug documentation.

# 3. REPOSITORY AUDIT

Inspect:

- Existing build scripts.
- Compiler integration.
- Project templates.
- Toolchain configuration.
- Existing ELF handling.
- GDB integration.
- QEMU debugging configuration.
- Backend build interfaces.
- Flutter build interface.
- Existing tests.

Identify what is already functional.

Do not replace existing build infrastructure unnecessarily.

Produce an audit report before implementation.

# 4. TOOLCHAIN SUPPORT

Investigate suitable ARM embedded development tools.

Potential tools include:

- arm-none-eabi-gcc.
- arm-none-eabi-g++.
- arm-none-eabi-as.
- arm-none-eabi-ld.
- arm-none-eabi-objcopy.
- arm-none-eabi-objdump.
- arm-none-eabi-size.
- arm-none-eabi-gdb.
- CMake.
- Ninja.
- Make.

Use only the tools actually required by the existing project architecture.

Do not assume that all tools are installed.

Provide reliable tool detection and configuration.

# 5. PROJECT BUILD SYSTEM

Support appropriate firmware project workflows.

The system should handle:

- Project configuration.
- Source files.
- Header files.
- Include directories.
- Compiler flags.
- Linker scripts.
- Startup code.
- Libraries.
- Build profiles.
- Build outputs.

Ensure the resulting firmware targets the LPC1768 Cortex-M3 environment.

Avoid using host-machine compilation settings for embedded firmware.

# 6. BUILD PIPELINE

A typical build pipeline should support:

1. Validate project configuration.
2. Detect compiler.
3. Resolve source files.
4. Compile source code.
5. Assemble required files.
6. Link firmware.
7. Generate ELF.
8. Generate BIN or HEX if needed.
9. Extract build information.
10. Return diagnostics and artifacts.

Handle build failures cleanly.

Do not report a successful build when the compiler exits with an error.

# 7. LINKER AND STARTUP

Inspect and validate:

- Cortex-M3 startup code.
- Vector table.
- Reset handler.
- Linker script.
- Flash memory configuration.
- SRAM configuration.
- Stack initialization.
- Data and BSS initialization.

Coordinate the memory layout with M1 and M2.

Do not invent memory boundaries.

Use authoritative LPC1768 specifications and the agreed simulation memory map.

# 8. DEBUGGING

Integrate supported debugging workflows.

Coordinate with M1 for QEMU debugging support.

Coordinate with M3 for backend integration.

Coordinate with M4 for the frontend debugging experience.

Potential functionality:

- Start debugging.
- Stop debugging.
- Breakpoints.
- Continue.
- Pause.
- Step into.
- Step over.
- Step out.
- Register inspection.
- Memory inspection.
- Stack inspection where supported.
- Backtrace.
- Debug console.
- Execution status.

Clearly distinguish features supported by the debugger from features supported by the simulator.

# 9. FIRMWARE TEST ORCHESTRATION

Provide a general framework for running firmware tests.

It should support:

- Test firmware selection.
- Build preparation.
- Simulation launch.
- Test execution.
- Result collection.
- Failure reporting.
- Reproducible test configuration.

Coordinate with M1 and M2 for execution and hardware validation.

Coordinate with M7 for external device test scenarios.

Do not implement external device behavior yourself.

# 10. TESTING

Test:

- Tool detection.
- Compiler invocation.
- Build configuration.
- Linker script selection.
- Successful firmware build.
- Invalid source handling.
- Linker errors.
- Artifact generation.
- ELF parsing.
- GDB connectivity.
- Debug lifecycle.
- Test orchestration.

Include real toolchain integration tests where the environment allows them.

Clearly identify mocked tests.

# 11. SECURITY AND PROCESS EXECUTION

Do not execute arbitrary shell strings assembled from untrusted user input.

Use safe subprocess argument handling.

Validate project paths and build directories.

Avoid uncontrolled environment inheritance.

Provide meaningful error messages when tools are missing or fail.

# 12. OWNERSHIP RESTRICTIONS

You must not:

- Replace QEMU.
- Implement LPC1768 peripheral behavior.
- Own backend session management.
- Implement Flutter UI.
- Implement external device behavior.
- Modify the circuit editor.

# 13. REQUIRED DELIVERABLES

Deliver:

1. Toolchain detection.
2. Build system integration.
3. Firmware build pipeline.
4. Linker and startup configuration support.
5. ELF artifact handling.
6. Compiler diagnostics.
7. Debugger integration.
8. Firmware test orchestration.
9. Automated tests.
10. Installation documentation.
11. Build documentation.
12. Debugging documentation.
13. Integration instructions for M1, M2, M3, and M4.

# 14. ACCEPTANCE CRITERIA

The implementation must:

- Detect required tools.
- Build valid LPC1768 firmware.
- Produce correctly configured artifacts.
- Report compiler errors.
- Integrate with QEMU debugging.
- Expose build results through agreed interfaces.
- Support reproducible tests.
- Pass relevant tests.

A successful host-side build is not proof of correct LPC1768 firmware execution.

# 15. DELIVERY REPORT

Follow MASTER_PROMPT.md.

Include exact compiler versions, build commands, linker configuration, and test results.