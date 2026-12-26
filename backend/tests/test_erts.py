"""Acceptance checks use the same compile, wiring and run action as the desktop."""
from struct import unpack

import pytest

from simulator.runtime import Runtime
from simulator.server import create_app


@pytest.fixture
def lab():
    runtime = Runtime(start_worker=False, board_model='om11043', realtime=True)
    try:
        yield runtime, create_app(runtime).test_client()
    finally:
        runtime.close()


def start(lab, exercise):
    runtime, client = lab
    response = client.post('/api/erts/run', json={'id': exercise})
    assert response.status_code == 200, response.json
    assert response.json['status'] == 'running'
    machine = runtime.machine
    machine.pause_clock()
    now = [0]
    machine._clock_ns = lambda: now[0]
    machine.resume_clock()

    def advance(milliseconds=0, instructions=8000):
        now[0] += round(milliseconds * 1_000_000)
        machine.run(instructions, timeout_us=0, fast=True)
        assert not machine.error

    advance(instructions=120000)
    return machine, client, advance


def test_led_frequency_ratio(lab):
    machine, client, advance = start(lab, 'led_ratio')
    changes = [[], []]
    previous = [0, 0]
    for index in range(1, 37):
        advance(100)
        outputs = [machine.pin_output(1, pin) for pin in (18, 20)]
        levels = client.get('/api/state').json['lab']['levels']
        assert [levels['LED1'], levels['LED2']] == outputs
        for led, value in enumerate(outputs):
            if previous[led] != value:
                changes[led].append(index)
        previous = outputs
    assert changes == [list(range(7, 37, 7)), list(range(5, 37, 5))]


def test_button_turns_led_off_at_5_7_seconds_and_rearms(lab):
    machine, client, advance = start(lab, 'button_led')
    assert machine.pin_output(1, 18) == 0
    assert ['P1.18', 'LED1'] in machine.board.wires
    assert client.post('/api/lab', json={'op': 'switch', 'id': 'S1'}).status_code == 200
    advance()
    assert machine.pin_output(1, 18) == 1
    advance(5699)
    assert machine.pin_output(1, 18) == 1
    advance(1.0001)
    assert machine.pin_output(1, 18) == 0
    for _ in range(2):
        client.post('/api/lab', json={'op': 'switch', 'id': 'S1'})
        advance()
    assert machine.pin_output(1, 18) == 1
    assert machine.irq_count == 3


@pytest.mark.parametrize('exercise,port,target,payload', [
    ('uart0', 0, 9600, b'Hello!'),
    ('wifi', 3, 255000, b'WiFi'),
    ('bluetooth', 3, 3000, b'BT'),
], ids=['UART0', 'Wi-Fi-255000', 'Bluetooth-3000'])
def test_serial_firmware_echo(lab, exercise, port, target, payload):
    machine, client, advance = start(lab, exercise)
    assert float(machine.uarts[port].baud) == pytest.approx(target, rel=0.005)
    if exercise == 'wifi':
        board = client.get('/api/state').json['lab']
        assert board['espPorts'] == {'ESP': 3}
        assert ['V', 'ESP.VCC'] in board['wires'] and ['G', 'ESP.GND'] in board['wires']
    if exercise == 'bluetooth':
        board = client.get('/api/state').json['lab']
        assert board['bluetoothPorts'] == {'BT': 3}
        assert board['wires'] == [['P9', 'BT.RX'], ['P10', 'BT.TX']]

    def read():
        return bytes(client.post('/api/uart/transmit/read', json={'port': port}).json['bytes'])

    welcome = bytearray()
    for _ in range(65 if port == 0 else 1):
        advance(4)
        welcome.extend(read())
    if port == 0:
        assert b'LPC1768 UART0 is ready' in welcome
    response = client.post('/api/uart/receive', json={'port': port, 'text': payload.decode('ascii')})
    assert response.json['accepted'] == len(payload)
    for _ in range(len(payload) + 2):
        advance(4)
    assert read() == payload


def test_i2c0_eeprom_write(lab):
    machine, _, advance = start(lab, 'i2c0')
    for _ in range(16):
        advance(1)
    assert machine.buses.eeprom[0x10] == 0x5A
    assert machine.buses.pins('I2C0') == 'Connected'


def test_spi_register_transaction(lab):
    machine, _, advance = start(lab, 'spi')
    for _ in range(12):
        advance(1)
    assert machine.buses.ram[0x10] == 0x5A
    messages = [row[2] for row in machine.buses.events]
    assert messages == [
        'MOSI 10   MISO FF', 'MOSI 5A   MISO FF',
        'MOSI 90   MISO FF', 'MOSI FF   MISO 5A',
    ]
    assert machine.buses.chip_select('SPI') is None


