"""RTC and backup power domain, LPC176x UM10360 chapter 27."""

BASE = 0x40024000
IRQ = 17
ILR, CCR, CIIR, AMR = 0, 8, 12, 16
SEC, MIN, HOUR, DOM, DOW, DOY, MONTH, YEAR = range(0x20, 0x40, 4)
CALIBRATION, AUXEN, AUX = 0x40, 0x58, 0x5c
FIELDS = (SEC, MIN, HOUR, DOM, DOW, DOY, MONTH, YEAR)
WIDTHS = (6, 6, 5, 5, 3, 9, 4, 12)
MASKS = {ILR: 3, CCR: 0x13, CIIR: 255, AMR: 255, CALIBRATION: 0x3ffff,
         AUXEN: 16, AUX: 16, **dict.fromkeys(range(0x44, 0x58, 4), 0xffffffff)}
for offset, width in zip(FIELDS, WIDTHS):
    MASKS[offset] = MASKS[offset + 0x40] = (1 << width) - 1
MONTH_DAYS = (0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)


class RTC:
    def __init__(self):
        # Give uninitialized fields a reproducible, valid date at virtual power-up.
        self.reg = dict.fromkeys(MASKS, 0)
        self.reg.update({YEAR: 2000, MONTH: 1, DOM: 1, DOY: 1, DOW: 6, AUX: 16})
        self.phase = 0
        self.rate = 0
        self.cal_count = 0
        self.skip_next = False
        self.delayed_alarm = False

    def request_irq(self, machine):
        if machine.active_irq != IRQ and (self.reg[ILR] or self.reg[AUX] & self.reg[AUXEN]):
            machine.pending_irq |= 1 << IRQ

    def read(self, offset):
        r = self.reg
        if offset == 0x14:
            return r[SEC] | r[MIN] << 8 | r[HOUR] << 16 | r[DOW] << 24
        if offset == 0x18:
            return r[DOM] | r[MONTH] << 8 | r[YEAR] << 16
        if offset == 0x1c:
            return r[DOY]
        return r.get(offset, 0)

    def write(self, offset, value, mask):
        mask &= MASKS.get(offset, 0)
        if not mask:
            return
        if offset in (ILR, AUX):
            self.reg[offset] &= ~(value & mask)
            return
        self.reg[offset] = (self.reg[offset] & ~mask) | (value & mask)
        if offset == CCR and self.reg[CCR] & 2:
            self.phase = 0
        if offset == CALIBRATION or (offset == CCR and self.reg[CCR] & 16):
            self.cal_count = 0
            self.skip_next = False

    def advance(self, delta, machine):
        if self.reg[CCR] & 3 != 1 or not delta:
            return
        rate = 1_000_000_000 if machine.realtime else machine.core_clock_hz()
        if self.rate and rate != self.rate:
            self.phase = self.phase * rate // self.rate
        self.rate = rate
        self.phase += delta
        if self.phase < rate:
            return
        seconds, self.phase = divmod(self.phase, rate)
        for _ in range(seconds):
            self.tick()
        self.request_irq(machine)

    def tick(self):
        if self.delayed_alarm:
            self.reg[ILR] |= 2
            self.delayed_alarm = False
        if self.skip_next:
            self.skip_next = False
            return
        calibration = self.reg[CALIBRATION]
        period = calibration & 0x1ffff
        if period and not self.reg[CCR] & 16:
            self.cal_count += 1
            if self.cal_count == period:
                self.cal_count = 0
                if calibration & (1 << 17):
                    self.skip_next = True
                else:
                    self.increment()  # Also check the alarm on the skipped second.
        self.increment()

    def matches(self):
        r = self.reg
        mask = r[AMR]
        return mask != 255 and all(mask & (1 << i) or r[field] == r[field + 0x40]
                                   for i, field in enumerate(FIELDS))

    def increment(self):
        matched = self.matches()
        r = self.reg
        changed = 0
        for bit, field, limit in ((1, SEC, 60), (2, MIN, 60), (4, HOUR, 24)):
            changed |= bit
            r[field] += 1
            if r[field] < limit:
                break
            r[field] = 0
        else:
            changed |= self.midnight()
        if changed & r[CIIR]:
            r[ILR] |= 1
        if not matched and self.matches():
            if self.skip_next:
                self.delayed_alarm = True
            else:
                r[ILR] |= 2

    def midnight(self):
        r = self.reg
        # The hardware tests only the low two year bits, including in 2100.
        leap = r[YEAR] % 4 == 0
        month = r[MONTH]
        days = MONTH_DAYS[month] if 1 <= month <= 12 else 31
        if month == 2 and leap:
            days += 1
        changed = 0x38  # DOM, DOW and DOY are independent counters.
        r[DOW] = (r[DOW] + 1) % 7
        r[DOY] += 1
        if r[DOY] > 365 + leap:
            r[DOY] = 1
        r[DOM] += 1
        if r[DOM] > days:
            r[DOM] = 1
            r[MONTH] += 1
            changed |= 0x40
            if r[MONTH] > 12:
                r[MONTH] = 1
                r[YEAR] = (r[YEAR] + 1) & 0xfff
                changed |= 0x80
        return changed
