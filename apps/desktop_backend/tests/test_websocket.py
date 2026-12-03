import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.main import app
from app.services.simulation_service import SimulationService
from app.websocket.websocket_router import websocket_manager


@pytest.fixture
def client(monkeypatch):
    isolated_service = SimulationService()

    monkeypatch.setattr(
        app.state,
        "simulation_service",
        isolated_service,
        raising=False
    )

    return TestClient(app), isolated_service


def test_websocket_rejects_missing_session(client):
    test_client, _ = client

    with pytest.raises(WebSocketDisconnect) as exc_info:
        with test_client.websocket_connect(
            "/api/v1/sessions/non-existent-session/events"
        ):
            pass

    assert exc_info.value.code == 4404


def test_websocket_accepts_valid_session_and_cleans_up(client):
    test_client, service = client

    session = service.create_session()
    session_id = session["session_id"]

    with test_client.websocket_connect(
        f"/api/v1/sessions/{session_id}/events"
    ) as websocket:
        assert session_id in websocket_manager.active_connections
        websocket.send_text("ping")

    assert session_id not in websocket_manager.active_connections


