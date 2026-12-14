"""Minimal polling model of the LPC1768 UART1 peripheral (OM11043).

Only the behavior the ESP8266 serial assignment needs is modeled: firmware
stores bytes into THR, an external serial device (the host API) fills the
16-byte RX FIFO, and the MCU reads them back through RBR. LSR reports the
data-ready and transmitter-empty flags the polling firmware expects.

No baud-rate timing, framing error, modem, interrupt or FIFO-trigger
behavior is modeled; the serial bridge delivers bytes instantaneously.
"""
from __future__ import annotations

from collections import deque

BASE = 0x40010000
END = BASE + 0x40
FIFO_SIZE = 16
# Keep one long-running firmware's TX output bounded.
TX_LIMIT = 4096


class UART1Peripheral:
    def __init__(self):
        # Register file covers the documented offsets 0x00-0x3C.
        self.regs = {}
        self.rx = deque()
        self.tx = bytearray()

    def transmit(self, value):
        """Firmware stored one byte into THR."""
        self.tx.append(value & 0xFF)
        if len(self.tx) > TX_LIMIT:
            del self.tx[: len(self.tx) - TX_LIMIT]

    def receive_bytes(self, data):
        """External device sent bytes; accept up to the FIFO capacity."""
        if not isinstance(data, (bytes, bytearray)):
            raise ValueError('Expected bytes for UART1 receive.')
        accepted = 0
        for byte in data:
            if len(self.rx) >= FIFO_SIZE:
                break
            self.rx.append(byte)
            accepted += 1
        return accepted, len(data) - accepted

    def drain_transmit(self):
        """Return and clear everything the firmware has transmitted."""
        data = bytes(self.tx)
        self.tx.clear()
        return data

    def read(self, offset):
        if offset == 0x00:
            # RBR: pop one received byte while LSR bit 0 (DR) is set.
            return self.rx.popleft() if self.rx else 0
        if offset == 0x14:
            # LSR: DR | THRE | TEMT.
            return 0x60 | (0x01 if self.rx else 0)
        return self.regs.get(BASE + offset, 0)

    def write(self, offset, value, mask=0xFFFFFFFF):
        self.regs[BASE + offset] = (
            (self.regs.get(BASE + offset, 0) & ~mask) | (value & mask)
        ) & 0xFFFFFFFF

    def snapshot(self):
        return {
            'fifoSize': FIFO_SIZE,
            'rxCount': len(self.rx),
            'txCount': len(self.tx),
        }
