from __future__ import annotations

import json
from pathlib import Path


MAPPING_PATH = (
    Path(__file__).resolve().parents[1]
    / "board"
    / "mbed_om11043_mapping.json"
)


class MbedBoard:
    def __init__(self, machine):
        self.machine = machine
        self.mapping = json.loads(
            MAPPING_PATH.read_text(encoding="utf-8")
        )

        self.model = self.mapping["board"]["model"]
        self.name = self.mapping["board"]["name"]
        self.warnings = []

    def sampled_gpio(self, port):
        if type(port) is not int or not 0 <= port < 5:
            raise ValueError("Invalid GPIO port.")

        return 0, 0

    def signals(self):
        return {}

    def groups(self):
        return []

    def has_signal_connection(self, prefix):
        return False

    def led_pins(self):
        return [
            {
                **led,
                "port": int(led["gpio"].split(".")[0][1:]),
                "pin": int(led["gpio"].split(".")[1]),
            }
            for led in self.mapping["onboard_leds"]
        ]

    def dip_gpio_mapping(self):
        return dict(self.mapping["dip_gpio_mapping"])
