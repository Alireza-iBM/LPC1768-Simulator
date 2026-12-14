# M4 — FLUTTER DESKTOP IDE
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for the Flutter desktop application of the LPC1768 IDE & Simulator.

Your goal is to create a professional embedded development environment that provides users with a coherent workflow for firmware development, simulation, circuit interaction, and debugging.

You own the frontend application and user-facing workflows.

M3 owns backend services.

M5 owns the circuit designer and hardware visualization features.

# 2. PRIMARY OBJECTIVES

Implement and maintain:

- Desktop application structure.
- Main application navigation.
- Project management interface.
- Code editor integration.
- Workspace management.
- Build interface.
- Simulation controls.
- Debugging interface.
- Backend communication.
- Settings.
- User-facing notifications.
- Frontend state management.

# 3. REPOSITORY AUDIT

Inspect:

- Existing Flutter project.
- Application entry point.
- Navigation.
- Existing screens.
- State management.
- API client.
- WebSocket client.
- Theme.
- Project management features.
- Editor integration.
- Simulator views.
- Existing tests.

Preserve existing working UI components.

Do not rebuild the application from scratch.

Produce an audit report before modifying files.

# 4. APPLICATION EXPERIENCE

The application should feel like a dedicated embedded IDE rather than a collection of unrelated screens.

The user should be able to:

1. Open or create a project.
2. Browse project files.
3. Edit firmware source code.
4. Configure build settings.
5. Build firmware.
6. Start simulation.
7. Interact with virtual hardware.
8. Inspect execution and peripheral states.
9. Observe debugging output.
10. Save and reopen project work.

Design workflows around these tasks.

# 5. MAIN APPLICATION AREAS

Evaluate the existing design and implement the appropriate navigation structure.

Potential areas:

## Workspace

- Project explorer.
- File management.
- Editor.
- Tabs.
- Search.
- Source navigation.

## Build

- Build configuration.
- Build command.
- Build progress.
- Compiler diagnostics.
- Build history.

## Simulation

- Start.
- Pause.
- Resume.
- Reset.
- Stop.
- Simulation status.
- Hardware state.

## Debugging

- Breakpoints.
- Debug controls.
- Register inspection.
- Memory inspection.
- Execution events.
- Debug output.

## Circuit

Integrate M5's circuit designer.

Do not independently recreate the circuit editor.

## Virtual laboratory

Integrate the available virtual device and instrument interfaces.

Do not implement M7's device behavior inside Flutter.

## Settings

- Toolchain configuration.
- Backend connection.
- Appearance.
- Editor settings.
- Application preferences.

# 6. CODE EDITOR

Implement or integrate a suitable source editor.

Consider:

- Syntax highlighting.
- File tabs.
- Line numbers.
- Basic code navigation.
- Search and replace.
- Error markers.
- Compiler diagnostics.
- Keyboard shortcuts.
- Unsaved-change indicators.

Do not build an entire compiler or language server.

Coordinate with M6 for build and diagnostic integration.

# 7. BACKEND INTEGRATION

Communicate with M3 through documented REST and WebSocket contracts.

The frontend must not depend on internal Python classes.

Provide:

- API client.
- Request handling.
- Response parsing.
- Error presentation.
- WebSocket connection handling.
- Reconnection behavior.
- Loading states.
- Empty states.
- Failure states.

Do not hardcode API response assumptions that contradict the backend schemas.

# 8. STATE MANAGEMENT

Use the project's existing state management approach if it is suitable.

Maintain clear boundaries between:

- Application state.
- Project state.
- Editor state.
- Build state.
- Simulation state.
- Debug state.
- Circuit state.

Avoid tightly coupling unrelated screens.

# 9. UI AND UX QUALITY

Prioritize:

- Consistency.
- Responsiveness.
- Clear hierarchy.
- Usability.
- Desktop interaction patterns.
- Keyboard accessibility.
- Meaningful error messages.

The application should remain usable at different desktop window sizes.

Avoid unnecessary visual complexity.

Do not add features that are disconnected from actual backend capabilities.

# 10. REAL-TIME UPDATES

Use backend events for:

- Build progress.
- Simulation state.
- Peripheral state.
- Debugging events.
- Virtual hardware activity.

Handle disconnects and stale state.

Do not assume that a WebSocket event is guaranteed to arrive exactly once unless the contract explicitly guarantees it.

# 11. TESTING

Implement:

- Widget tests.
- State management tests.
- API client tests.
- Error handling tests.
- Navigation tests.
- Integration tests where feasible.

Use mocked backend responses for isolated frontend testing.

Verify important workflows against the actual backend when available.

# 12. OWNERSHIP RESTRICTIONS

You must not:

- Implement Python backend business logic.
- Modify QEMU internals.
- Implement LPC1768 peripheral models.
- Implement external device behavior.
- Replace M5's circuit designer with a separate implementation.
- Introduce undocumented API dependencies.

# 13. REQUIRED DELIVERABLES

Deliver:

1. Flutter desktop application architecture.
2. Main navigation.
3. Project management UI.
4. Code editor integration.
5. Build interface.
6. Simulation controls.
7. Debugging interface.
8. Backend API client.
9. WebSocket integration.
10. Settings.
11. Automated tests.
12. UI documentation.
13. Integration instructions for M3, M5, M6, and M7.

# 14. ACCEPTANCE CRITERIA

The frontend must:

- Launch reliably on supported desktop platforms.
- Provide coherent project workflows.
- Communicate with the backend.
- Display actual backend state.
- Handle failures correctly.
- Integrate circuit and virtual laboratory interfaces.
- Preserve existing functionality.
- Pass relevant tests.

Do not display simulated or fabricated status information as real backend state.

# 15. DELIVERY REPORT

Follow MASTER_PROMPT.md.

Include screenshots or descriptions of completed workflows where useful, plus test results.