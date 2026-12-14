from __future__ import annotations

from collections import deque

BASE = 0x40010000
END = BASE + 0x40
FIFO_SIZE = 16
TX_LIMIT = 4096


class UART1Peripheral:
    def __init__(self):
        self.regs = {}
        self.rx = deque()
        self.tx = bytearray()

    def transmit(self, value):
        self.tx.append(value & 0xFF)
        if len(self.tx) > TX_LIMIT:
            del self.tx[: len(self.tx) - TX_LIMIT]

    def receive_bytes(self, data):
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
        data = bytes(self.tx)
        self.tx.clear()
        return data

    def read(self, offset):
        if offset == 0x00:
            return self.rx.popleft() if self.rx else 0
        if offset == 0x14:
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
