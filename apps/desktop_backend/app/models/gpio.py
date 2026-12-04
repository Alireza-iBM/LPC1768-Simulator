from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class GPIOPinModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    port: int = Field(ge=0, le=4)
    pin: int = Field(ge=0, le=31)
    direction: Literal["input", "output", "unknown"]
    level: Literal[0, 1] | None
    updated_at: datetime


class GPIOStateModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    schema_version: Literal["1.0.0"] = "1.0.0"
    session_id: str = Field(min_length=1)
    pins: list[GPIOPinModel] = Field(default_factory=list)