def test_can1_firmware_sends_and_consumes_peer_frame(lab):
    machine, client, advance = start(lab, 'can1')
    assert any('123' in row[2] and 'TX' in row[2] for row in machine.buses.events)
    payload = [0x73, 0x92, 0xF5]
    response = client.post('/api/lab', json={
        'op': 'canRx', 'channel': 'CAN1', 'id': 0x321, 'bytes': payload,
    })
    assert response.status_code == 200, response.json
    advance()
    symbol = next(sym for sym in lab[0].debugger.symbols if sym['name'] == 'last_received')
    result = machine.uc.mem_read(symbol['address'], 8)
    identifier, size, data = unpack('<IB3s', result)
    assert (identifier, size, list(data)) == (0x321, len(payload), payload)


def test_lwip_arp_and_icmp_reply(lab):
    machine, client, advance = start(lab, 'ethernet')
    advance()
    for _ in range(2):  # Two round trips exercise descriptor reuse and wraparound.
        res = client.post('/api/lab', json={
            'op': 'ethernetPing', 'source': '192.168.1.10', 'target': '192.168.1.100',
        })
        assert res.status_code == 200, res.json
        assert res.json['ethernet']['ping'] == 'arp'
        for _ in range(4):
            advance(1)
            if machine.ethernet.snapshot()['ping'] == 'reply':
                break
        assert machine.ethernet.snapshot()['ping'] == 'reply'
        reply = machine.ethernet.frames[-1]
        assert reply[12:14] == b'\x08\x00' and reply[34] == 0
    assert machine.ethernet.received == 4


def test_uart3_optional_esp_at_and_persisted_through_reset(lab):
    runtime, client = lab
    source = r'''
    #include "LPC17xx.h"
    int main(void) {
        LPC_SC->PCONP |= 1U << 25;
        LPC_UART3->LCR = 0x83;
        LPC_UART3->DLL = 4;
        LPC_UART3->FDR = 0xF8;
        LPC_UART3->LCR = 3;
        LPC_UART3->FCR = 7;
        for (const char *p = "AT\r\n"; *p; ++p) {
            while (!(LPC_UART3->LSR & 0x20)) {}
            LPC_UART3->THR = *p;
        }
        for (;;) {}
    }
    '''
    assert client.post('/api/compile', json={'source': source}).status_code == 200
    assert client.post('/api/esp', json={'port': 3, 'enabled': True}).status_code == 200
    assert client.post('/api/control', json={'action': 'reset'}).json['uarts']['3']['espEnabled']
    machine = runtime.machine
    now = [0]
    machine._clock_ns = lambda: now[0]
    machine.resume_clock()
    for _ in range(12):
        now[0] += 1_000_000
        machine.run(8000, timeout_us=0, fast=True)
    uart = machine.uarts[3]
    assert bytes(uart.rx) == b'\r\nOK\r\n'


def test_wired_esp_responds_then_disconnects(lab):
    runtime, client = lab
    source = r"""
    #include "LPC17xx.h"
    volatile unsigned ok;
    int main(void) {
        LPC_SC->PCONP |= 1U << 25;
        LPC_PINCON->PINSEL0 = 0xA;
        LPC_UART3->LCR = 0x83;
        LPC_UART3->DLL = 4;
        LPC_UART3->FDR = 0xF8;
        LPC_UART3->LCR = 3;
        LPC_UART3->FCR = 7;
        for (;;) {
            for (const char *p = "AT\r\n"; *p; ++p) {
                while (!(LPC_UART3->LSR & 0x20)) {}
                LPC_UART3->THR = *p;
            }
            unsigned match = 0;
            while (!(LPC_UART3->LSR & 1)) {}
            while (LPC_UART3->LSR & 1) {
                const char byte = LPC_UART3->RBR;
                if (byte == 'O') match = 1;
                if (byte == 'K' && match == 1) ++ok;
            }
        }
    }
    """
    assert client.post('/api/compile', json={'source': source}).status_code == 200
    def patch(**op):
        res = client.post('/api/lab', json=op)
        assert res.status_code == 200, res.json
        return res.json

    out = patch(op='place', part='ESP', position=[-445, 176])
    assert out['lab']['parts']['ESP'] == [-445, 176]
    patch(op='add', a='P9', b='ESP.RX')
    assert not runtime.machine.uarts[3].esp_enabled
    patch(op='add', a='P10', b='ESP.TX')
    assert client.post('/api/control', json={'action': 'reset'}).status_code == 200

    machine = runtime.machine
    now = [0]
    machine._clock_ns = lambda: now[0]
    machine.resume_clock()
    for _ in range(12):
        now[0] += 1_000_000
        machine.run(8000, timeout_us=0, fast=True)

    out = client.get('/api/state').json
    assert out['uarts']['3']['espDevice'] == 'ESP'
    assert out['lab']['espPorts'] == {'ESP': 3}
    address = next(s['address'] for s in runtime.debugger.symbols if s['name'] == 'ok')
    assert int.from_bytes(machine.uc.mem_read(address, 4), 'little') > 0
    out = patch(op='remove', a='P10', b='ESP.TX')
    assert out['uarts']['3']['espDevice'] is None


