import pytest
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.main import app
from app.services.simulation_service import SimulationService
from app.api import simulation as simulation_api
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

    monkeypatch.setattr(
        simulation_api,
        "simulation_service",
        isolated_service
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



def test_websocket_receives_gpio_changed_event(client):
    test_client, service = client

    session = service.create_session()
    session_id = session["session_id"]

    with test_client.websocket_connect(
        f"/api/v1/sessions/{session_id}/events"
    ) as websocket:
        response = test_client.put(
            f"/api/v1/sessions/{session_id}/gpio/0/5",
            json={"level": 1}
        )

        assert response.status_code == 200

        event = websocket.receive_json()

        assert event["type"] == "GPIO_CHANGED"
        assert event["session_id"] == session_id
        assert event["schema_version"] == "1.0.0"
        assert event["payload"]["port"] == 0
        assert event["payload"]["pin"] == 5
        assert event["payload"]["direction"] == "input"
        assert event["payload"]["level"] == 1
        assert event["payload"]["source"] == "user"


def test_websocket_broadcasts_to_multiple_clients(client):
    test_client, service = client

    session = service.create_session()
    session_id = session["session_id"]

    with test_client.websocket_connect(
        f"/api/v1/sessions/{session_id}/events"
    ) as websocket1:
        with test_client.websocket_connect(
            f"/api/v1/sessions/{session_id}/events"
        ) as websocket2:

            assert len(websocket_manager.active_connections[session_id]) == 2

            event = {
                "type": "TEST_EVENT",
                "session_id": session_id
            }

            import asyncio
            asyncio.run(websocket_manager.broadcast(session_id, event))

            assert websocket1.receive_json() == event
            assert websocket2.receive_json() == event

        assert len(websocket_manager.active_connections[session_id]) == 1

    assert session_id not in websocket_manager.active_connections

def test_websocket_reconnects_after_disconnect(client):
    test_client, service = client

    session = service.create_session()
    session_id = session["session_id"]

    with test_client.websocket_connect(
        f"/api/v1/sessions/{session_id}/events"
    ):
        assert session_id in websocket_manager.active_connections

    assert session_id not in websocket_manager.active_connections

    with test_client.websocket_connect(
        f"/api/v1/sessions/{session_id}/events"
    ):
        assert session_id in websocket_manager.active_connections

    assert session_id not in websocket_manager.active_connections
