import pytest
from pydantic import ValidationError

from app.sessions.session_manager import SessionManager


def test_update_session_status():
    manager = SessionManager()
    session = manager.create_session()

    updated = manager.update_status(
        session["session_id"],
        "running"
    )

    assert updated is True
    assert manager.get_session(session["session_id"])["status"] == "running"


def test_update_status_for_missing_session():
    manager = SessionManager()

    updated = manager.update_status(
        "non-existent-session",
        "running"
    )

    assert updated is False


def test_update_session_with_invalid_status():
    manager = SessionManager()
    session = manager.create_session()

    with pytest.raises(ValueError):
        manager.update_status(
            session["session_id"],
            "invalid_status"
        )

def test_update_firmware_validates_and_stores_firmware():
    manager = SessionManager()
    session = manager.create_session()

    firmware = {
        "filename": "sample_firmware.elf",
        "format": "elf",
        "architecture": "ARMv7-M",
        "load_status": "loaded",
    }

    updated = manager.update_firmware(session["session_id"], firmware)

    assert updated is True
    assert manager.get_session(session["session_id"])["firmware"] == firmware


def test_update_firmware_rejects_invalid_data_without_overwriting():
    manager = SessionManager()
    session = manager.create_session()

    valid_firmware = {
        "filename": "sample_firmware.elf",
        "format": "elf",
        "architecture": "ARMv7-M",
        "load_status": "loaded",
    }

    manager.update_firmware(session["session_id"], valid_firmware)

    invalid_firmware = {
        "filename": "broken_firmware.elf",
        "format": "hex",
        "architecture": "ARMv7-M",
        "load_status": "loaded",
    }

    with pytest.raises(ValidationError):
        manager.update_firmware(session["session_id"], invalid_firmware)

    assert manager.get_session(session["session_id"])["firmware"] == valid_firmware
