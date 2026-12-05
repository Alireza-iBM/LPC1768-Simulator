import re
from pathlib import Path
from app.processes.qemu_process_manager import QemuProcessManager
from app.adapters.fake_engine_adapter import FakeEngineAdapter
from app.adapters.fake_hardware_adapter import FakeHardwareAdapter
from app.services.event_manager import EventManager
from app.sessions.session_manager import SessionManager
from app.models.runtime import RuntimeModel
from app.models.gpio import GPIOStateModel
from app.models.cpu_state import CPUStateModel
from app.models.hardware_state import HardwareStateModel
from app.websocket.websocket_router import websocket_manager


class SimulationService:

    def __init__(self, engine_factory=None):
        self.session_manager = SessionManager()
        self.runtimes = {}
        self.qemu_process_manager = QemuProcessManager()
        self.engine_factory = engine_factory

    def create_session(self, config=None):
        config = config or {}

        if isinstance(config.get("config"), dict):
            config = config["config"]

        session = self.session_manager.create_session(config)
        session_id = session["session_id"]

        event_manager = EventManager(session_id=session_id)

        startup_failure = config.get(
            "simulate_startup_failure",
            False
        )

        self.runtimes[session_id] = RuntimeModel(
            event_manager=event_manager,
            engine=self._create_engine(event_manager, startup_failure, session_id),
            hardware=FakeHardwareAdapter()
        )

        return session

    def get_runtime(self, session_id) -> RuntimeModel | None:
        return self.runtimes.get(session_id)

    def get_session(self, session_id):
        return self.session_manager.get_session(session_id)

    def get_protocol_session(self, session_id):
        session = self.session_manager.get_session(session_id)
        return self.session_manager.to_protocol_session(session)

    def _update_session_status(self, session_id, status):
        session = self.session_manager.get_session(session_id)

        if session is None:
            return False

        if session["status"] == status:
            return True

        updated = self.session_manager.update_status(session_id, status)

        if not updated:
            return False

        runtime = self.get_runtime(session_id)

        if runtime is not None:
            runtime.event_manager.emit(
                "SESSION_STATE_CHANGED",
                session_id=session_id,
                payload={"status": status}
            )

        return True

    def list_sessions(self):
        return self.session_manager.list_sessions()

    def list_protocol_sessions(self):
        return self.session_manager.list_protocol_sessions()

    async def delete_session(self, session_id):
        if self.session_manager.get_session(session_id) is None:
            return False

        process_status = self.qemu_process_manager.get_status(session_id)

        if process_status is not None and process_status["running"]:
            await self.qemu_process_manager.stop(session_id)

        self.runtimes.pop(session_id, None)

        return self.session_manager.delete_session(session_id)

    def _get_hardware_status(self, runtime):
        hardware_status = runtime.hardware.get_status()

        engine_hardware = runtime.engine.get_hardware_state()

        validated_hardware = HardwareStateModel.model_validate(
            engine_hardware
        )
        engine_hardware = validated_hardware.model_dump(
            mode="json"
        )

        legacy_gpio_pins = {
            f"P{pin['port']}.{pin['pin']}": bool(pin["level"])
            for pin in engine_hardware["gpio"]["pins"]
            if pin["level"] is not None
        }

        hardware_status["gpio_pins"] = legacy_gpio_pins
        hardware_status["hardware_state"] = engine_hardware

        return hardware_status

    async def _sync_events(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return

        event_manager = runtime.event_manager
        events = event_manager.get_events()

        for event in events:
            normalized = self._normalize_event(event, session_id)

            if normalized is None:
                continue

            self.session_manager.add_event(session_id, normalized)

            await websocket_manager.broadcast(
                session_id,
                normalized
            )

        event_manager.clear_events()

    def _normalize_event(self, event, session_id):
        event_type = event.get("type")
        payload = event.get("payload") or {}

        # Internal engine events are not part of the public protocol.
        ignored_events = {
            "ENGINE_STARTED",
            "ENGINE_PAUSED",
            "ENGINE_RESUMED",
            "ENGINE_RESET"
        }

        if event_type in ignored_events:
            return None

        if event_type == "ENGINE_START_FAILED":
            event_type = "ERROR"
            payload = {
                "code": "ENGINE_START_FAILED",
                "message": payload.get(
                    "message", "Simulation engine failed to start"
                ),
                "recoverable": True,
                "details": {}
            }

        elif event_type == "ENGINE_STOPPED":
            event_type = "SIMULATION_STOPPED"
            payload = {"reason": "user_request"}

        elif event_type == "CPU_STATE_UPDATED":
            if "cpu_state" not in payload:
                payload = {"cpu_state": payload}

        elif event_type == "GPIO_CHANGED":
            pin_name = str(payload.get("pin", "")).upper()
            match = re.fullmatch(r"P([0-4])\.(\d{1,2})", pin_name)

            if not match:
                return None

            level = payload.get("value")

            if level not in (0, 1, False, True):
                return None

            payload = {
                "port": int(match.group(1)),
                "pin": int(match.group(2)),
                "direction": "input",
                "level": int(level),
                "source": "user"
            }

            if payload["pin"] > 31:
                return None

        allowed_events = {
            "SESSION_STATE_CHANGED",
            "FIRMWARE_LOADED",
            "CPU_STATE_UPDATED",
            "GPIO_CHANGED",
            "LOG",
            "ERROR",
            "SIMULATION_STOPPED"
        }

        if event_type not in allowed_events:
            return None

        normalized = event.copy()
        normalized["type"] = event_type
        normalized["session_id"] = session_id
        normalized["payload"] = payload

        return normalized

    async def load_firmware(self, session_id, firmware_path, filename=None):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        result = runtime.engine.load_firmware(firmware_path)

        if result.get("success"):
            self._update_session_status(session_id, "ready")

            firmware_info = {
                "filename": filename or Path(firmware_path).name,
                "format": "elf",
                "architecture": "ARMv7-M",
                "load_status": "loaded"
            }
            self.session_manager.update_firmware(
                session_id,
                firmware_info
            )

            runtime.event_manager.emit(
                "FIRMWARE_LOADED",
                session_id=session_id,
                payload={
                    "firmware": firmware_info
                }
            )

        await self._sync_events(session_id)

        return result

    async def set_gpio_input(self, session_id, pin, value):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        result = runtime.engine.set_gpio_input(pin, value)

        await self._sync_events(session_id)

        return result

    async def start_simulation(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        engine_result = runtime.engine.start()

        new_status = (
            "running" if engine_result.get("success") else "error"
        )
        self._update_session_status(session_id, new_status)

        await self._sync_events(session_id)

        return {
            "engine": engine_result,
            "hardware": self._get_hardware_status(runtime)
        }

    async def pause_simulation(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        result = runtime.engine.pause()

        if result.get("success"):
            self._update_session_status(session_id, "paused")

        await self._sync_events(session_id)

        return result

    async def resume_simulation(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        result = runtime.engine.resume()

        if result.get("success"):
            self._update_session_status(session_id, "running")

        await self._sync_events(session_id)

        return result

    async def reset_simulation(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        result = runtime.engine.reset()

        if result.get("success"):
            new_status = (
                "ready"
                if runtime.engine.loaded_firmware
                else "created"
            )
            self._update_session_status(session_id, new_status)

        await self._sync_events(session_id)

        return result

    async def stop_simulation(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return {
                "success": False,
                "message": "Session not found"
            }

        engine_result = runtime.engine.stop()

        if engine_result.get("success"):
            self._update_session_status(session_id, "stopped")

        await self._sync_events(session_id)

        return {
            "engine": engine_result,
            "hardware": self._get_hardware_status(runtime)
        }

    def get_status(self, session_id):
        runtime = self.get_runtime(session_id)

        if runtime is None:
            return None

        cpu_state = runtime.engine.get_cpu_state()
        validated_cpu_state = CPUStateModel.model_validate(cpu_state)

        return {
            "engine": validated_cpu_state.model_dump(mode="json"),
            "hardware": self._get_hardware_status(runtime)
        }

    def get_session_events(self, session_id):
        return self.session_manager.get_session_events(session_id)







    def _create_engine(self, event_manager, startup_failure, session_id):
        if self.engine_factory is not None:
            return self.engine_factory(
                event_manager=event_manager,
                startup_failure=startup_failure,
                session_id=session_id
            )

        return FakeEngineAdapter(
            event_manager,
            startup_failure=startup_failure,
            session_id=session_id
        )
