from dataclasses import dataclass

from app.engine.engine_interface import EngineInterface
from app.adapters.fake_hardware_adapter import FakeHardwareAdapter
from app.services.event_manager import EventManager


@dataclass
class RuntimeModel:
    event_manager: EventManager
    engine: EngineInterface
    hardware: FakeHardwareAdapter
