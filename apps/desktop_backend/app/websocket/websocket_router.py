import logging

from fastapi import APIRouter, WebSocket, WebSocketDisconnect

from app.websocket.websocket_manager import WebSocketManager


logger = logging.getLogger(__name__)

router = APIRouter()
websocket_manager = WebSocketManager()


@router.websocket("/api/v1/sessions/{session_id}/events")
async def websocket_endpoint(websocket: WebSocket, session_id: str):
    simulation_service = getattr(
        websocket.app.state,
        "simulation_service",
        None
    )

    if (
        simulation_service is None
        or simulation_service.get_runtime(session_id) is None
    ):
        await websocket.close(
            code=4404,
            reason="Session not found"
        )
        return

    await websocket_manager.connect(session_id, websocket)

    try:
        while True:
            await websocket.receive_text()

    except WebSocketDisconnect:
        pass

    except Exception:
        logger.exception(
            "Unexpected WebSocket error for session %s",
            session_id
        )

        try:
            await websocket.close(code=1011)
        except Exception:
            pass

    finally:
        websocket_manager.disconnect(session_id, websocket)
