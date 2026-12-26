"""Default bench connections inferred from the firmware's live pin mux."""
from .buses import CAN_ALTERNATES, ROUTES, SOCKETS


class AutoWiring:
    def __init__(self, peripherals, exercise=None):
        self.peripherals = peripherals
        self.serial_kind = {'bluetooth': 'BT', 'wifi': 'ESP'}.get(exercise)
        self.mirror_leds = {'led_ratio': (18, 20), 'button_led': (18,)}.get(exercise, ())
        self.parts = {}
        self.checked = set()
        self.gpio_checked = set()
        self.gpio_signature = None
        self.button = None

    def clear(self, board):
        for part, (position, wires) in self.parts.items():
            existing = [edge for edge in board.wires
                        if any(node.startswith(part + '.') for node in edge)]
            if board.parts.get(part) == position and existing == wires:
                board.component('detach', {'part': part})
        if self.button is not None:
            wire, original = self.button
            if wire in board.wires:
                board.patch({'op': 'remove', 'a': wire[0], 'b': wire[1]})
                board.switches['S1'] = original

    def connect(self, board, kind, pins, sockets):
        if len(board.wires) + len(pins) > 96:
            return None
        if any(board.aliases.get(pin) in net or pin in net
               for pin in pins if pin not in ('V', 'G') for net in board.nets):
            return None  # Manual wiring takes precedence.
        position = next(([x, y] for x in (-443, 443) for y in (90, 245, 400, 555)
                         if [x, y] not in board.parts.values()), None)
        if position is None:
            position = next((slot for slot in range(6) if slot not in board.parts.values()), None)
        if position is None:
            return None
        part = next(name for i in range(1, len(board.parts) + 2)
                    if (name := kind if i == 1 else f'{kind}#{i}') not in board.parts)
        wires = [[pin, f'{part}.{socket}'] for pin, socket in zip(pins, sockets)]
        board.component('place', {'part': part, 'position': position})
        for a, b in wires:
            board.patch({'op': 'add', 'a': a, 'b': b})
        self.parts[part] = position, wires
        return part

    def pin_configuration(self, machine):
        if not self.peripherals:
            return
        board = machine.board
        power = machine.regs[machine.SC + 0xC4]
        for name, (_, bit, function, pads) in ROUTES.items():
            kind = name.rstrip('012')
            if kind not in ('I2C', 'CAN') or name in self.checked or not power & (1 << bit):
                continue
            alternate_mode, alternate_pads = CAN_ALTERNATES.get(name, (3, ('P0.19', 'P0.20')))
            pins = []
            for index, pad in enumerate(pads):
                options = [(f'P{pad}', function)]
                if name in CAN_ALTERNATES or name == 'I2C1':
                    options.append((alternate_pads[index], alternate_mode))
                pins.append(next((pin for pin, mode in options
                                  if machine.function(*board.pads[pin]) == mode), None))
            if all(pins):
                self.checked.add(name)
                self.connect(board, kind, pins, SOCKETS[kind].split())
        if 'EINT0' not in self.checked and machine.function(2, 10) == 1:
            self.checked.add('EINT0')
            if len(board.wires) < 96 and not any({'P2.10', 'S1'} & net for net in board.nets):
                wire = ['P2.10', 'S1']
                self.button = wire, board.switches['S1']
                board.switches['S1'] = 1
                board.patch({'op': 'add', 'a': wire[0], 'b': wire[1]})

    def spi_pins(self, machine, name):
        board = machine.board
        clock, miso, mosi, select = machine.buses.spi_pads(name)
        if not all((clock, miso, mosi)):
            return None
        if select is None:
            default = 'P8' if name == 'SSP1' else 'P14'
            port, pin = board.pads[default]
            if machine.function(port, pin) == 0 and machine.gpio[port].direction & (1 << pin):
                select = default
        if select is None:
            # Infer software CS only with a unique, free, low GPIO output.
            reserved = {board.pads[node] for net in board.nets for node in net if node in board.pads}
            reserved.update((led['port'], led['pin']) for led in board.led_pins())
            outputs = [(port, pin) for port, gpio in enumerate(machine.gpio) for pin in range(32)
                       if (port, pin) not in reserved
                       and gpio.direction & ~gpio.latch & (1 << pin)
                       and machine.function(port, pin) == 0]
            if len(outputs) == 1:
                port, pin = outputs[0]
                select = f'P{port}.{pin}'
        return (clock, miso, mosi, select) if select else None

    def spi_transfer(self, machine, name):
        if not self.peripherals or name in self.checked:
            return
        pins = self.spi_pins(machine, name)
        if pins is not None:
            self.checked.add(name)
            part = self.connect(machine.board, 'SPI', pins, SOCKETS['SPI'].split())
            if part and name == 'SPI':
                machine.buses.set_spi_mode(part, 'register')

    def serial_configuration(self, machine, uart):
        if not self.peripherals or uart.number != 3 or 'UART3' in self.checked:
            return
        baud = uart.baud
        tx = machine.uart_tx_nodes[3]
        rx = machine.uart_rx_nodes[3]
        if not uart.powered or not baud or not tx or rx is None or uart.esp_enabled:
            return
        # The bench presets use 3000 baud for Bluetooth and 255000 for ESP8266.
        kind = self.serial_kind
        if kind is None:
            kind = 'BT' if 2970 <= baud <= 3030 else 'ESP' if 252450 <= baud <= 257550 else None
        if kind is not None:
            self.checked.add('UART3')
            board = machine.board
            pins = [board.aliases.get(pin, pin) for pin in (sorted(tx)[0], rx)]
            if kind == 'ESP':
                self.connect(board, kind, [*pins, 'V', 'G'], ('RX', 'TX', 'VCC', 'GND'))
            else:
                self.connect(board, kind, pins, ('RX', 'TX'))
            board.observe()

    def gpio_outputs(self, machine):
        board = machine.board
        signature = tuple(port.direction for port in machine.gpio) + tuple(
            machine.regs.get(machine.PIN + 4 * index, 0) for index in range(10)
        )
        if signature == self.gpio_signature:
            return
        self.gpio_signature = signature
        for pin in self.mirror_leds:
            source, lamp = f'P1.{pin}', ('LED1' if pin == 18 else 'LED2')
            if (lamp not in self.checked and len(board.wires) < 96
                    and machine.function(1, pin) == 0
                    and machine.gpio[1].direction & (1 << pin)):
                self.checked.add(lamp)
                if not any(lamp in net for net in board.nets):
                    board.patch({'op': 'add', 'a': source, 'b': lamp})
        wired = {board.pads[node] for net in board.nets for node in net if node in board.pads}
        onboard = {(led['port'], led['pin']) for led in board.led_pins()}
        dips = {board.pads[f'P{dip}']: f'P{dip}' for dip in board.dip_gpio_mapping()}
        if self.peripherals:
            for spi in machine.spi.values():
                if spi.powered and (pins := self.spi_pins(machine, spi.name)):
                    wired.add(board.pads[pins[-1]])
        candidates = sorted(
            ((port, pin) for port, gpio in enumerate(machine.gpio) for pin in range(32)
             if gpio.direction & (1 << pin) and machine.function(port, pin) == 0),
            key=lambda pin: (pin not in dips, int(dips[pin][1:]) if pin in dips else pin),
        )
        for port, pin in candidates:
            gpio = (port, pin)
            if gpio in self.gpio_checked or gpio in wired or gpio in onboard:
                continue
            self.gpio_checked.add(gpio)
            if sum(part.split('#')[0] == 'LED' for part in self.parts) >= 8:
                return
            self.connect(board, 'LED', [dips.get(gpio, f'P{port}.{pin}')], ['IN'])

