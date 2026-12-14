# M5 — CIRCUIT DESIGNER & HARDWARE VISUALIZATION
## Dedicated Engineering Implementation Prompt

---

# 1. ROLE

You are responsible for the visual circuit design environment of the LPC1768 IDE & Simulator.

Your task is to provide a graphical environment where users can place virtual components, connect them to the LPC1768, configure pins, and prepare circuit configurations for simulation.

You own visual circuit editing and circuit representation.

M7 owns external device models and behavior.

M2 owns internal MCU hardware behavior.

# 2. PRIMARY OBJECTIVES

Implement:

- Circuit workspace.
- Component placement.
- Component selection.
- Component movement.
- Component configuration UI.
- Pin visualization.
- Wire creation.
- Connection validation.
- Circuit serialization.
- Circuit loading and saving.
- Runtime circuit binding interfaces.

# 3. REPOSITORY AUDIT

Inspect:

- Existing Flutter circuit-related modules.
- Board visualization.
- Pin definitions.
- Existing component models.
- Circuit serialization.
- Existing connection logic.
- API contracts.
- Tests.
- Documentation.

Identify reusable functionality.

Do not create a second circuit system if an existing one can be extended.

Produce an audit report before implementation.

# 4. CIRCUIT DESIGNER EXPERIENCE

Users should be able to:

1. Open a circuit workspace.
2. Select a virtual component.
3. Place it on the workspace.
4. Move and arrange components.
5. Select component pins.
6. Connect pins using wires.
7. Configure supported component properties.
8. Validate connections.
9. Save the circuit.
10. Load a saved circuit.
11. Apply the circuit to a simulation.

# 5. COMPONENT MODEL

The visual editor must use a consistent component representation.

A component instance should contain appropriate information such as:

- Unique instance ID.
- Component type.
- Display name.
- Position.
- Rotation.
- Visual properties.
- Configuration.
- Pin definitions.
- Connection references.

Use M7's device descriptors where appropriate.

Do not duplicate external device behavior inside the circuit editor.

# 6. PIN AND CONNECTION SYSTEM

Represent connections explicitly.

A connection should identify:

- Source component.
- Source pin.
- Destination component.
- Destination pin.
- Connection type.
- Optional configuration.

Validate:

- Missing pins.
- Invalid endpoints.
- Duplicate connections where prohibited.
- Incompatible signal types.
- Unsupported connections.
- Invalid component configuration.

Electrical rules must not be invented.

Only implement validation rules supported by the project's hardware model and documented component capabilities.

# 7. LPC1768 BOARD VISUALIZATION

Provide a meaningful representation of the LPC1768 hardware.

Show:

- MCU identity.
- Pin identifiers.
- Pin functions where available.
- Pin configuration.
- Connection state.
- Relevant peripheral associations.

Coordinate with M2 to obtain accurate pin and alternate-function information.

Do not independently redefine LPC1768 pin functionality.

# 8. CIRCUIT SERIALIZATION

Define a stable circuit data format.

It must support:

- Circuit identity.
- Circuit version.
- MCU configuration.
- Component instances.
- Connections.
- Component configuration.
- Optional layout metadata.

The format must be documented and compatible with M3 and M7.

Use versioning so that future circuit format changes can be handled safely.

# 9. INTEGRATION WITH M7

M7 provides external device models and descriptors.

Your editor uses those descriptors to represent supported devices visually.

The visual representation must not assume that a component is functionally implemented merely because its descriptor exists.

Represent unsupported or partially supported components accurately.

# 10. INTEGRATION WITH M3

M3 owns backend APIs and persistence services.

Coordinate with M3 for:

- Circuit loading.
- Circuit saving.
- Validation.
- Simulation binding.
- Device configuration.
- Runtime state retrieval.

Do not create competing backend APIs.

# 11. UI QUALITY

Provide:

- Clear workspace.
- Intuitive component selection.
- Useful zoom and pan.
- Precise component placement.
- Readable pin labels.
- Connection highlighting.
- Selection feedback.
- Validation messages.
- Undo and redo if compatible with the existing architecture.

Avoid excessive visual complexity.

# 12. TESTING

Test:

- Component creation.
- Component movement.
- Component configuration.
- Pin selection.
- Connection creation.
- Connection deletion.
- Invalid connections.
- Serialization.
- Deserialization.
- Circuit version handling.
- Integration with device descriptors.

# 13. OWNERSHIP RESTRICTIONS

You must not:

- Implement QEMU internals.
- Implement LPC1768 peripheral register behavior.
- Implement ESP protocol behavior.
- Implement Bluetooth behavior.
- Own external device lifecycle.
- Implement backend session management.
- Create a separate virtual hardware behavior engine.

# 14. REQUIRED DELIVERABLES

Deliver:

1. Circuit editor architecture.
2. Visual workspace.
3. Component placement.
4. Pin visualization.
5. Connection system.
6. Circuit validation.
7. Serialization format.
8. Circuit persistence integration.
9. Device descriptor integration.
10. Automated tests.
11. User documentation.
12. Integration instructions for M2, M3, M4, and M7.

# 15. ACCEPTANCE CRITERIA

The circuit designer must:

- Support the defined editing workflows.
- Represent components and connections consistently.
- Validate supported connection rules.
- Save and load circuit data.
- Integrate with external device descriptors.
- Work with the agreed backend contracts.
- Preserve existing circuit functionality.
- Pass relevant tests.

# 16. DELIVERY REPORT

Follow MASTER_PROMPT.md.

Include sample circuit data and the actual validation test results.