def test_generic_gpio_outputs_get_leds_without_touching_manual_wires(lab):
    runtime, client = lab
    source = """
    #include "LPC17xx.h"
    int main(void) {
        LPC_GPIO0->FIODIR = (1U << 8) | (1U << 9);
        LPC_GPIO0->FIOSET = (1U << 8) | (1U << 9);
        for (;;) {}
    }
    """
    assert client.post('/api/lab', json={'op': 'add', 'a': 'P5', 'b': 'LED1'}).status_code == 200
    assert client.post('/api/compile', json={'source': source}).status_code == 200
    assert client.post('/api/control', json={'action': 'run'}).status_code == 200
    for _ in range(4):
        runtime._run_slice()
    board = client.get('/api/state').json['lab']
    assert board['wires'] == [['P5', 'LED1'], ['P6', 'LED.IN']]
    assert board['levels']['LED.IN'] == 1

    removed = client.post('/api/lab', json={'op':'remove', 'a':'P6', 'b':'LED.IN'})
    assert removed.status_code == 200
    runtime._run_slice()
    assert client.get('/api/state').json['lab']['wires'] == [['P5', 'LED1']]


def test_project_source_connects_i2c_and_cannot_restart_running(lab):
    from simulator.erts import PROJECTS
    runtime, client = lab
    assert client.post('/api/lab', json={'op':'add', 'a':'P5', 'b':'LED1'}).status_code == 200
    source = (PROJECTS / 'i2c0' / 'main.c').read_text()
    files = {'main.c': source.replace('0x5A', '0x6B'), 'extra.c': 'int extra(void) { return 7; }'}
    assert client.post('/api/compile', json={'files': files}).status_code == 200
    first = client.post('/api/control', json={'action': 'run'})
    assert first.status_code == 200
    machine = runtime.machine
    machine.run(120000, timeout_us=0, fast=True)
    assert client.get('/api/state').json['lab']['wires'] == [
        ['P5', 'LED1'], ['P0.27', 'I2C.SDA'], ['P0.28', 'I2C.SCL'],
    ]
    machine = runtime.machine
    for route, request in [
        ('/api/control', {'action': 'run'}),
        ('/api/control', {'action': 'resume'}),
        ('/api/erts/run', {'id': 'led_ratio'}),
    ]:
        again = client.post(route, json=request)
        assert again.status_code == 409
        assert again.json['error'] == 'Program is already running.'
        assert runtime.machine is machine
        assert runtime.status == 'running'

@pytest.mark.parametrize('name', ['button_led', 'spi', 'can1', 'wifi', 'bluetooth'])
def test_edited_firmware_connects_before_first_peripheral_operation(lab, name):
    from simulator.erts import PROJECTS
    runtime, client = lab
    source = '// edited project\n' + (PROJECTS / name / 'main.c').read_text(encoding='utf-8')
    assert client.post('/api/compile', json={'files': {'main.c': source}}).status_code == 200
    assert client.post('/api/control', json={'action': 'run'}).status_code == 200
    machine = runtime.machine
    machine.pause_clock()
    now = [0]
    machine._clock_ns = lambda: now[0]
    machine.resume_clock()
    for _ in range(10):
        now[0] += 1_000_000
        machine.run(12000, timeout_us=0, fast=True)
    state = client.get('/api/state').json
    if name == 'button_led':
        assert ['P2.10', 'S1'] in state['lab']['wires']
    elif name == 'spi':
        assert state['buses']['routes']['SPI'] == 'Connected'
        assert machine.buses.ram[0x10] == 0x5A
    elif name == 'can1':
        assert state['buses']['routes']['CAN1'] == 'Connected'
        assert any('123' in row[2] and 'TX' in row[2] for row in state['buses']['events'])
    elif name == 'wifi':
        assert state['lab']['espPorts'] == {'ESP': 3}
    else:
        assert state['lab']['bluetoothPorts'] == {'BT': 3}


