from datetime import datetime
from enum import Enum
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field


class SessionStatus(str, Enum):
    CREATED = "created"
    READY = "ready"
    RUNNING = "running"
    PAUSED = "paused"
    STOPPED = "stopped"
    ERROR = "error"


class FirmwareModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    filename: str = Field(min_length=1)
    format: Literal["elf"]
    architecture: Literal["ARMv7-M"]
    entry_point: str | None = Field(
        default=None,
        pattern=r"^0x[0-9A-Fa-f]{1,8}$",
    )
    load_status: Literal["not_loaded", "loaded", "rejected"]
    sha256: str | None = Field(
        default=None,
        pattern=r"^[0-9a-f]{64}$",
    )


class ProtocolSessionModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    schema_version: Literal["1.0.0"] = "1.0.0"
    session_id: str = Field(min_length=1)
    status: SessionStatus
    created_at: datetime
    updated_at: datetime
    target: Literal["LPC1768"] = "LPC1768"
    firmware: FirmwareModel | None = Field(
        default=None,
        exclude_if=lambda value: value is None,
    )


class SessionModel(ProtocolSessionModel):
    model_config = ConfigDict(extra="forbid")

    config: dict[str, Any] = Field(default_factory=dict)
    events: list[dict[str, Any]] = Field(default_factory=list)

