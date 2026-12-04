from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class CPURegistersModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    r0: int | None = Field(ge=0, le=4294967295)
    r1: int | None = Field(ge=0, le=4294967295)
    r2: int | None = Field(ge=0, le=4294967295)
    r3: int | None = Field(ge=0, le=4294967295)
    r4: int | None = Field(ge=0, le=4294967295)
    r5: int | None = Field(ge=0, le=4294967295)
    r6: int | None = Field(ge=0, le=4294967295)
    r7: int | None = Field(ge=0, le=4294967295)
    r8: int | None = Field(ge=0, le=4294967295)
    r9: int | None = Field(ge=0, le=4294967295)
    r10: int | None = Field(ge=0, le=4294967295)
    r11: int | None = Field(ge=0, le=4294967295)
    r12: int | None = Field(ge=0, le=4294967295)
    sp: int | None = Field(ge=0, le=4294967295)
    lr: int | None = Field(ge=0, le=4294967295)
    pc: int | None = Field(ge=0, le=4294967295)
    xpsr: int | None = Field(ge=0, le=4294967295)


class CPUStateModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

    schema_version: Literal["1.0.0"] = "1.0.0"
    session_id: str = Field(min_length=1)
    available: bool
    source: Literal["qmp", "gdb", "custom_ipc", "mock", "unavailable"]
    registers: CPURegistersModel
    halted: bool | None
    updated_at: datetime
