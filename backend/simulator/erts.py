"""Runnable ERTS projects and their virtual bench connections."""
from pathlib import Path

PROJECTS = Path(__file__).resolve().parents[1] / 'examples' / 'erts'
EXERCISES = {
    'led_ratio': ('LED frequency ratio 5:7', 'Simulator shows LED1 and LED2 toggling.'),
    'button_led': ('Button and LED (5.7 seconds)', 'Press S1 on the breadboard to light LED1.'),
    'uart0': ('UART0 echo', 'Hardware → Serial → UART0. Send text and read firmware TX.'),
    'wifi': ('Wi-Fi serial (255000 baud)', 'Hardware → Serial → UART3. Send printable text and read the echo.'),
    'bluetooth': ('Bluetooth serial (3000 baud)', 'Hardware → Serial → UART3. Send printable text and read the echo.'),
    'i2c0': ('I2C0 EEPROM', 'Hardware → Buses → I2C. Look for an ACK and a write to register 0x10.'),
    'spi': ('SPI register read and write', 'Hardware → Buses → SPI. The register slave returns 0x5A.'),
    'can1': ('CAN1 send and receive', 'Hardware → Buses → CAN. Find TX 0x123 and send a frame to CAN1.'),
    'ethernet': ('Ethernet / lwIP Ping', 'Hardware → Buses. Send a virtual ping to 192.168.1.100.'),
}

WIRING = {
    'led_ratio': ({}, [('P1.18', 'LED1'), ('P1.20', 'LED2')]),
    'button_led': ({}, [('P2.10', 'S1'), ('P1.18', 'LED1')]),
    'wifi': ({'ESP': 0}, [('P9', 'ESP.RX'), ('P10', 'ESP.TX'),
                         ('V', 'ESP.VCC'), ('G', 'ESP.GND')]),
    'bluetooth': ({'BT': 0}, [('P9', 'BT.RX'), ('P10', 'BT.TX')]),
    'i2c0': ({'I2C': 0}, [('P0.27', 'I2C.SDA'), ('P0.28', 'I2C.SCL')]),
    'spi': ({'SPI': 0}, [('P13', 'SPI.CLK'), ('P12', 'SPI.SO'), ('P11', 'SPI.SI'), ('P14', 'SPI.CS')]),
    'can1': ({'CAN': 0}, [('P9', 'CAN.TX'), ('P10', 'CAN.RX')]),
}


def exercise_files(name, *, editable_only=False):
    if not isinstance(name, str) or name not in EXERCISES:
        raise ValueError('Unknown ERTS exercise.')
    project = PROJECTS / name
    paths = project.iterdir() if editable_only else project.rglob('*')
    return {path.relative_to(project).as_posix(): path.read_text(encoding='utf-8')
            for path in sorted(paths) if path.is_file() and path.suffix in ('.c', '.h')}


def configure_exercise(machine, name):
    parts, wires = WIRING.get(name, ({}, []))
    board = machine.board
    board.restore(dict(version=1, parts=parts, wires=wires, inputs={},
                       switches={'S1': int(name == 'button_led'), 'S2': 0},
                       generator=board.tools.generator, esp=False,
                       spiModes={'SPI': 'register'} if name == 'spi' else {}))
    machine.observe()


def run_exercise(runtime, name, source=None, edits=None):
    if runtime.board_model != 'om11043':
        raise ValueError('Select OM11043.')
    with runtime.lock:
        runtime.require_stopped()
    files = exercise_files(name)
    if edits is not None:
        editable = exercise_files(name, editable_only=True)
        if not isinstance(edits, dict) or edits.keys() - editable.keys():
            raise ValueError('Choose editable exercise source files.')
        files.update(edits)
    if source is not None:
        files['main.c'] = source
    result = runtime.compiler.compile_project(files)
    with runtime.lock:
        runtime.require_stopped()
        runtime.load(result.hex, EXERCISES[name][0], result.diagnostics,
                     elf=result.elf, exercise=name, auto_wire=True,
                     preset=source is None and not edits)
        return runtime.control('run')
