"""OM11043 serial wiring, virtual memories and CAN peers."""
from collections import deque

# Base, PCONP bit, pin function, DIP or direct pad suffixes in socket order.
ROUTES = {
    'I2C0': (0x4001C000, 7, 1, ('0.27','0.28')),
    'I2C1': (0x4005C000, 19, 3, (9,10)),
    'I2C2': (0x400A0000, 26, 2, (28,27)),
    'SSP1': (0x40030000, 10, 2, (7,6,5)),
    'SSP0': (0x40088000, 21, 2, (13,12,11)),
    'SPI':  (0x40020000, 8, 3, (13,12,11)),
    'CAN1': (0x40044000, 13, 1, (9,10)),
    'CAN2': (0x40048000, 14, 2, (30,29)),
}
SOCKETS = {'I2C':'SDA SCL', 'SPI':'CLK SO SI CS', 'CAN':'TX RX'}
CAN_ALTERNATES = {'CAN1': (3, ('P0.21', 'P0.22')), 'CAN2': (1, ('P2.7', 'P2.8'))}


class Buses:
    def __init__(self, machine):
        self.m = machine
        self.events = deque(maxlen=64)
        self.seq = 0
        self.eeprom = bytearray([255]*256)
        self.ram = bytearray(65536)
        self.memories = {'I2C':self.eeprom,'SPI':self.ram}
        self.pointers = {}
        self.spi_modes = {}
        self.spi_device = None
        self.selected = None
        self.command = []
        self.position = 0
        self.last = {}

    def log(self, name, message):
        self.seq += 1
        self.events.append([self.seq,name,message])

    def can_devices(self, name):
        return {device for device in self.m.board.instances("CAN")
                if self.pins(name, device) == "Connected"}

    def i2c_nets(self, name):
        board = self.m.board
        _, _, func, dips = ROUTES[name]
        for dip, alternate in zip(dips, ("P0.19", "P0.20")):
            pads = ["P" + str(dip)]
            if name == "I2C1":
                pads.append(alternate)
            enabled = [pad for pad in pads if self.m.function(*board.pads[pad]) == func]
            yield next((net for pad in enabled for net in board.nets if pad in net), set())

    def linked(self, master, slave):
        data, clock = self.i2c_nets(master)
        return bool(data and clock and data != clock and
                    not (data | clock).intersection({"G", "V", "S1", "S2"}) and
                    (data, clock) == tuple(self.i2c_nets(slave)))

    def spi_pads(self, name):
        _, _, function, dips = ROUTES[name]
        pads = [f"P{dip}" for dip in dips]
        pads.append("P8" if name == "SSP1" else "P14")
        alternatives = {"SSP0": (3, ("P1.20", "P1.23", "P1.24", "P1.21")),
                        "SSP1": (2, ("P1.31",))}
        alternate_mode, alternate_pads = alternatives.get(name, (0, ()))
        for index, pad in enumerate(pads):
            if self.m.function(*self.m.board.pads[pad]) == function:
                continue
            pads[index] = None
            if index < len(alternate_pads):
                alternate = alternate_pads[index]
                if self.m.function(*self.m.board.pads[alternate]) == alternate_mode:
                    pads[index] = alternate
        return pads

    def pins(self,name,device=None):
        kind = 'I2C' if name.startswith('I2C') else 'CAN' if name.startswith('CAN') else 'SPI'
        if device is None:
            results=[self.pins(name,d) for d in self.m.board.instances(kind) or [kind]]
            return 'Connected' if 'Connected' in results else results[0]
        _,bit,func,dips = ROUTES[name]
        board = self.m.board
        if not self.m.regs.get(self.m.SC+0xc4,0)&(1<<bit):
            return 'Power off'
        nets = self.i2c_nets(name) if kind == 'I2C' else None
        spi_pads = self.spi_pads(name) if kind == 'SPI' else None
        for index, (dip, socket) in enumerate(zip(dips, SOCKETS[kind].split())):
            pad = 'P'+str(dip)
            if nets is not None:
                net = next(nets)
            elif spi_pads is not None:
                if not spi_pads[index]:
                    return f'PINSEL {pad}'
                pad = spi_pads[index]
                net = next((g for g in board.nets if pad in g),set())
            elif kind == 'CAN':
                alternate_mode, alternate_pads = CAN_ALTERNATES[name]
                choices = [(pad, func), (alternate_pads[index], alternate_mode)]
                enabled = [pin for pin, mode in choices if self.m.function(*board.pads[pin]) == mode]
                if not enabled:
                    return f'PINSEL {pad}'
                net = next((g for g in board.nets if g.intersection(enabled) and device+'.'+socket in g), set())
            elif self.m.function(*board.pads[pad]) != func:
                return f'PINSEL {pad}'
            else:
                net = next((g for g in board.nets if pad in g),set())
            if device+'.'+socket not in net:
                return f'Wire {pad} to {socket}'
            if (any(node.split('.')[0] in board.instances(kind) and not node.endswith('.'+socket)
                    for node in net) or net & {'G','V','S1','S2'} or board.generator(net)):
                return 'Bus short'
        return 'Connected'

    def chip_select(self,route):
        levels=self.m.board.resolve()[0]
        active=[d for d in self.m.board.instances('SPI')
                if levels.get(d+'.CS')==0 and self.pins(route,d)=='Connected']
        return active[0] if len(active)==1 else None

    def observe(self):
        if self.selected and self.chip_select(self.selected)!=self.spi_device:
            self.command.clear()
            self.selected = self.spi_device = None

    def snapshot(self):
        devices={d:[n for n in ROUTES if (n.startswith(kind) if kind!='SPI' else n.startswith('S'))
                    and self.pins(n,d)=='Connected']
                 for kind in SOCKETS for d in self.m.board.instances(kind)}
        return dict(events=list(self.events),routes={n:self.pins(n) for n in ROUTES},devices=devices,
                    selected=self.selected,last=self.last.copy(),count=self.seq,
                    spiModes={part: self.spi_modes.get(part, "ram")
                              for part in self.m.board.instances("SPI")})

    def exchange(self, master, word):
        """Exchange a frame over virtual clock, MISO, MOSI and active-low select."""
        board = self.m.board
        if self.m.auto_wiring:
            self.m.auto_wiring.spi_transfer(self.m, master.name)
        pads = self.spi_pads(master.name)[:3]
        if all(pads):
            for peer in self.m.spi.values():
                if peer is master or not peer.powered or not peer.slave or peer.width != master.width:
                    continue
                inputs = self.spi_pads(peer.name)
                select = inputs[3]
                if not all(inputs):
                    continue
                if all(any(a in net and b in net for net in board.nets) for a,b in zip(pads,inputs)):
                    if board.resolve()[0].get(select) == 0:
                        return peer.slave_exchange(word)
            if any(pads[1] in net and pads[2] in net for net in board.nets):
                return word
        if master.width == 8:
            return self.memory_byte(master.name, word)
        if master.width == 16:
            high = self.memory_byte(master.name, word >> 8)
            return (high << 8) | self.memory_byte(master.name, word & 255)
        return (1 << master.width) - 1

    def set_spi_mode(self, device, mode):
        if device not in self.m.board.instances("SPI") or mode not in ("ram", "register"):
            raise ValueError('Choose a placed SPI device and a valid protocol.')
        self.spi_modes[device] = mode
        if self.spi_device == device:
            self.command.clear()
            self.selected = self.spi_device = None

    def memory_byte(self, n, data):
        reply = 0xff
        if (device := self.chip_select(n)):
            if self.selected!=n or self.spi_device!=device:
                self.spi_device=device
                if device not in self.memories: self.memories[device]=bytearray(65536)
                self.command.clear()
                self.selected=n
            if self.spi_modes.get(device) == "register":
                if not self.command:
                    self.command.append(data)
                    self.position = data & 0x7F
                else:
                    if self.command[0] & 0x80:
                        reply = self.memories[device][self.position]
                    else:
                        self.memories[device][self.position] = data
                    self.position = (self.position + 1) & 0x7F
            elif len(self.command)<3:
                self.command.append(data)
                if len(self.command)==3:
                    self.position=self.command[1]*256+self.command[2]
            else:
                if self.command[0]==2:
                    self.memories[device][self.position]=data
                elif self.command[0]==3:
                    reply=self.memories[device][self.position]
                self.position=(self.position+1)&65535
        else:
            self.log(n,'No device / CS high')
        self.log(n,f'MOSI {data:02X}   MISO {reply:02X}')
        return reply

    def receive(self,n,identifier,data,extended=False,rtr=False):
        if n not in ('CAN1','CAN2') or type(extended) is not bool or type(rtr) is not bool:
            raise ValueError('Invalid CAN channel or flags.')
        if type(identifier) is not int or not 0<=identifier<=(0x1fffffff if extended else 0x7ff):
            raise ValueError('Invalid CAN ID.')
        if not isinstance(data,list) or len(data)>8 or any(type(x) is not int or not 0<=x<=255 for x in data):
            raise ValueError('Use 0–8 bytes.')
        controller = self.m.can.controllers[0 if n == 'CAN1' else 1]
        if not controller.active or not self.can_devices(n):
            raise ValueError('Check CAN wiring, power, pin selection and reset mode.')
        controller.receive(identifier, data, extended, rtr, len(data))
