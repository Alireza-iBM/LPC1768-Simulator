"""LPC1768 DAC, chapter 30 of UM10360."""
from fractions import Fraction


class DACPeripheral:
    BASE = 0x4008C000
    REQUEST = 1
    DOUBLE_BUFFER = 2
    COUNTER_ENABLE = 4
    DMA_ENABLE = 8
    DATA_MASK = 0x1FFC0

    def __init__(self, machine):
        self.machine = machine
        self.data = self.buffer = self.control = self.reload = 0
        self.counter = 0
        self.pclk_fraction = 0
        self.elapsed = 0
        self.settle_at = None
        self.analog_code = 0

    @property
    def enabled(self):
        return self.machine.function(0, 26) == 2

    @property
    def dma_request(self):
        return self.enabled and (self.control & (self.REQUEST | self.DMA_ENABLE)) == (self.REQUEST | self.DMA_ENABLE)

    def voltage(self):
        return 3.3 * self.analog_code / 1024 if self.enabled else None

    def read(self, offset):
        if not self.enabled:
            return 0
        return (self.data, self.control, self.reload)[offset // 4]

    def _settle(self, now):
        if self.settle_at is not None and now >= self.settle_at:
            self.analog_code = (self.data >> 6) & 0x3FF
            self.settle_at = None

    def _commit(self, data, now):
        self._settle(now)
        if self.data != data:
            self.data = data
            self.settle_at = now + (2500 if data & (1 << 16) else 1000)

    def write(self, offset, value, mask):
        if not self.enabled:
            return
        if offset == 0:
            self.control &= ~self.REQUEST
            buffered = (self.control & 6) == 6
            mask &= self.DATA_MASK
            old = self.buffer if buffered else self.data
            self.buffer = (old & ~mask) | (value & mask)
            if not buffered:
                self._commit(self.buffer, self.elapsed)
        elif offset == 4:
            was_running = bool(self.control & self.COUNTER_ENABLE)
            mask &= 0xE
            self.control = (self.control & ~mask) | (value & mask)
            if self.control & self.COUNTER_ENABLE and not was_running:
                self.counter = max(1, self.reload)
                self.pclk_fraction = 0
        elif offset == 8:
            mask &= 0xFFFF
            self.reload = (self.reload & ~mask) | (value & mask)

    def advance(self, delta, core_hz, divider, *, realtime):
        if not delta or not self.enabled or not (self.control & self.COUNTER_ENABLE or self.settle_at is not None):
            return
        elapsed_ns = delta if realtime else Fraction(delta * 1_000_000_000, core_hz)
        if self.control & self.COUNTER_ENABLE:
            if realtime:
                clock_hz = core_hz // divider
                numerator, denominator = delta * clock_hz, 1_000_000_000
            else:
                numerator, denominator = delta * (8 // divider), 8
            old_fraction = self.pclk_fraction
            clocks, self.pclk_fraction = divmod(numerator + old_fraction, denominator)
            if clocks >= self.counter:
                # The first timeout is the only one that can transfer new
                # data in this interval. Later timeouts keep the flag set.
                units = self.counter * denominator - old_fraction
                delay = elapsed_ns * Fraction(units, numerator)
                self.control |= self.REQUEST
                if self.control & self.DOUBLE_BUFFER:
                    self._commit(self.buffer, self.elapsed + delay)
                period = max(1, self.reload)
                self.counter = period - ((clocks - self.counter) % period)
            else:
                self.counter -= clocks
        self.elapsed += elapsed_ns
        self._settle(self.elapsed)
