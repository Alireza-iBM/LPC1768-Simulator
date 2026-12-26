"""Frame-level LPC176x SPI and SSP controllers (UM10360 chapters 17 and 18)."""
from collections import deque


class SerialController:
    def __init__(self, machine, name, route, irq):
        self.machine = machine
        self.name = name
        self.base, self.power_bit = route[:2]
        self.irq = irq
        self.control = self.status = self.divisor = 0
        self.interrupt = 0
        self.remaining = self.fraction = 0
        self.frame = None

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xc4] & (1 << self.power_bit))

    def request_irq(self):
        if self.interrupt and self.powered and self.machine.active_irq != self.irq:
            self.machine.pending_irq |= 1 << self.irq

    def clocks(self, delta):
        hz = self.machine.peripheral_clock_hz(self.base)
        if self.machine.realtime:
            ticks, self.fraction = divmod(self.fraction + delta * hz, 1_000_000_000)
        else:
            divider = max(1, self.machine.core_clock_hz() // hz)
            ticks, self.fraction = divmod(self.fraction + delta, divider)
        return ticks

    def exchange(self, word):
        if self.machine.buses:
            return self.machine.buses.exchange(self, word)
        return (1 << self.width) - 1


class SPI(SerialController):
    def __init__(self, machine, name, route, irq):
        super().__init__(machine, name, route, irq)
        self.data = self.seen = 0
        self.unread = False

    @property
    def width(self):
        if self.control & 4:
            return max(8, self.control >> 8 or 16)
        return 8

    @property
    def slave(self):
        return not self.control & 0x20

    def read(self, offset):
        if offset == 4:
            # SPIF and WCOL clear only on a subsequent data-register access.
            self.seen = self.status & 0xc0
            status = self.status
            self.status &= ~0x28
            return status
        if offset == 8:
            self.status &= ~self.seen
            self.seen = 0
            self.unread = False
            return self.data
        return {0: self.control, 12: self.divisor, 28: self.interrupt}.get(offset, 0)

    def flag(self, bits):
        self.status |= bits
        self.seen &= ~bits
        if self.control & 0x80:
            self.interrupt = 1
            self.request_irq()

    def write(self, offset, value, mask):
        value &= mask
        if offset == 0:
            self.control = ((self.control & ~mask) | value) & 0xffc
        elif offset == 12 and mask & 255:
            self.divisor = value & 0xfe
        elif offset == 28:
            self.interrupt &= ~value
        elif offset == 8 and mask & 0xffff:
            self.status &= ~self.seen
            self.seen = 0
            if self.frame is not None or self.status & 0x80:
                self.flag(0x40)
                return
            word = value & ((1 << self.width) - 1)
            if self.slave:
                self.data = word
            else:
                self.frame = word
                self.remaining = self.width * max(8, self.divisor)

    def shift_order(self, word):
        if self.control & 0x40:
            return int(f"{word:0{self.width}b}"[::-1], 2)
        return word

    def receive(self, word):
        self.data = self.shift_order(word)
        self.flag(0xa0 if self.unread else 0x80)
        self.unread = True

    def slave_exchange(self, word):
        reply = self.shift_order(self.data)
        self.receive(word)
        return reply

    def advance(self, delta):
        if self.frame is None or not self.powered:
            return
        self.remaining -= self.clocks(delta)
        if self.remaining <= 0:
            word = self.frame
            self.frame = None
            self.receive(self.exchange(self.shift_order(word)))


class SSP(SerialController):
    def __init__(self, machine, name, route, irq):
        super().__init__(machine, name, route, irq)
        self.tx = deque()
        self.rx = deque()
        self.mode = self.imsc = self.dmacr = 0
        self.idle = 0

    @property
    def width(self):
        return max(4, (self.control & 15) + 1)

    @property
    def period(self):
        return max(2, self.divisor) * ((self.control >> 8) + 1)

    @property
    def slave(self):
        return self.mode & 6 == 6

    def update_irq(self):
        self.interrupt = self.raw_irq() & self.imsc
        self.request_irq()

    def raw_irq(self):
        return self.status | (4 if len(self.rx) >= 4 else 0) | (8 if len(self.tx) <= 4 else 0)

    def read(self, offset):
        if offset == 8:
            word = self.rx.popleft() if self.rx else 0
            self.idle = 0
            if not self.rx:
                self.status &= ~2
            self.update_irq()
            return word
        if offset == 12:
            return (int(not self.tx) | (2 if len(self.tx) < 8 else 0)
                    | (4 if self.rx else 0) | (8 if len(self.rx) == 8 else 0)
                    | (16 if self.frame is not None or self.tx else 0))
        return {0: self.control, 4: self.mode, 16: self.divisor, 20: self.imsc,
                24: self.raw_irq(), 28: self.raw_irq() & self.imsc, 36: self.dmacr}.get(offset, 0)

    def write(self, offset, value, mask):
        value &= mask
        if offset == 8:
            if len(self.tx) < 8 and mask & 0xffff:
                self.tx.append(value & ((1 << self.width) - 1))
        elif offset == 32:
            self.status &= ~(value & 3)
            if value & 2:
                self.idle = 0
        elif offset == 0:
            self.control = ((self.control & ~mask) | value) & 0xffff
        elif mask & 255:
            if offset == 4:
                self.mode = value & 15
            elif offset == 16:
                self.divisor = value & 0xfe
            elif offset == 20:
                self.imsc = value & 15
            elif offset == 36:
                self.dmacr = value & 3
        self.start_frame()
        self.update_irq()

    def start_frame(self):
        if self.mode & 6 == 2 and self.frame is None and self.tx:
            self.frame = self.tx.popleft()
            self.remaining = self.width * self.period

    def receive(self, word):
        if len(self.rx) == 8:
            self.status |= 1
        else:
            self.rx.append(word & ((1 << self.width) - 1))
        self.idle = 0
        self.update_irq()

    def slave_exchange(self, word):
        reply = self.tx.popleft() if self.tx else 0
        self.receive(word)
        return (1 << self.width) - 1 if self.mode & 8 else reply

    def advance(self, delta):
        if (self.frame is None and not self.rx) or not self.mode & 2 or not self.powered:
            return
        clocks = self.clocks(delta)
        while self.frame is not None and not self.slave:
            if clocks < self.remaining:
                self.remaining -= clocks
                return
            clocks -= self.remaining
            word = self.frame
            self.frame = None
            self.start_frame()
            if self.mode & 1:
                self.receive(word)
            elif self.control & 0x30:
                # The virtual SPI devices only speak Motorola SPI.
                self.receive((1 << self.width) - 1)
            else:
                self.receive(self.exchange(word))
        if self.rx and not self.status & 2:
            self.idle += clocks
            if self.idle >= 32 * self.period:
                self.status |= 2
                self.update_irq()
