"""LPC1768 watchdog timer, UM10360 chapter 28."""
from fractions import Fraction


class Watchdog:
    BASE = 0x40000000
    IRQ = 0
    RESET_CAUSE = 1 << 2  # RSID.WDTR
    ENABLE = 1
    RESET = 2
    TIMEOUT = 4
    INTERRUPT = 8
    LOCK = 1 << 31

    def __init__(self, machine):
        self.machine = machine
        self.mode = 0
        self.active_mode = 0
        self.status = 0
        self.constant = 0xFF
        self.value = 0xFF
        self.clocksel = 0
        self.feed_armed = False
        self.prescaler = 0
        self.fraction = 0
        self.error_pclks = 0
        self.error_fraction = 0

    def read(self, offset):
        self._break_feed()
        return {0: self.mode | self.status, 4: self.constant, 8: 0,
                12: self.value, 16: self.clocksel}[offset]

    def write(self, offset, value, mask):
        if offset == 8 and mask & 0xFF == 0xFF:
            self._feed(value & 0xFF)
            return
        self._break_feed()
        if offset == 0:
            # WDEN/WDRESET are set-only. The feed commits them to the timer.
            self.mode |= value & (self.ENABLE | self.RESET)
            if mask & self.TIMEOUT and not value & self.TIMEOUT:
                self.status &= ~self.TIMEOUT
        elif offset == 4:
            self.constant = max(0xFF, (self.constant & ~mask) | value)
        elif offset == 16 and not self.clocksel & self.LOCK:
            self.clocksel = ((self.clocksel & ~mask) | value) & (self.LOCK | 3)

    def _break_feed(self):
        if self.feed_armed:
            self.feed_armed = False
            self._feed_error()

    def _feed(self, byte):
        if self.feed_armed:
            self.feed_armed = False
            if byte == 0x55:
                self.value = self.constant
                self.active_mode = self.mode
                self.prescaler = 0
                self.fraction = 0
                return
            self._feed_error()
        elif byte == 0xAA:
            self.feed_armed = True
        else:
            self._feed_error()

    def _feed_error(self):
        if not self.active_mode & self.ENABLE:
            return
        if self.active_mode & self.RESET:
            if not self.error_pclks:
                self.error_pclks = 2
                self.error_fraction = 0
        else:
            self.status |= self.INTERRUPT
            self.request_irq()

    def request_irq(self):
        if self.status & self.INTERRUPT and self.machine.active_irq != self.IRQ:
            self.machine.pending_irq |= 1 << self.IRQ

    def advance(self, delta, *, core_hz, pclk_divider):
        if not delta or not self.active_mode & self.ENABLE:
            return
        m = self.machine
        if self.error_pclks:
            # A bad feed in reset mode asserts reset on the second PCLK.
            if m.realtime:
                elapsed = delta * (core_hz // pclk_divider)
                unit = 1_000_000_000
            else:
                elapsed = delta * (8 // pclk_divider)
                unit = 8
            clocks, self.error_fraction = divmod(self.error_fraction + elapsed, unit)
            self.error_pclks -= min(self.error_pclks, clocks)
            if not self.error_pclks:
                m.request_reset(self.RESET_CAUSE)
            return

        source = self.clocksel & 3
        if source == 3:
            return
        if m.realtime:
            hz = (4_000_000, core_hz // pclk_divider, 32_768)[source]
            clocks, self.fraction = divmod(delta * hz + self.fraction, 1_000_000_000)
        else:
            if source == 1:
                elapsed = Fraction(delta, pclk_divider)
            else:
                elapsed = Fraction(delta * (4_000_000 if source == 0 else 32_768), core_hz)
            total = self.fraction + elapsed
            clocks = int(total)
            self.fraction = total - clocks
        steps, self.prescaler = divmod(self.prescaler + clocks, 4)
        if steps <= self.value:
            self.value -= steps
            return
        reset = bool(self.active_mode & self.RESET)
        self.value = 0
        self.mode = self.active_mode = 0
        self.feed_armed = False
        self.status |= self.TIMEOUT
        if reset:
            m.request_reset(self.RESET_CAUSE)
        else:
            self.status |= self.INTERRUPT
            self.request_irq()
