# M3 — PYTHON BACKEND & FASTAPI
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for the Python backend of the LPC1768 IDE & Simulator.

The backend connects the Flutter application to the simulation engine, hardware services, toolchain, circuit models, and virtual hardware ecosystem.

Your responsibility is to provide a clean, reliable, and documented application service layer.

# 2. PRIMARY OBJECTIVES

Implement and maintain:

- FastAPI application.
- REST API.
- WebSocket communication.
- Simulation session management.
- Service orchestration.
- Backend data models.
- Request validation.
- Error handling.
- Backend configuration.
- Integration adapters.
- Backend tests.

# 3. REPOSITORY AUDIT

Inspect:

- Existing FastAPI application.
- API routes.
- Services.
- Simulation adapters.
- Session management.
- WebSocket implementation.
- Data models.
- Configuration.
- Logging.
- Tests.
- Dependency management.
- Existing API documentation.

Identify reusable code and incomplete functionality.

Do not replace the existing backend architecture without justification.

Produce an audit report before modifying files.

# 4. BACKEND ARCHITECTURE

Maintain clear separation between:

- API layer.
- Application services.
- Domain models.
- Infrastructure adapters.
- Simulation integration.
- Hardware integration.
- Device integration.
- Persistence.
- Event delivery.

Follow the existing architecture when it is already suitable.

Do not place business logic directly inside API route handlers.

Avoid tight coupling between FastAPI and QEMU internals.

# 5. SIMULATION SESSION MANAGEMENT

Provide a backend abstraction for simulation sessions.

A session should support:

- Creation.
- Configuration.
- Firmware assignment.
- Initialization.
- Start.
- Pause.
- Resume.
- Reset.
- Stop.
- Status retrieval.
- Cleanup.

Handle invalid state transitions.

Prevent accidental resource leaks.

Ensure that session identifiers are unique and that session ownership and lifecycle are clearly defined.

Do not assume that a session is equivalent to a QEMU process without examining the current architecture.

# 6. REST API

Define versioned and documented APIs for the product.

Expected API areas include:

## Application

- Health status.
- Backend information.
- Supported capabilities.

## Projects

- Create project.
- Open project.
- List projects.
- Update project metadata.
- Validate project configuration.

## Build system

- Submit build request.
- Retrieve build status.
- Retrieve diagnostics.
- Retrieve firmware artifacts.

## Simulation

- Create session.
- Start.
- Pause.
- Resume.
- Reset.
- Stop.
- Get status.

## Hardware

- Retrieve hardware configuration.
- Inspect peripheral state.
- Read supported registers.
- Retrieve hardware events.

## Circuit

- Retrieve circuit.
- Validate circuit.
- Save circuit.
- Apply circuit configuration.

## Virtual devices

- List supported devices.
- Retrieve device descriptors.
- Configure device instances.
- Connect and disconnect devices.
- Retrieve device state.

## Debugging

- Retrieve debug status.
- Control supported debugging operations.
- Retrieve execution events.

These are logical API areas, not mandatory route names.

Inspect existing APIs and avoid duplication.

# 7. WEBSOCKET COMMUNICATION

Provide real-time communication for events that benefit from it.

Examples:

- Simulation state changes.
- CPU execution events.
- Peripheral state changes.
- GPIO changes.
- UART activity.
- External device events.
- Debugging events.
- Build progress where appropriate.

Define:

- Connection lifecycle.
- Subscription model.
- Event schema.
- Event ordering.
- Error reporting.
- Reconnection behavior.
- Session association.

Avoid broadcasting all events to all clients unnecessarily.

# 8. SHARED DATA CONTRACTS

Coordinate with M1, M2, M4, M5, M6, and M7.

Define stable, versioned schemas for:

- Simulation sessions.
- Hardware state.
- Peripheral data.
- Circuit definitions.
- Device descriptors.
- Device instances.
- Build results.
- Debug events.
- WebSocket events.

Use the repository's existing serialization and validation conventions.

Where appropriate, use Pydantic models.

Do not expose internal Python objects directly to Flutter.

# 9. ERROR HANDLING

Define consistent errors for:

- Invalid requests.
- Missing resources.
- Invalid simulation states.
- Engine failures.
- Build failures.
- Hardware errors.
- Device connection failures.
- Protocol errors.
- Timeouts.

Errors must be informative but must not expose sensitive host information.

# 10. CONFIGURATION AND SECURITY

Provide explicit configuration for:

- Backend host and port.
- Runtime directories.
- Temporary files.
- Logging.
- Simulation settings.
- Toolchain paths.
- Network isolation settings.

Do not expose arbitrary host filesystem access through unrestricted API requests.

Validate file paths and external process arguments.

Do not implicitly expose the host network to virtual devices.

# 11. ASYNCHRONOUS OPERATIONS

Use asynchronous operations where they materially improve responsiveness.

Pay attention to:

- Long-running builds.
- Simulation process management.
- WebSocket connections.
- Event streams.
- Resource cleanup.

Do not block the FastAPI event loop with uncontrolled synchronous operations.

# 12. TESTING

Test:

- API routes.
- Request validation.
- Response schemas.
- Session lifecycle.
- Invalid state transitions.
- WebSocket behavior.
- Error handling.
- Service integration.
- Mocked engine adapters.
- Actual integration adapters where available.

Clearly distinguish mock tests from real engine tests.

# 13. OWNERSHIP RESTRICTIONS

You must not:

- Implement QEMU internals.
- Implement LPC1768 peripheral behavior.
- Implement Flutter UI.
- Implement circuit visual rendering.
- Implement compiler internals.
- Implement external device behavior owned by M7.

You provide the backend contracts and integration services required by those modules.

# 14. REQUIRED DELIVERABLES

Deliver:

1. Backend architecture.
2. FastAPI application.
3. REST APIs.
4. WebSocket event system.
5. Session management.
6. Pydantic schemas.
7. Service and adapter layers.
8. Error handling.
9. Configuration system.
10. Automated tests.
11. API documentation.
12. Integration documentation for all relevant members.

# 15. ACCEPTANCE CRITERIA

The backend must:

- Start reliably.
- Expose documented APIs.
- Validate requests.
- Manage simulation sessions correctly.
- Deliver real-time events.
- Handle failures.
- Integrate through stable contracts.
- Pass relevant tests.
- Avoid direct dependencies on frontend internals.

# 16. DELIVERY REPORT

Follow MASTER_PROMPT.md.

Include API examples, WebSocket event examples, and the actual test results.