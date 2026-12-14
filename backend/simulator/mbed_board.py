"""Hardware model for the mbed NXP LPC1768 OM11043 board."""

from __future__ import annotations

import json
from pathlib import Path


MAPPING_PATH = (
    Path(__file__).resolve().parents[1]
    / "board"
    / "mbed_om11043_mapping.json"
)


class MbedBoard:
    """Minimal OM11043 board model.

    This model deliberately does not emulate the ALS trainer peripherals.
    Electrical behavior that has not been verified is left unspecified.
    """

    def __init__(self, machine):
        self.machine = machine
        self.mapping = json.loads(
            MAPPING_PATH.read_text(encoding="utf-8")
        )

        self.model = self.mapping["board"]["model"]
        self.name = self.mapping["board"]["name"]
        self.warnings = []

    def sampled_gpio(self, port):
        """Return external GPIO mask/value.

        No external circuit is connected by default.
        """
        if type(port) is not int or not 0 <= port < 5:
            raise ValueError("Invalid GPIO port.")

        return 0, 0

    def signals(self):
        """No ALS-style trainer signals exist on this board."""
        return {}

    def groups(self):
        """The OM11043 model does not use ALS signal groups."""
        return []

    def has_signal_connection(self, prefix):
        """No trainer signal connections are modeled."""
        return False

    def led_pins(self):
        """Return verified MCU GPIO assignments for onboard LEDs."""
        return [
            {
                **led,
                "port": int(led["gpio"].split(".")[0][1:]),
                "pin": int(led["gpio"].split(".")[1]),
            }
            for led in self.mapping["onboard_leds"]
        ]

    def dip_gpio_mapping(self):
        """Return verified DIP connector pin-to-GPIO assignments."""
        return dict(self.mapping["dip_gpio_mapping"])