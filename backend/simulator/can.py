"""Classic CAN at message granularity, LPC176x UM10360 chapter 16."""
from collections import deque

RAM = 0x40038000
FILTER = 0x4003C000
CENTRAL = 0x40040000
BASES = (0x40044000, 0x40048000)
TX_FLAGS = (2, 1 << 9, 1 << 10)


class AcceptanceFilter:
    def __init__(self):
        self.ram = [0] * 512
        self.reg = [1] + [0] * 10

    def write(self, address, value, mask):
        configurable = self.reg[0] & 3
        if address < FILTER:
            if mask != 0xffffffff:
                return
            index = (address - RAM) // 4
            if configurable:
                self.ram[index] = value
            elif index * 4 < self.reg[3]:
                # In normal mode only the two standard ID disable bits are writable.
                self.ram[index] = (self.ram[index] & ~0x10001000) | (value & 0x10001000)
            return
        index = (address - FILTER) // 4
        if index == 0:
            mask &= 7
        elif configurable and 1 <= index <= 5:
            mask &= 0xffc
        else:
            return
        self.reg[index] = (self.reg[index] & ~mask) | (value & mask)

    def match(self, channel, identifier, extended):
        if self.reg[0] & 2:
            return 1 << 10  # BP
        if self.reg[0] & 1:
            return None
        start, groups, eff, ranges, end = (address // 4 for address in self.reg[1:6])
        if not (start <= groups <= eff <= ranges <= end <= 512):
            return None
        if extended:
            key = channel << 29 | identifier
            index = 2 * (groups - start) + eff - groups
            for pos in range(eff, ranges):
                if self.ram[pos] == key:
                    return index
                index += 1
            for pos in range(ranges, end - 1, 2):
                if self.ram[pos] <= key <= self.ram[pos + 1]:
                    return index
                index += 1
            return None
        key = channel << 13 | identifier
        index = 0
        for pos in range(start, groups):
            for entry in (self.ram[pos] >> 16, self.ram[pos] & 0xffff):
                if entry & 0xf7ff == key:
                    return index
                index += 1
        for pos in range(groups, eff):
            word = self.ram[pos]
            if not word & 0x10001000 and word >> 16 <= key <= word & 0xffff:
                return index
            index += 1
        return None


class Controller:
    def __init__(self, machine, channel):
        self.machine = machine
        self.channel = channel
        self.name = f"CAN{channel + 1}"
        self.reg = {0: 1, 16: 0, 20: 0x1c0000, 24: 96}
        self.rx = deque()
        self.events = 0
        self.overrun = False
        self.tx_errors = self.rx_errors = 0
        self.bus_off = False
        self.failed = 0

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xc4] & (1 << (13 + self.channel)))

    @property
    def active(self):
        return self.powered and not self.reg[0] & 0x11

    def log(self, message):
        if self.machine.buses:
            self.machine.buses.log(self.name, message)

    def interrupt_flags(self):
        return self.events | (self.reg[16] & 1 if self.rx else 0)

    def request_irq(self):
        if self.powered and self.machine.active_irq != 25 and self.interrupt_flags() & 0x7ff:
            self.machine.pending_irq |= 1 << 25

    def signal(self, bits):
        self.events |= bits & self.reg[16]
        self.request_irq()

    def status(self):
        state = 0x3c if self.reg[0] & 1 else 0x0c
        if self.rx:
            state |= 1
        if self.overrun:
            state |= 2
        if max(self.tx_errors, self.rx_errors) >= self.reg[24]:
            state |= 64
        if self.bus_off:
            state |= 128
        return state

    def read(self, offset):
        if not self.powered:
            return 0
        if offset == 8:
            state = self.status() & (~8 if self.failed else 255)
            return state | self.rx_errors << 16 | self.tx_errors << 24
        if offset == 12:
            result = self.interrupt_flags()
            self.events = 0
            return result
        if offset == 28:
            return self.status() * 0x010101 & ~self.failed
        if 32 <= offset <= 44:
            return self.rx[0][(offset - 32) // 4] if self.rx else 0
        return self.reg.get(offset, 0)

    def write(self, offset, value, mask):
        if not self.powered:
            return
        if offset == 4:
            if self.active:
                self.command(value & mask)
            return
        if offset == 8 and self.reg[0] & 1:
            counters = (self.read(8) & ~mask) | (value & mask)
            if not self.bus_off:
                self.rx_errors = counters >> 16 & 255
            if mask & 0xff000000:
                self.tx_errors = counters >> 24 & 255
                if self.tx_errors < 255:
                    self.bus_off = False
            return
        was_reset = self.reg[0] & 1
        if offset == 0:
            mask &= 0xbf if self.reg[0] & 1 else 0xb9
        elif offset == 16:
            mask &= 0x7ff
        elif offset in (20, 24) and self.reg[0] & 1:
            mask &= 0xffc3ff if offset == 20 else 255
        elif 48 <= offset < 96:
            mask &= (0xc00f00ff, 0x1fffffff, 0xffffffff, 0xffffffff)[offset % 16 // 4]
        else:
            return
        self.reg[offset] = (self.reg.get(offset, 0) & ~mask) | (value & mask)
        if offset == 0:
            if self.reg[0] & 1:
                self.reg[0] &= ~16
                self.rx.clear()
                self.events = self.failed = 0
                self.overrun = False
            elif was_reset and self.tx_errors == 255:
                self.enter_bus_off()
            elif self.bus_off:
                # Model the bus-free recovery interval as immediate.
                self.bus_off = False
                self.failed = self.tx_errors = self.rx_errors = 0
                self.signal(4)
        self.request_irq()

    def receive(self, identifier, data, extended, rtr, dlc):
        if not self.active:
            return
        index = self.machine.can.filter.match(self.channel, identifier, extended)
        if index is None:
            self.log(f"Filtered {identifier:X}")
            return
        if len(self.rx) == 2:
            if not self.overrun:
                self.overrun = True
                self.signal(8)
                self.log("RX overrun")
            return
        info = extended << 31 | rtr << 30 | dlc << 16 | index
        payload = 0 if rtr else int.from_bytes(bytes(data), "little")
        self.rx.append((info, identifier, payload & 0xffffffff, payload >> 32))
        self.log(f"RX {identifier:X}  " + ("RTR" if rtr else bytes(data).hex(" ").upper()))
        self.signal(0x100)

    def priority(self, slot):
        base = 48 + slot * 16
        info = self.reg.get(base, 0)
        if self.reg[0] & 8:
            return info & 255
        identifier = self.reg.get(base + 4, 0)
        return identifier if info >> 31 else (identifier & 0x7ff) << 18

    def command(self, value):
        if value & 4 and self.rx:
            self.rx.popleft()
            self.request_irq()
        if value & 8:
            self.overrun = False
        if not value & 0x11 or self.reg[0] & 2:
            return
        slots = [slot for slot in range(3) if value & (32 << slot)]
        if not slots:
            return
        slot = min(slots, key=self.priority)
        base = 48 + slot * 16
        info, identifier, low, high = (self.reg.get(base + i, 0) for i in (0, 4, 8, 12))
        extended, rtr = bool(info >> 31), bool(info & (1 << 30))
        identifier &= 0x1fffffff if extended else 0x7ff
        dlc = info >> 16 & 15
        data = [] if rtr else list((low | high << 32).to_bytes(8, "little")[:dlc])
        buses = self.machine.buses
        peers = buses.can_devices(self.name) if buses else set()
        complete = 8 << (slot * 8)
        if not peers and not self.reg[0] & 4:
            self.failed |= complete
            self.no_ack()
            return
        self.failed &= ~complete
        previous = self.tx_errors
        self.tx_errors = max(0, previous - 1)
        if previous == 128 and self.rx_errors < 128:
            self.signal(32)
        if previous == self.reg[24] and self.rx_errors < self.reg[24]:
            self.signal(4)
        if buses:
            buses.last[self.name] = dict(id=identifier, extended=extended, rtr=rtr, data=data)
        self.log(f"TX {identifier:X}  " + ("RTR" if rtr else bytes(data).hex(" ").upper()))
        if value & 16:
            self.receive(identifier, data, extended, rtr, dlc)
        other = self.machine.can.controllers[1 - self.channel]
        if peers and other.active and peers.intersection(buses.can_devices(other.name)):
            other.receive(identifier, data, extended, rtr, dlc)
        self.signal(TX_FLAGS[slot] | 0x100)

    def enter_bus_off(self):
        self.bus_off = True
        self.reg[0] |= 1
        self.tx_errors, self.rx_errors = 127, 0
        self.rx.clear()
        self.overrun = False
        self.failed = 0
        self.signal(4)

    def no_ack(self):
        # One unsuccessful attempt per command, no autonomous bit-level retries.
        before = self.tx_errors
        # On an isolated bus an error-passive sender sees no dominant ACK.
        if self.tx_errors < 128:
            self.tx_errors += 8
        events = 0x80
        if before < self.reg[24] <= self.tx_errors:
            events |= 4
        if before < 128 <= self.tx_errors:
            events |= 32
        self.events |= 0xd9 << 16
        self.signal(events)
        self.log("TX no ACK")


class CAN:
    def __init__(self, machine):
        self.filter = AcceptanceFilter()
        self.controllers = (Controller(machine, 0), Controller(machine, 1))

    def read(self, address):
        if RAM <= address < RAM + 2048:
            return self.filter.ram[(address - RAM) // 4]
        if FILTER <= address <= FILTER + 40:
            return self.filter.reg[(address - FILTER) // 4]
        if CENTRAL <= address <= CENTRAL + 8:
            bits = {0: (5, 2, 3), 4: (4, 0, 1), 8: (6, 7)}[address - CENTRAL]
            result = 0
            for channel, controller in enumerate(self.controllers):
                state = controller.read(8)
                if controller.reg[0] & 1:
                    state &= ~0x30
                for index, bit in enumerate(bits):
                    result |= ((state >> bit) & 1) << (8 * index + channel)
            return result
        for base, controller in zip(BASES, self.controllers):
            if base <= address < base + 96:
                return controller.read(address - base)
        return None

    def write(self, address, value, mask):
        if RAM <= address < RAM + 2048 or FILTER <= address <= FILTER + 40:
            self.filter.write(address, value, mask)
            return True
        if CENTRAL <= address <= CENTRAL + 8:
            return True
        for base, controller in zip(BASES, self.controllers):
            if base <= address < base + 96:
                controller.write(address - base, value, mask)
                return True
        return False
