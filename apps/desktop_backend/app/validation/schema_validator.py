import json
from pathlib import Path
from typing import Any

from jsonschema import Draft202012Validator, FormatChecker
from referencing import Registry, Resource


class SchemaValidator:
    """Validates backend data against shared protocol JSON schemas."""

    def __init__(self, schema_dir: Path | None = None):
        self.schema_dir = (
            schema_dir
            or Path(__file__).resolve().parents[4]
            / "protocol"
            / "schemas"
        )

        self.schemas: dict[str, dict[str, Any]] = {}
        self.registry = Registry()

        self._load_schemas()
        self._build_registry()

    def _load_schemas(self) -> None:
        if not self.schema_dir.is_dir():
            raise FileNotFoundError(
                f"Protocol schema directory not found: {self.schema_dir}"
            )

        for schema_path in self.schema_dir.glob("*.schema.json"):
            with schema_path.open("r", encoding="utf-8") as file:
                schema = json.load(file)

            Draft202012Validator.check_schema(schema)
            self.schemas[schema_path.name] = schema

    def _build_registry(self) -> None:
        for schema in self.schemas.values():
            resource = Resource.from_contents(schema)
            self.registry = self.registry.with_resource(
                schema["$id"],
                resource,
            )

    def validate(self, schema_name: str, data: Any) -> None:
        schema = self.schemas.get(schema_name)

        if schema is None:
            raise ValueError(f"Unknown protocol schema: {schema_name}")

        validator = Draft202012Validator(
            schema,
            registry=self.registry,
            format_checker=FormatChecker(),
        )

        errors = sorted(
            validator.iter_errors(data),
            key=lambda error: list(error.absolute_path),
        )

        if errors:
            details = [
                {
                    "path": ".".join(
                        str(part) for part in error.absolute_path
                    ),
                    "message": error.message,
                }
                for error in errors
            ]

            raise ValueError(
                f"Protocol validation failed for {schema_name}: {details}"
            )

    def validate_session(self, data: Any) -> None:
        self.validate("session.schema.json", data)

    def validate_firmware(self, data: Any) -> None:
        self.validate("firmware.schema.json", data)

    def validate_cpu_state(self, data: Any) -> None:
        self.validate("cpu_state.schema.json", data)

    def validate_gpio(self, data: Any) -> None:
        self.validate("gpio.schema.json", data)

    def validate_hardware_state(self, data: Any) -> None:
        self.validate("hardware_state.schema.json", data)

    def validate_event(self, data: Any) -> None:
        self.validate("event.schema.json", data)

