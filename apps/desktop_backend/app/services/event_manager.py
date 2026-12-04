from datetime import datetime, timezone
from uuid import uuid4

from app.models.event import EventModel


class EventManager:

    def __init__(self, session_id="mock-session"):
        self.session_id = session_id
        self.events = []

    def emit(self, event_type, session_id=None, data=None, payload=None):
        event_payload = payload if payload is not None else data

        event = EventModel(
            schema_version="1.0.0",
            type=event_type,
            event_id=str(uuid4()),
            session_id=session_id or self.session_id,
            timestamp=datetime.now(timezone.utc),
            payload=event_payload or {}
        )

        event_data = event.model_dump(mode="json")

        self.events.append(event_data)

        return event_data

    def get_events(self):
        return self.events.copy()

    def clear_events(self):
        self.events.clear()

        return {
            "success": True,
            "message": "Events cleared"
        }
