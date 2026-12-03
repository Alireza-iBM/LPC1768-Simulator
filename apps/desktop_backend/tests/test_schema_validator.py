import json
from pathlib import Path

import pytest

from app.validation.schema_validator import SchemaValidator


@pytest.fixture
def validator():
    return SchemaValidator()


@pytest.fixture
def examples_dir():
    return Path(__file__).resolve().parents[3] / "protocol" / "examples"


@pytest.mark.parametrize(
    ("filename", "validate_method"),
    [
        ("session.json", "validate_session"),
        ("cpu_state.json", "validate_cpu_state"),
        ("hardware_state.json", "validate_hardware_state"),
        ("gpio_event.json", "validate_event"),
    ],
)
def test_protocol_examples_are_valid(
    validator, examples_dir, filename, validate_method
):
    data = json.loads(
        (examples_dir / filename).read_text(encoding="utf-8-sig")
    )

    getattr(validator, validate_method)(data)


def test_unknown_schema_raises_error(validator):
    with pytest.raises(ValueError, match="Unknown protocol schema"):
        validator.validate("unknown.schema.json", {})


def test_invalid_session_is_rejected(validator):
    with pytest.raises(ValueError, match="Protocol validation failed"):
        validator.validate_session({"session_id": "invalid"})


def test_fake_engine_hardware_state_matches_protocol(validator):
    from app.adapters.fake_engine_adapter import FakeEngineAdapter

    engine = FakeEngineAdapter(session_id="hardware-test-session")
    state = engine.get_hardware_state()

    validator.validate_hardware_state(state)

    assert state["session_id"] == "hardware-test-session"
    assert state["board"] == "LPC1768"
    assert state["peripherals"] == ["GPIO"]
    assert state["gpio"]["pins"][0]["direction"] == "unknown"


def test_fake_engine_gpio_input_updates_hardware_state(validator):
    from app.adapters.fake_engine_adapter import FakeEngineAdapter

    engine = FakeEngineAdapter(session_id="gpio-test-session")
    result = engine.set_gpio_input("P2.10", 1)

    assert result["success"] is True

    state = engine.get_hardware_state()
    validator.validate_hardware_state(state)

    pin = next(
        item for item in state["gpio"]["pins"]
        if item["port"] == 2 and item["pin"] == 10
    )

    assert pin["direction"] == "input"
    assert pin["level"] == 1
