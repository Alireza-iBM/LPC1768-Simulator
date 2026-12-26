"""LPC1768 Timer0–3. Accumulate PCLK cycles between board observations."""
WORD_MASK = 0xFFFFFFFF
REGISTER_MASKS = {0x00: 0x3F, 0x04: 0x03, 0x14: 0xFFF, 0x28: 0x3F, 0x3C: 0xFFF, 0x70: 0xF}
OFFSETS = frozenset(range(0, 0x34, 4)) | {0x3C, 0x70}


class Timer:
    def __init__(self, machine, base, irq, power_bit):
        self.machine = machine
        self.base = base
        self.irq = irq
        self.power_bit = power_bit
        self.dma_requests = 0
        self.serviced_matches = 0
        self.reset_on_increment = False
        self.capture_pins = [None, None]
        self.capture_levels = [None, None]
        self.sampled_levels = [None, None]

    def read(self, offset):
        return self.machine.regs.get(self.base + offset, 0)

    def set(self, offset, value):
        self.machine.regs[self.base + offset] = value

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xC4] & (1 << self.power_bit))

    @property
    def running(self):
        return self.read(4) == 1

    def needs_clock(self):
        return self.powered and (self.running or bool(self.read(0x28) and not self.read(4) & 2))

    def write(self, offset, value, mask):
        if offset in (0x2C, 0x30):
            return  # capture registers are read-only
        mask &= REGISTER_MASKS.get(offset, WORD_MASK)
        value &= mask
        old = self.read(offset)
        if offset == 0:
            self.set(offset, old & ~value)
            self.dma_requests &= ~value
            return
        new = (old & ~mask) | value
        if offset in (8, 0x10) and self.read(4) & 2:
            return  # TC and PC remain in reset
        self.set(offset, new)
        if offset == 4:
            if new & 2:
                self._reset_counter()
            elif new & 1 and not old & 1:
                # A stop-on-match leaves TC at the matched value. Resuming
                # must advance from it without servicing that equality again.
                self.sampled_levels[:] = self.capture_levels
        elif offset == 8:
            self.serviced_matches = 0
            self.reset_on_increment = False
        elif offset == 0x70 and new != old:
            self.sampled_levels[:] = self.capture_levels
        elif offset == 0x3C:
            for channel in range(4):
                bit = 1 << channel
                if (old ^ new) & bit:
                    self.machine.adc.observe_match(self.base, channel, bool(old & bit), bool(new & bit))
        elif 0x18 <= offset <= 0x24 and new != old:
            self.serviced_matches &= ~(1 << ((offset - 0x18) // 4))

    def observe_capture(self, channel, pin, level):
        # A newly selected pin establishes a baseline. Changing PINSEL or
        # turning power on does not replay a transition on a disconnected pad.
        if self.capture_pins[channel] != pin or not self.powered:
            self.capture_pins[channel] = pin
            self.sampled_levels[channel] = level
        self.capture_levels[channel] = level

    def request_irq(self):
        if self.powered and self.read(0) and self.machine.active_irq != self.irq:
            self.machine.pending_irq |= 1 << self.irq

    def advance(self, clocks):
        if not clocks:
            return
        ctcr = self.read(0x70)
        mode, source = ctcr & 3, ctcr >> 2
        if self.sampled_levels != self.capture_levels:
            count_edge = self._sample_capture(mode, source)
            # The input edge is compared on the first PCLK of the interval.
            # A count caused by that edge can match on the following PCLK.
            self._advance_matches(1, count_pclk=not mode, following_clocks=clocks - 1)
            if count_edge and self.running:
                if self.reset_on_increment and self.read(0x10) == self.read(0xC):
                    self._reset_counter()
                else:
                    self._increment(1)
            clocks -= 1
        self._advance_matches(clocks, count_pclk=not mode)

    def _sample_capture(self, mode, source):
        ccr = self.read(0x28)
        count_edge = False
        for channel, (before, level) in enumerate(zip(self.sampled_levels, self.capture_levels)):
            if before is None or level is None or before == level:
                continue
            edge = 1 if level else 2
            if mode and source == channel:
                count_edge = bool(mode & edge)
                continue
            config = (ccr >> (3 * channel)) & 7
            if config & edge:
                self.set(0x2C + 4 * channel, self.read(8))
                if config & 4:
                    self.set(0, self.read(0) | (1 << (4 + channel)))
                    self.request_irq()
        self.sampled_levels[:] = self.capture_levels
        return count_edge

    def _reset_counter(self):
        self.set(8, 0)
        self.set(0x10, 0)
        self.serviced_matches = 0
        self.reset_on_increment = False

    def _increment(self, clocks):
        if not clocks:
            return
        pc, pr = self.read(0x10), self.read(0xC)
        first_increment = ((pr - pc) & WORD_MASK) + 1
        if clocks < first_increment:
            self.set(0x10, (pc + clocks) & WORD_MASK)
            return
        additional, remainder = divmod(clocks - first_increment, pr + 1)
        self.set(0x10, remainder)
        self.set(8, (self.read(8) + 1 + additional) & WORD_MASK)
        self.serviced_matches = 0

    def _apply_matches(self, channels, repetitions=1, *, clocks_after=0, batch_period=0):
        mcr, emr = self.read(0x14), self.read(0x3C)
        flags = self.read(0)
        reset = stop = False
        adc_edge = None
        adc = self.machine.adc
        adc_source = adc.trigger_source
        for channel in channels:
            bit = 1 << channel
            action = (mcr >> (3 * channel)) & 7
            if action & 1:
                flags |= bit
            reset |= bool(action & 2)
            stop |= bool(action & 4)
            old_level = bool(emr & bit)
            output = (emr >> (4 + 2 * channel)) & 3
            if output == 1:
                emr &= ~bit
            elif output == 2:
                emr |= bit
            elif output == 3 and repetitions & 1:
                emr ^= bit
            if output and adc_source > 3 and adc.MATCH_TRIGGERS.get((self.base, channel)) == adc_source:
                after = clocks_after
                if batch_period:
                    # In a batch, the channel's first match is at its compare
                    # count, followed by one PCLK for match actions.
                    match = self.read(0x18 + channel * 4)
                    after -= match * (self.read(0xC) + 1) + 1
                new = bool(emr & bit)
                if output == 3:
                    new = not old_level  # first edge, not the parity of the batch
                adc_edge = (channel, old_level, new, after, batch_period if output == 3 else 0, repetitions)
            if channel < 2:
                self.dma_requests |= bit
            self.serviced_matches |= bit
        self.set(0, flags)
        self.set(0x3C, emr)
        if adc_edge is not None:
            channel, before, level, after, period, count = adc_edge
            adc.observe_match(self.base, channel, before, level,
                              clocks_after=after, period=period, repetitions=count)
        self.request_irq()
        return reset, stop

    def _advance_matches(self, clocks, *, count_pclk, following_clocks=0):
        if not clocks or not self.running:
            return
        mcr, emr = self.read(0x14), self.read(0x3C)
        matches = [(channel, self.read(0x18 + 4 * channel)) for channel in range(4)
                   if channel < 2 or (mcr >> (3 * channel)) & 7 or (emr >> (4 + 2 * channel)) & 3]
        pr = self.read(0xC)

        while clocks:
            counter, pc = self.read(8), self.read(0x10)
            first_increment = ((pr - pc) & WORD_MASK) + 1
            next_match = clocks + 1
            channels = []
            for channel, value in matches:
                distance = (value - counter) & WORD_MASK
                if distance == 0 and not self.serviced_matches & (1 << channel):
                    wait = 1
                elif count_pclk:
                    increments = distance or (1 << 32)
                    wait = first_increment + (increments - 1) * (pr + 1) + 1
                else:
                    continue
                if wait < next_match:
                    next_match, channels = wait, [channel]
                elif wait == next_match:
                    channels.append(channel)
            # Figure 115: assert the flag after equality, but hold the
            # matching TC for its full prescaled interval before resetting.
            reset_clock = first_increment if count_pclk and self.reset_on_increment else clocks + 1
            if reset_clock < next_match and reset_clock <= clocks:
                self._reset_counter()
                clocks = self._batch_reset_periods(clocks - reset_clock, matches, mcr, pr, following_clocks)
                continue
            if next_match > clocks:
                if count_pclk:
                    self._increment(clocks)
                return
            if count_pclk:
                self._increment(next_match - 1)
            clocks -= next_match
            reset, stop = self._apply_matches(channels, clocks_after=clocks + following_clocks)
            self.reset_on_increment |= reset
            if stop:
                if self.reset_on_increment:
                    self._reset_counter()
                self.set(4, self.read(4) & ~1)
                return
            if count_pclk:
                if self.reset_on_increment and self.read(0x10) == pr:
                    self._reset_counter()
                    clocks = self._batch_reset_periods(clocks, matches, mcr, pr, following_clocks)
                else:
                    self._increment(1)

    def _batch_reset_periods(self, clocks, matches, mcr, pr, following_clocks):
        # With TC=PC=0, each complete reset period visits the same
        # matches. Coalesce flags and count toggle parity across the batch.
        resets = [value for channel, value in matches if mcr & (2 << (3 * channel))]
        if not resets:
            return clocks
        limit = min(resets)
        period = (limit + 1) * (pr + 1)
        if clocks < period:
            return clocks
        reached = [channel for channel, value in matches if value <= limit]
        if any(mcr & (4 << (3 * channel)) for channel in reached):
            return clocks
        repeats, remaining = divmod(clocks, period)
        self._apply_matches(reached, repeats, clocks_after=clocks + following_clocks,
                            batch_period=period)
        self.serviced_matches = 0
        return remaining