def test_exercise_sources_and_cancel_restore_project(lab):
    from simulator.erts import EXERCISES, PROJECTS
    runtime, client = lab
    for name in EXERCISES:
        response = client.get(f'/api/erts/{name}/source')
        assert response.status_code == 200
        assert response.json['source'] == (PROJECTS / name / 'main.c').read_text(encoding='utf-8')
    assert client.get('/api/erts/missing/source').status_code == 400
    assert client.post('/api/lab', json={'op': 'add', 'a': 'P5', 'b': 'LED1'}).status_code == 200
    result = client.post('/api/compile', json={'source': 'int main(void) { for (;;) {} }'})
    assert result.status_code == 200
    previous = runtime.machine
    assert client.post('/api/erts/run', json={'id': 'bluetooth'}).json['exerciseId'] == 'bluetooth'
    assert runtime.machine is not previous
    assert client.post('/api/erts/cancel', json={'id': 'wifi'}).status_code == 400
    canceled = client.post('/api/erts/cancel', json={'id': 'bluetooth'}).json
    assert runtime.machine is previous
    assert canceled['exerciseId'] is None
    assert canceled['status'] == 'ready'
    assert canceled['firmwareId'] == result.json['state']['firmwareId']
    assert canceled['lab']['wires'] == [['P5', 'LED1']]

def test_esp01_needs_both_rails_when_wired_and_honors_enable(lab):
    machine, client, _ = start(lab, 'wifi')
    assert machine.uarts[3].esp_device == 'ESP'
    response = client.post('/api/lab', json={'op': 'remove', 'a': 'V', 'b': 'ESP.VCC'})
    assert response.json['lab']['espPorts'] == {}
    client.post('/api/lab', json={'op': 'add', 'a': 'V', 'b': 'ESP.VCC'})
    response = client.post('/api/lab', json={'op': 'add', 'a': 'G', 'b': 'ESP.EN'})
    assert response.json['lab']['espPorts'] == {}
    response = client.post('/api/lab', json={'op': 'remove', 'a': 'G', 'b': 'ESP.EN'})
    assert response.json['lab']['espPorts'] == {'ESP': 3}


def test_instrument_connections_and_live_voltage(lab):
    machine, client, advance = start(lab, 'led_ratio')
    def connect(kind, pin=None):
        return client.post('/api/lab', json={'op': 'connectInstrument', 'kind': kind, 'pin': pin})
    meter = connect('DMM', 'P1.18')
    assert meter.status_code == 200
    assert meter.json['connectedInstrument'] == 'DMM'
    assert meter.json['lab']['tools']['voltage'] == 0.0
    assert connect('DMM', 'P1.18').json['connectedInstrument'] == 'DMM'
    scope = connect('SCOPE').json['lab']
    assert ['P1.18', 'SCOPE.CH1'] in scope['wires']
    assert ['P1.20', 'SCOPE.CH2'] in scope['wires']
    for _ in range(7):
        advance(100)
    board = client.get('/api/state').json['lab']
    assert board['tools']['voltage'] == 3.3
    assert board['trace'][-1][1] == 1
    assert connect('GEN', 'P1.18').status_code == 400
    assert connect('GEN', 'P15').json['connectedInstrument'] == 'GEN'
    assert connect('GEN', 'P15').json['connectedInstrument'] == 'GEN'
    assert connect('LA').json['connectedInstrument'] == 'LA'
    assert connect('SERVO').json['connectedInstrument'] == 'SERVO'


def test_ethernet_support_files_are_editable(lab):
    _, client = lab
    files = client.get('/api/erts/ethernet/source').json['files']
    assert set(files) == {'main.c', 'ethernetif.c', 'ethernetif.h'}
    bad = client.post('/api/erts/run', json={'id': 'ethernet', 'files': {'other.c': 'int x;'}})
    assert bad.status_code == 400
    changed = '// updated wrapper\n' + files['ethernetif.c']
    response = client.post('/api/erts/run', json={
        'id': 'ethernet', 'files': {'ethernetif.c': changed},
    })
    assert response.status_code == 200, response.json
    assert response.json['exerciseId'] == 'ethernet'
