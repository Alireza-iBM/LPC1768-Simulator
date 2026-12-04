from dataclasses import dataclass

from app.adapters.fake_engine_adapter import FakeEngineAdapter
from app.adapters.fake_hardware_adapter import FakeHardwareAdapter
from app.services.event_manager import EventManager


@dataclass
class RuntimeModel:
    event_manager: EventManager
    engine: FakeEngineAdapter
    hardware: FakeHardwareAdapter
