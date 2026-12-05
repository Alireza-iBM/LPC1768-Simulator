import pytest
from fastapi.testclient import TestClient

from app.main import app
from app.api import simulation as simulation_api
from app.api import sessions as sessions_api
from app.services.simulation_service import SimulationService


@pytest.fixture
def client(monkeypatch, tmp_path):
    isolated_service = SimulationService()

    monkeypatch.setattr(
        simulation_api,
        "simulation_service",
        isolated_service
    )

    monkeypatch.setattr(
        sessions_api,
        "simulation_service",
        isolated_service
    )

    monkeypatch.setattr(
        simulation_api,
        "UPLOAD_ROOT",
        tmp_path
    )

    monkeypatch.setattr(
        app.state,
        "simulation_service",
        isolated_service,
        raising=False
    )

    return TestClient(app)


def test_upload_valid_elf_firmware(client):
    created = client.post("/api/v1/sessions")
    session_id = created.json()["session_id"]

    response = client.post(
        f"/api/v1/sessions/{session_id}/firmware",
        files={
            "firmware": (
                "sample.elf",
                b"mock-elf-firmware-content",
                "application/octet-stream"
            )
        }
    )

    assert response.status_code == 200

    firmware = response.json()["firmware"]

    assert firmware["filename"] == "sample.elf"
    assert firmware["format"] == "elf"
    assert firmware["load_status"] == "loaded"

def test_upload_rejects_invalid_firmware_extension(client):
    created = client.post("/api/v1/sessions")
    session_id = created.json()["session_id"]

    response = client.post(
        f"/api/v1/sessions/{session_id}/firmware",
        files={
            "firmware": (
                "sample.hex",
                b"invalid-firmware",
                "application/octet-stream"
            )
        }
    )

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "INVALID_FIRMWARE"

def test_upload_rejects_empty_firmware(client):
    created = client.post("/api/v1/sessions")
    session_id = created.json()["session_id"]

    response = client.post(
        f"/api/v1/sessions/{session_id}/firmware",
        files={
            "firmware": (
                "empty.elf",
                b"",
                "application/octet-stream"
            )
        }
    )

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "EMPTY_FIRMWARE"

def test_upload_rejects_missing_session(client):
    response = client.post(
        "/api/v1/sessions/non-existent-session/firmware",
        files={
            "firmware": (
                "sample.elf",
                b"mock-elf-firmware-content",
                "application/octet-stream"
            )
        }
    )

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "SESSION_NOT_FOUND"
