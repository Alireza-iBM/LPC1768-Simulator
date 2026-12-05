from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.gpio import GPIOStateModel


class HardwareStateModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    schema_version: Literal["1.0.0"] = "1.0.0"
    session_id: str = Field(min_length=1)
    board: Literal["LPC1768"] = "LPC1768"
    peripherals: list[
        Literal["GPIO", "NVIC_EXTERNAL_INTERRUPT"]
    ] = Field(default_factory=list)
    gpio: GPIOStateModel
    updated_at: datetime

    @field_validator("peripherals")
    @classmethod
    def validate_unique_peripherals(cls, value):
        if len(value) != len(set(value)):
            raise ValueError("Peripheral values must be unique")
        return value
