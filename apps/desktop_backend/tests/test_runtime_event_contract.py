import asyncio
import json
from pathlib import Path

from app.services.simulation_service import SimulationService
from app.validation.schema_validator import SchemaValidator


def test_runtime_events_match_protocol_catalog():
    project_root = Path(__file__).resolve().parents[3]

    catalog_path = project_root / "protocol" / "events" / "events.json"
    with catalog_path.open(encoding="utf-8") as file:
        catalog = json.load(file)

    required_payloads = {
        event["type"]: set(event["payload"])
        for event in catalog["events"]
    }

    validator = SchemaValidator()
    service = SimulationService()
    session = service.create_session()
    session_id = session["session_id"]

    async def generate_events():
        await service.load_firmware(
            session_id,
            "sample_firmware.elf"
        )
        await service.start_simulation(session_id)
        await service.set_gpio_input(session_id, "P0.0", 1)
        await service.stop_simulation(session_id)

    asyncio.run(generate_events())

    events = service.get_session_events(session_id)

    assert events

    event_ids = [event["event_id"] for event in events]
    assert len(event_ids) == len(set(event_ids))

    for event in events:
        validator.validate_event(event)

        assert event["type"] in required_payloads

        actual_fields = set(event["payload"])
        expected_fields = required_payloads[event["type"]]

        assert expected_fields.issubset(actual_fields), (
            f"{event['type']} is missing payload fields: "
            f"{expected_fields - actual_fields}"
        )

        if event["type"] == "FIRMWARE_LOADED":
            validator.validate_firmware(event["payload"]["firmware"])

        if event["type"] == "CPU_STATE_UPDATED":
            validator.validate_cpu_state(event["payload"]["cpu_state"])
