"""LPC1768 repetitive interrupt timer, UM10360 chapter 22."""
WORD_MASK = 0xFFFFFFFF
MODULUS = WORD_MASK + 1


class RepetitiveTimer:
    BASE = 0x400B0000
    IRQ = 29
    POWER_MASK = 1 << 16  # PCONP.PCRIT
    INT = 1
    CLEAR_ON_MATCH = 2
    HALT_ON_DEBUG = 4
    ENABLE = 8

    def __init__(self, machine):
        self.machine = machine
        self.compare = WORD_MASK
        self.mask = 0
        self.control = self.ENABLE | self.HALT_ON_DEBUG
        self.counter = 0
        self.fraction = 0

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xC4] & self.POWER_MASK)

    def running(self, debug_halted=False):
        return (self.powered and bool(self.control & self.ENABLE)
                and not (debug_halted and self.control & self.HALT_ON_DEBUG))

    def read(self, offset):
        return (self.compare, self.mask, self.control, self.counter)[offset // 4]

    def write(self, offset, value, mask):
        if offset == 0:
            self.compare = (self.compare & ~mask) | value
        elif offset == 4:
            self.mask = (self.mask & ~mask) | value
        elif offset == 8:
            flag = (self.control & self.INT) & ~value
            control_mask = mask & (self.CLEAR_ON_MATCH | self.HALT_ON_DEBUG | self.ENABLE)
            self.control = (((self.control & ~control_mask) | (value & control_mask)) & ~self.INT) | flag
        else:
            self.counter = (self.counter & ~mask) | value

    def request_irq(self):
        if self.powered and self.control & self.INT and self.machine.active_irq != self.IRQ:
            self.machine.pending_irq |= 1 << self.IRQ

    def _clocks_to_match(self, counter):
        ignored = self.mask
        cared = WORD_MASK ^ ignored
        target = self.compare & cared
        if not ignored:
            return ((target - counter) & WORD_MASK) or MODULUS

        # Find the smallest matching count strictly after the current count.
        # If the most significant conflict must change from 1 to 0, raise
        # the nearest larger free bit and fill the remaining free bits with 0.
        start = counter + 1
        if start == MODULUS:
            return 1 + target
        conflict = (start ^ target) & cared
        if not conflict:
            return 1
        bit = 1 << (conflict.bit_length() - 1)
        if not target & bit:
            higher_free = ignored & ~start & ~((bit << 1) - 1)
            if not higher_free:
                return MODULUS - counter + target
            bit = higher_free & -higher_free
        match = (start & ~((bit << 1) - 1)) | bit | (target & (bit - 1))
        return match - counter

    def advance(self, clocks):
        if not clocks:
            return
        distance = self._clocks_to_match(self.counter)
        if clocks >= distance:
            self.control |= self.INT
            self.request_irq()
            if self.control & self.CLEAR_ON_MATCH:
                self.counter = (clocks - distance) % self._clocks_to_match(0)
                return
        self.counter = (self.counter + clocks) & WORD_MASK
