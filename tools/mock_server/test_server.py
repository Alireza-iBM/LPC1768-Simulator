import pytest
from fastapi.testclient import TestClient

import server


@pytest.fixture
def client(monkeypatch):
    timestamp = server.now()

    monkeypatch.setattr(
        server,
        "SESSIONS",
        {
            "test-session": {
                "schema_version": "1.0.0",
                "session_id": "test-session",
                "status": "created",
                "created_at": timestamp,
                "updated_at": timestamp,
                "target": "LPC1768",
            }
        },
    )
    return TestClient(server.app)


def test_upload_valid_elf(client):
    response = client.post(
        "/api/v1/sessions/test-session/firmware",
        files={"firmware": ("sample.elf", b"mock-elf-content", "application/octet-stream")},
    )

    assert response.status_code == 200
    assert response.json()["firmware"] == {
        "filename": "sample.elf",
        "format": "elf",
        "architecture": "ARMv7-M",
        "entry_point": "0x00000101",
        "load_status": "loaded",
    }

    session = server.SESSIONS["test-session"]
    assert session["status"] == "ready"
    assert session["updated_at"] != session["created_at"]


def test_upload_rejects_invalid_extension(client):
    response = client.post(
        "/api/v1/sessions/test-session/firmware",
        files={"firmware": ("sample.hex", b"invalid", "application/octet-stream")},
    )

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "INVALID_FIRMWARE"


def test_upload_rejects_empty_file(client):
    response = client.post(
        "/api/v1/sessions/test-session/firmware",
        files={"firmware": ("empty.elf", b"", "application/octet-stream")},
    )

    assert response.status_code == 400
    assert response.json()["error"]["code"] == "EMPTY_FIRMWARE"


def test_upload_rejects_missing_session(client):
    response = client.post(
        "/api/v1/sessions/missing-session/firmware",
        files={"firmware": ("sample.elf", b"mock-elf-content", "application/octet-stream")},
    )

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "SESSION_NOT_FOUND"
