from __future__ import annotations

import json
import re
from .instruments import Instruments
from pathlib import Path


MAPPING_PATH = (
    Path(__file__).resolve().parents[1]
    / "board"
    / "mbed_om11043_mapping.json"
)


from .buses import SOCKETS

MODULES = {
    **SOCKETS,
    'LED': 'IN',
    'LA': 'D0 D1 D2 D3 D4 D5 D6 D7',
    'DMM': 'V COM',
    'GEN': 'OUT',
    'SERVO': 'SIG',
    'LCD': 'RS E D4 D5 D6 D7',
    'SEG': 'A B C D E F G DP',
    'RGB': 'R G B',
    'KEY': 'R1 R2 R3 R4 C1 C2 C3 C4',
    'POT': 'OUT',
    'SCOPE': 'CH1 CH2',
    'ESP': 'TX RX VCC GND EN RST IO0 IO2',
    'BT': 'TX RX',
}


class MbedBoard:
    def __init__(self, machine):
        self.machine = machine
        self.mapping = json.loads(
            MAPPING_PATH.read_text(encoding="utf-8")
        )

        self.model = self.mapping["board"]["model"]
        self.name = self.mapping["board"]["name"]
        self.warnings = []
        self.inputs = {}
        self.pads = {'P'+d: tuple(map(int, gpio[1:].split('.')))
                     for d, gpio in self.dip_gpio_mapping().items()}
        # The DIP header and direct port names address the same electrical node.
        self.aliases = {gpio: 'P'+dip for dip,gpio in self.dip_gpio_mapping().items()}
        self.aliases.update({v:k for k,v in self.aliases.items()})
        self.pads.update({f'P{port}.{bit}': (port,bit)
                          for port in range(5) for bit in range(32)})
        self.terminals = set(self.pads) | {'V', 'G', 'S1', 'S2', 'LED1', 'LED2'} | {
            f'{row}{col}' for row in 'ABCDEF' for col in range(1, 17)}
        self.switches = {'S1': 0, 'S2': 0}
        self.wires = []
        self.nets = []
        self.parts = {}
        self.pots = {}
        self.keys = {}
        self.displays = {}
        self.tools = Instruments(self)
        self.banks = {'': self.tools}
        self.bluetooth_ports = {}

    def instances(self, kind):
        return [n for n in self.parts if n.split('#')[0] == kind]

    def generator(self, net):
        return next((self.banks[n[3:]] for n in self.instances('GEN') if n+'.OUT' in net), None)

    def pot_source(self, net):
        return next((self.pots[n] for n in self.pots if n+'.OUT' in net), None)

    def component(self, op, data):
        name = data.get('part')
        if not isinstance(name,str) or not re.fullmatch(r'[A-Z0-9]+(?:#(?:[2-9]|[1-9][0-9]+))?',name):
            raise ValueError('Invalid module ID.')
        kind = name.split('#')[0]
        if kind not in MODULES:
            raise ValueError('Unknown module.')
        suffix = name[len(kind):]
        pins = {f'{name}.{pin}' for pin in MODULES[kind].split()}
        if op == 'place':
            slot = data.get('position', data.get('slot'))
            if isinstance(slot,list):
                if (len(slot)!=2 or any(type(v) is not int for v in slot)
                        or not -500 <= slot[0] <= 500 or not -78 <= slot[1] <= 644):
                    raise ValueError('Invalid module position.')
                slot = slot.copy()
            elif type(slot) is not int or not 0 <= slot < 6:
                raise ValueError('Choose a module position.')
            if slot in self.parts.values() and self.parts.get(name) != slot:
                raise ValueError('Choose an empty position.')
            if name in self.parts:
                self.parts[name] = slot
                return  # Moving a part must not reset its connections or trace.
            self.parts[name] = slot
            if kind=='POT': self.pots[name]=50
            if kind=='KEY': self.keys[name]=None
            if kind=='LCD' and suffix: self.displays[name]=type(self.machine.lcd)()
            if kind in ('GEN','SCOPE','SERVO','DMM','LA') and suffix not in self.banks:
                self.banks[suffix]=Instruments(self,suffix)
            self.terminals.update(pins)
        elif name not in self.parts:
            raise ValueError('Place the module first.')
        elif op == 'detach':
            del self.parts[name]
            if kind == 'SPI':
                self.machine.buses.spi_modes.pop(name, None)
            self.terminals.difference_update(pins)
            self.wires = [w for w in self.wires if not pins.intersection(w)]
            self.keys.pop(name,None)
            self.pots.pop(name,None)
            self.displays.pop(name,None)
            if kind=='GEN': self.banks[suffix].generator=Instruments(self).generator
            if suffix and not any(k+suffix in self.parts for k in ('GEN','SCOPE','SERVO','DMM','LA')):
                self.banks.pop(suffix,None)
            if name == 'LCD':
                self.machine.lcd = type(self.machine.lcd)()
        elif kind == 'KEY':
            key = data.get('value')
            if key is not None and (type(key) is not int or not 0 <= key < 16):
                raise ValueError('Invalid key.')
            self.keys[name] = key
        elif kind == 'POT':
            value = data.get('value')
            if type(value) is not int or not 0 <= value <= 100:
                raise ValueError('Invalid wiper position.')
            self.pots[name] = value
        else:
            raise ValueError('No control for this module.')
        self.rebuild()

    def analog_voltage(self, terminal):
        grouped = next((net for net in self.nets if terminal in net), {terminal})
        sources = {'V': 3.3, 'G': 0.0, **{n: v * 3.3 for n, v in self.switches.items()}}
        sources.update({name + '.OUT': value * 0.033 for name, value in self.pots.items()})
        readings = set()
        visited_pads = set()
        for node in grouped:
            if node in sources:
                readings.add(sources[node])
            elif node.endswith('.OUT') and node[:-4] in self.instances('GEN'):
                value = self.banks[node[3:-4]].volts()
                if value is not None:
                    readings.add(value)
            elif node in self.pads:
                pad = self.pads[node]
                if pad in visited_pads:
                    continue
                visited_pads.add(pad)
                volts = self.machine.dac.voltage() if pad == (0, 26) else None
                if volts is None:
                    level = self.machine.pin_output(*pad)
                    if level is None:
                        alias = self.aliases.get(node, '')
                        level = self.inputs.get(node[1:], self.inputs.get(alias[1:]))
                    if level is not None:
                        volts = 3.3 * level
                if volts is not None:
                    readings.add(volts)
        return next(iter(readings)) if len(readings) == 1 else None

    def _serial_devices(self, modules, ports):
        machine = self.machine
        candidates = {uart.number: [] for uart in ports}
        if modules and self.nets:
            net_by_node = {node: net for net in self.nets for node in net}
            drivers = [nodes for uart, nodes in zip(machine.uarts, machine.uart_tx_nodes)
                       if uart.powered]
            for name in modules:
                if name.startswith('ESP'):
                    power = net_by_node.get(f'{name}.VCC', set())
                    ground = net_by_node.get(f'{name}.GND', set())
                    # Legacy two-wire layouts use the simulator's implicit supply.
                    if (power or ground) and ('V' not in power or 'G' not in ground
                                              or 'G' in power or 'V' in ground):
                        continue
                    if any(self.analog_voltage(f'{name}.{pin}') == 0
                           for pin in ('EN', 'RST', 'IO0')):
                        continue
                tx = net_by_node.get(f'{name}.TX', set())
                rx = net_by_node.get(f'{name}.RX', set())
                if (not tx or not rx or tx is rx or (tx | rx) & {'V', 'G', 'S1', 'S2'}
                        or any(name + '.TX' in rx or name + '.RX' in tx for name in modules)
                        or sum(name + '.TX' in tx for name in modules) != 1
                        or any(nodes & tx for nodes in drivers)
                        or sum(bool(nodes & rx) for nodes in drivers) != 1):
                    continue
                for uart in ports:
                    port = uart.number
                    if (uart.powered and machine.uart_rx_nodes[port] in tx
                            and machine.uart_tx_nodes[port] & rx):
                        candidates[port].append(name)
        return {port: names[0] for port, names in candidates.items() if len(names) == 1}

    def observe(self):
        ports = (self.machine.uarts[1], self.machine.uarts[3])
        esp = self.instances('ESP')
        bluetooth = self.instances('BT')
        modules = esp + bluetooth
        connected = self._serial_devices(modules, self.machine.uarts)
        for uart in ports:
            device = connected.get(uart.number)
            uart.attach_esp(device if device in esp else None)
        self.bluetooth_ports = {device: port for port, device in connected.items()
                                if device in bluetooth}
        if not any(n.split('#')[0] in ('LA','SCOPE','LCD') for n in self.parts):
            return
        levels, _ = self.resolve()
        for tools in self.banks.values():
            tools.capture(levels)
        for name in self.instances('LCD'):
            data = [levels.get(name+'.'+p) for p in MODULES['LCD'].split()]
            self.displays.get(name,self.machine.lcd).observe(None not in data, data[1] or 0, data[0] or 0,
                                     sum((v or 0)<<i for i,v in enumerate(data[2:])))

    def connect_instrument(self, kind, pin=None):
        sockets = {'SCOPE': ('CH1', 'CH2'), 'LA': tuple(f'D{i}' for i in range(8)),
                   'DMM': ('V',), 'GEN': ('OUT',), 'SERVO': ('SIG',)}
        if not isinstance(kind, str) or kind not in sockets:
            raise ValueError('Choose a supported lab instrument.')
        if pin is not None and (not isinstance(pin, str) or pin not in self.pads):
            raise ValueError('Choose a GPIO terminal for the instrument.')

        machine = self.machine
        dips = [f'P{number}' for number in self.dip_gpio_mapping()]
        ports = [f'P{led["port"]}.{led["pin"]}' for led in self.led_pins()]
        observed = dips + [pad for pad in ports if pad not in self.aliases]
        pwm = list(self.tools.pwm())
        driven = [pad for pad in observed if machine.pin_output(*self.pads[pad]) is not None]
        if kind == 'GEN':
            for part in self.instances('GEN'):
                if any(f'{part}.OUT' in net and (pin is None or pin in net)
                       for net in self.nets):
                    return part

            def available(pad):
                net = next((net for net in self.nets if pad in net or self.aliases.get(pad) in net), {pad})
                return not (net & {'V', 'G', 'S1', 'S2'} or self.generator(net)
                            or self.pot_source(net) is not None
                            or any(self.analog_voltage(node) is not None for node in net if node in self.pads))
            inputs = [p for p in ('P15', 'P16', 'P17', 'P18', *dips) if available(p)]
            if pin is not None and not available(pin):
                raise ValueError('The selected pin is already driven. Choose an input.')
            targets = [pin] if pin is not None else inputs[:1]
            if not targets:
                raise ValueError('No free input for the generator.')
        elif kind == 'SERVO':
            targets = [pin or (pwm[0] if pwm else 'P21')]
        else:
            analog = ['P18'] if kind in ('SCOPE', 'DMM') and machine.dac.enabled else []
            choices = list(dict.fromkeys([*analog, *pwm, *driven]))
            targets = [pin] if pin is not None else (choices or ['P1.18'])[:len(sockets[kind])]

        terminals = list(zip(targets, sockets[kind]))
        if kind == 'DMM':
            terminals.append(('G', 'COM'))
        for part in self.instances(kind):
            expected = {frozenset((pad, f'{part}.{socket}')) for pad, socket in terminals}
            actual = {frozenset(edge) for edge in self.wires
                      if any(node.startswith(part + '.') for node in edge)}
            if expected == actual:
                return part

        if len(self.wires) + len(terminals) > 96:
            raise ValueError('Maximum 96 jumpers.')
        positions = [*range(6), *([x, y] for x in (-443, 443) for y in (90, 245, 400, 555))]
        position = next((slot for slot in positions if slot not in self.parts.values()), None)
        if position is None:
            raise ValueError('No free position for the instrument.')
        part = next(name for n in range(1, len(self.parts) + 2)
                    if (name := kind if n == 1 else f'{kind}#{n}') not in self.parts)
        self.component('place', {'part': part, 'position': position})
        for pad, socket in terminals:
            self.patch({'op': 'add', 'a': pad, 'b': f'{part}.{socket}'})
        return part

    def patch(self, data):
        if not isinstance(data, dict):
            raise ValueError('Expected a wiring operation.')
        op = data.get('op')
        if op=='generator':
            name=data.get('part','GEN')
            if name!='GEN' and name not in self.instances('GEN'):
                raise ValueError('Unknown generator.')
            self.banks[name[3:]].configure(data.get('settings'))
            return
        if op=='restore':
            self.restore(data.get('config'))
            return
        if op in ('place','detach','adjust'):
            self.component(op, data)
            return
        if op == 'switch':
            key = data.get('id')
            if key not in ('S1', 'S2'):
                raise ValueError('Unknown switch.')
            self.switches[key] ^= 1
            return
        if op == 'clear':
            self.wires.clear()
        elif op == 'undo':
            if self.wires:
                self.wires.pop()
        elif op in ('add', 'remove'):
            edge = [data.get('a'), data.get('b')]
            if any(type(x) is not str or x not in self.terminals for x in edge):
                raise ValueError('Use mapped GPIO or breadboard terminals.')
            if edge[0] == edge[1]:
                raise ValueError('Choose two different terminals.')
            if edge[::-1] in self.wires:
                edge.reverse()
            if op == 'remove':
                self.wires.remove(edge)
            elif edge not in self.wires:
                if len(self.wires) >= 96:
                    raise ValueError('Maximum 96 jumpers.')
                self.wires.append(edge)
        else:
            raise ValueError('Unknown wiring operation.')
        self.rebuild()

    def restore(self, config):
        if not isinstance(config,dict) or config.get('version')!=1:
            raise ValueError('Unsupported circuit file.')
        new=type(self)(self.machine)
        try:
            for name,slot in config['parts'].items():
                new.component('place',dict(part=name,slot=slot))
            for a,b in config['wires']:
                new.patch(dict(op='add',a=a,b=b))
            for name in ('S1','S2'):
                if config['switches'][name]==1:
                    new.switches[name]=1
            for dip,v in config['inputs'].items():
                if dip not in new.dip_gpio_mapping() or type(v) is not int or v not in (0,1):
                    raise ValueError('Invalid input.')
                new.inputs[dip]=v
            for name,key in [('POT','pot'),('KEY','key')]:
                if name in new.parts:
                    new.component('adjust',dict(part=name,value=config[key]))
            new.tools.configure(config['generator'])
            for name,value in config.get('controls',{}).items():
                if name in new.instances('GEN'):
                    new.patch(dict(op='generator',part=name,settings=value))
                else:
                    new.component('adjust',dict(part=name,value=value))
            modes = config.get('spiModes', {})
            if not isinstance(modes, dict) or any(
                part not in new.instances('SPI') or mode not in ('ram', 'register')
                for part, mode in modes.items()
            ):
                raise ValueError('Invalid SPI device protocol.')
            esp=config['esp']
            if type(esp) is not bool:
                raise ValueError('Invalid ESP setting.')
        except (KeyError,AttributeError,TypeError) as exc:
            raise ValueError('Invalid circuit.') from exc
        # UART attachment belongs to the loaded firmware, not the saved layout.
        self.machine.lcd=type(self.machine.lcd)()
        self.machine.board=new
        buses = self.machine.buses
        buses.spi_modes = dict(modes)
        buses.command.clear()
        buses.selected = buses.spi_device = None

    def rebuild(self):
        # A-C and D-F are separate contact strips across the center trench.
        groups = []
        edges = self.wires[:]
        for name,key in self.keys.items():
            if key is not None:
                edges.append((f'{name}.R{key//4+1}', f'{name}.C{key%4+1}'))
        for a, b in edges:
            group = {a, b}
            for end in (a, b):
                if end in self.aliases:
                    group.add(self.aliases[end])
                if '.' not in end and end[0] in 'ABCDEF':
                    rows = 'ABC' if end[0] in 'ABC' else 'DEF'
                    group.update(r+end[1:] for r in rows)
            for other in groups[:]:
                if group & other:
                    group.update(other)
                    groups.remove(other)
            groups.append(group)
        self.nets = groups
        for bank in self.banks.values(): bank.samples.clear()

    def resolve(self):
        sources = {'V': 1, 'G': 0, **self.switches}
        for name,pot in self.pots.items(): sources[name+'.OUT']=int(pot>=50)
        for name in self.instances('GEN'):
            v=self.banks[name[3:]].volts()
            if v is not None:
                sources[name+'.OUT']=int(v>=1.65)
        levels = {}
        conflicts = []
        for net in self.nets:
            drivers = set()
            for node in net:
                if node in sources:
                    drivers.add(sources[node])
                elif node in self.pads:
                    level = self.machine.pin_output(*self.pads[node])
                    if level is None:
                        level = self.inputs.get(node[1:])
                    if level is not None:
                        drivers.add(level)
            if len(drivers) > 1:
                conflicts.append(sorted(net))
            for node in net:
                levels[node] = next(iter(drivers)) if len(drivers) == 1 else None
        return levels, conflicts

    def lab(self):
        levels, conflicts = self.resolve()
        banks={}
        for suffix,tools in self.banks.items():
            tools.capture(levels)
            banks[suffix]=dict(tools=tools.read(levels),
                trace=tools.channels(9,11,128) if 'SCOPE'+suffix in self.parts else [])
        controls={**self.keys,**self.pots}
        controls.update({name:self.banks[name[3:]].generator.copy() for name in self.instances('GEN')})
        esp_ports = {uart.esp_device: uart.number for uart in (self.machine.uarts[1], self.machine.uarts[3])
                     if uart.esp_device is not None}
        return dict(**banks[''],banks={k:v for k,v in banks.items() if k}, espPorts=esp_ports,
                    bluetoothPorts=self.bluetooth_ports.copy(),
                    controls=controls, displays={n:d.lines() for n,d in self.displays.items()},
                    wires=[edge[:] for edge in self.wires], switches=self.switches.copy(),
                    levels=levels, conflicts=conflicts, parts=self.parts.copy(),
                    key=self.keys.get('KEY'), pot=self.pots.get('POT',50), lcd=self.machine.lcd.lines(),unit='ns')

    def sampled_gpio(self, port):
        if type(port) is not int or not 0 <= port < 5:
            raise ValueError("Invalid GPIO port.")

        mask = value = 0
        inputs = self.inputs
        if self.nets:
            inputs = dict(inputs)
            for node, v in self.resolve()[0].items():
                if node in self.pads:
                    inputs[node[1:]] = v
        for dip, level in inputs.items():
            if level is None:
                continue
            p, pin = self.pads['P'+dip]
            if p == port and self.machine.pin_output(p, pin) is None:
                mask |= 1 << pin
                value |= level << pin
        return mask, value

    def signals(self):
        return {}

    def groups(self):
        return []

    def has_signal_connection(self, prefix):
        return False

    def led_pins(self):
        return [
            {
                **led,
                "port": int(led["gpio"].split(".")[0][1:]),
                "pin": int(led["gpio"].split(".")[1]),
            }
            for led in self.mapping["onboard_leds"]
        ]

    def dip_gpio_mapping(self):
        return dict(self.mapping["dip_gpio_mapping"])
