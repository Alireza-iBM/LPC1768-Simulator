"""LPC176x I2C register and byte timing model (UM10360 chapter 19)."""

AA, SI, STO, STA, ENABLE = 4, 8, 16, 32, 64
BASES = (0x4001C000, 0x4005C000, 0x400A0000)
POWER_BITS = (7, 19, 26)
ADDRESS_REGS = (12, 32, 36, 40)
MASKS = {8: 0xff, 16: 0xffff, 20: 0xffff, 28: 7,
         **dict.fromkeys(ADDRESS_REGS, 0xff), **dict.fromkeys(range(48, 64, 4), 0xfe)}


class I2C:
    def __init__(self, machine, number):
        self.machine = machine
        self.number = number
        self.name = f"I2C{number}"
        self.base = BASES[number]
        self.irq = 10 + number
        self.reg = {0: 0, 4: 0xf8, 8: 0, 16: 4, 20: 4}
        self.remaining = 0
        self.fraction = 0
        self.operation = None
        self.device = None
        self.peer = None
        self.data = 0
        self.general_call = False
        self.monitors = []

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xc4] & (1 << POWER_BITS[self.number]))

    def request_irq(self):
        if self.reg[0] & SI and self.powered and self.machine.active_irq != self.irq:
            self.machine.pending_irq |= 1 << self.irq

    def read(self, offset):
        return self.reg.get(offset, 0) if self.powered else 0

    def write(self, offset, value, mask):
        if not self.powered:
            return
        if offset in MASKS:
            mask &= MASKS[offset]
            self.reg[offset] = (self.reg.get(offset, 0) & ~mask) | (value & mask)
            return
        flags = self.reg[0]
        if offset == 0:
            self.reg[0] |= value & mask & 0x7c
        elif offset == 24:
            self.reg[0] &= ~(value & mask & 0x6c)
        else:
            return
        control = self.reg[0]
        if not control & ENABLE:
            self.reg[0] &= ~(SI | STO)
            self.reg[4] = 0xf8
            self.operation = self.peer = self.device = None
            self.monitors.clear()
            self.remaining = self.fraction = 0
            return
        if self.reg.get(28, 0) & 1 and not control & SI:
            self.reg[4] = 0xf8
            return
        if control & SI or self.operation:
            return
        status = self.reg[4]
        if control & STO:
            self.schedule("STOP")
        elif control & STA:
            self.schedule("RESTART" if status in (8, 16, 0x18, 0x20, 0x28, 0x30, 0x40, 0x48, 0x50, 0x58) else "START")
        elif flags & SI:
            if status in (8, 16, 0x18, 0x28, 0x40, 0x50):
                self.schedule(status)
            else:
                self.reg[4] = 0xf8

    def schedule(self, operation):
        self.operation = operation
        self.data = self.reg[8]
        # One SCL period for a bus condition, nine for a byte plus ACK.
        periods = 9 if isinstance(operation, int) else 1
        self.remaining = periods * max(1, self.reg[16] + self.reg[20])
        self.reg[4] = 0xf8
        self.fraction = 0

    def advance(self, delta):
        if not self.operation or not self.powered or self.reg[0] & SI:
            return
        if (self.peer and self.peer.powered and self.peer.reg[0] & SI
                and self.machine.buses.linked(self.name, self.peer.name)):
            return  # Addressed slave is stretching SCL.
        for monitor in self.monitors:
            if self.monitor_connected(monitor) and monitor.reg[28] & 2 and monitor.reg[0] & SI:
                return
        hz = self.machine.peripheral_clock_hz(self.base)
        if self.machine.realtime:
            clocks, self.fraction = divmod(self.fraction + delta * hz, 1_000_000_000)
        else:
            divider = max(1, self.machine.core_clock_hz() // hz)
            clocks, self.fraction = divmod(self.fraction + delta, divider)
        self.remaining -= clocks
        if self.remaining <= 0:
            self.complete()

    def signal(self, status, message):
        self.reg[4] = status
        self.reg[0] |= SI
        self.request_irq()
        if self.machine.buses:
            self.machine.buses.log(self.name, f"{message}  [0x{status:02X}]")

    def accepts(self, address):
        ready = self.reg[0] & (ENABLE | AA | SI) == (ENABLE | AA)
        return (self.powered and ready and not self.operation and not self.reg.get(28, 0) & 1
                and self.matches(address))

    def matches(self, address):
        for index, offset in enumerate(ADDRESS_REGS):
            own = self.reg.get(offset, 0)
            if address < 2:
                if address == 0 and own & 1:
                    return True
            elif own & 0xfe and not ((own ^ address) & 0xfe & ~self.reg.get(48 + index * 4, 0)):
                return True
        return False

    def monitor_connected(self, monitor):
        return (monitor.powered and monitor.reg[0] & ENABLE and monitor.reg.get(28, 0) & 1
                and self.machine.buses.linked(self.name, monitor.name))

    def monitor_byte(self, data, status):
        for monitor in self.monitors:
            if self.monitor_connected(monitor):
                monitor.reg[8] = monitor.reg[44] = data
                monitor.signal(status, f"Monitor {data:02X}")

    def address(self):
        buses = self.machine.buses
        read = self.data & 1
        if buses:
            self.monitors = [
                other for other in self.machine.i2c.values()
                if other is not self and self.monitor_connected(other)
                and (other.reg[28] & 4 or other.matches(self.data))
            ]
            self.monitor_byte(self.data, 0xa8 if read else 0x60)
        index = (self.data >> 1) - 0x50
        device = "I2C" if index == 0 else f"I2C#{index + 1}"
        if buses and device in self.machine.board.parts and buses.pins(self.name, device) == "Connected":
            self.device = device
            if device not in buses.memories:
                buses.memories[device] = bytearray([255] * 256)
        elif buses:
            for peer in self.machine.i2c.values():
                if peer is not self and peer.accepts(self.data) and buses.linked(self.name, peer.name):
                    self.peer = peer
                    self.general_call = self.data == 0
                    peer.reg[8] = peer.reg[44] = self.data
                    peer.signal(0x70 if self.data == 0 else (0xa8 if read else 0x60), "Addressed")
                    break
        ack = bool(self.device or self.peer)
        status = (0x40 if read else 0x18) + (0 if ack else 8)
        self.signal(status, f"0x{self.data >> 1:02X} " + ("R " if read else "W ") + ("ACK" if ack else "NACK"))

    def arbitrate(self):
        # SDA is wired-AND. At the first differing bit the lower byte wins.
        buses = self.machine.buses
        for other in self.machine.i2c.values():
            if (other is self or other.operation != self.operation or not other.powered
                    or self.data == other.data or not buses.linked(self.name, other.name)):
                continue
            loser = self if self.data > other.data else other
            loser.operation = loser.peer = loser.device = None
            loser.remaining = 0
            loser.signal(0x38, "Arbitration lost")
            if loser is self:
                return False
        return True

    def complete(self):
        operation = self.operation
        buses = self.machine.buses
        if buses and operation in (8, 16, 0x18, 0x28) and not self.arbitrate():
            return
        self.operation = None
        if isinstance(operation, str):
            if (self.peer and self.peer.powered and self.peer.reg[0] & ENABLE
                    and buses.linked(self.name, self.peer.name)):
                self.peer.signal(0xa0, operation)
            for monitor in self.monitors:
                if self.monitor_connected(monitor) and monitor.reg[4] not in (0xc0, 0xc8):
                    monitor.signal(0xa0, operation)
            self.monitors.clear()
            self.peer = self.device = None
            if operation == "STOP":
                self.reg[0] &= ~STO
                if buses:
                    buses.log(self.name, "STOP")
                if self.reg[0] & STA:
                    self.schedule("START")
            else:
                self.signal(8 if operation == "START" else 16, operation)
            return
        if operation in (8, 16):
            self.address()
            return
        if self.peer and not (self.peer.powered and self.peer.reg[0] & ENABLE
                              and buses.linked(self.name, self.peer.name)):
            self.peer = None
        if self.device and buses.pins(self.name, self.device) != "Connected":
            self.device = None
        if operation in (0x18, 0x28):
            self.transmit(operation)
        else:
            self.receive()

    def transmit(self, operation):
        buses = self.machine.buses
        if self.peer:
            ack = self.peer.reg[0] & AA
            self.peer.reg[8] = self.peer.reg[44] = self.data
            status = 0x90 if self.general_call else 0x80
            self.peer.signal(status if ack else status + 8, "Receive")
            if not ack:
                self.peer = None
        elif self.device:
            ack = True
            if operation == 0x18:
                buses.pointers[self.device] = self.data
            else:
                pointer = buses.pointers[self.device]
                buses.memories[self.device][pointer] = self.data
                buses.pointers[self.device] = (pointer + 1) & 255
        else:
            ack = False
        self.monitor_byte(self.data, 0x80 if ack else 0x88)
        self.signal(0x28 if ack else 0x30, f"Write {self.data:02X}")

    def receive(self):
        buses = self.machine.buses
        ack = self.reg[0] & AA
        if self.peer:
            data = self.peer.reg[8]
            last = not self.peer.reg[0] & AA
            self.peer.signal((0xc8 if last else 0xb8) if ack else 0xc0, "Transmit")
            if last or not ack:
                self.peer = None
        elif self.device:
            pointer = buses.pointers.get(self.device, 0)
            data = buses.memories[self.device][pointer]
            buses.pointers[self.device] = (pointer + 1) & 255
        else:
            data = 0xff
        self.reg[8] = self.reg[44] = data
        self.monitor_byte(data, 0xb8 if ack else 0xc0)
        if not ack:
            self.monitors.clear()
        self.signal(0x50 if ack else 0x58, f"Read {data:02X}")
