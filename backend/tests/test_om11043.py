
import pytest

from simulator.runtime import Runtime, ROOT
from simulator.server import create_app


@pytest.fixture
def rt():
    runtime = Runtime(start_worker=False, board_model="om11043")
    yield runtime
    runtime.close()


@pytest.fixture
def client(rt):
    return create_app(rt).test_client()


def test_om11043_runtime_initialization(rt):
    assert rt.board_model == "om11043"
    assert rt.machine.board_model == "om11043"
    assert rt.machine.board.name == "mbed NXP LPC1768"

    state = rt.snapshot()

    assert len(state["leds"]) == 4
    assert len(state["gpio"]) == 5
    assert "uart1" in state
    assert state["uart1"]["fifoSize"] == 16


def test_om11043_mapping_api(client):
    response = client.get("/api/info")

    assert response.status_code == 200

    board = response.json["board"]

    assert board["board"]["model"] == "OM11043"
    assert len(board["dip_gpio_mapping"]) == 26
    assert len(board["onboard_leds"]) == 4

    assert board["uart"]["UART1"]["tx"]["gpio"] == "P0.15"
    assert board["uart"]["UART1"]["rx"]["gpio"] == "P0.16"


def test_om11043_firmware_load_preserves_board(rt):
    firmware = (ROOT / "examples/idle.hex").read_text()

    state = rt.load(firmware, name="OM11043 test firmware")

    assert rt.loaded
    assert rt.machine.board_model == "om11043"
    assert state["boardModel"] == "om11043"
    assert state["firmwareName"] == "OM11043 test firmware"


def test_om11043_reset_preserves_board(rt):
    firmware = (ROOT / "examples/idle.hex").read_text()

    rt.load(firmware)
    rt.control("reset")

    state = rt.snapshot()

    assert rt.machine.board_model == "om11043"
    assert state["boardModel"] == "om11043"
    assert len(state["leds"]) == 4
    assert "uart1" in state


def test_om11043_rejects_als_physical_controls(rt):
    with pytest.raises(ValueError, match="Physical controls"):
        rt.physical({"action": "switch", "pressed": True})


def test_om11043_rejects_als_exercise_checks(rt):
    with pytest.raises(ValueError, match="ALS trainer board"):
        rt.check("lab7_sequence")


def test_om11043_physical_api_returns_controlled_error(client):
    response = client.post(
        "/api/physical",
        json={"action": "switch", "pressed": True},
    )

    assert response.status_code == 400
    assert "Physical controls" in response.json["error"]


def test_default_runtime_remains_als():
    runtime = Runtime(start_worker=False)

    try:
        assert runtime.board_model == "als"
        assert runtime.machine.board_model == "als"
        assert len(runtime.snapshot()["leds"]) == 8
    finally:
        runtime.close()



UART1_BASE = 0x40010000


def test_om11043_uart1_api_roundtrip(rt, client):
    response = client.post('/api/uart/receive', json={'text': 'AT\r\n'})

    assert response.status_code == 200
    assert response.json['accepted'] == 4
    assert response.json['dropped'] == 0
    assert response.json['uart1']['rxCount'] == 4

    assert rt.machine.read_word(UART1_BASE) == ord('A')
    assert rt.machine.read_word(UART1_BASE + 0x14) == 0x61
    for expected in 'T\r\n':
        assert rt.machine.read_word(UART1_BASE) == ord(expected)
    assert rt.machine.read_word(UART1_BASE + 0x14) == 0x60

    m = rt.machine
    m.write_word(UART1_BASE + 0xC, 3)  # 8N1
    m.write_word(UART1_BASE, ord('O'))
    assert client.post('/api/uart/transmit/read').json['bytes'] == []
    m.ticks += 10 * 16 * 4
    response = client.post('/api/uart/transmit/read')

    assert response.status_code == 200
    assert bytes(response.json['bytes']) == b'O'
    assert response.json['uart1']['txCount'] == 0


def test_om11043_uart1_receive_fifo_capacity(client):
    response = client.post('/api/uart/receive', json={'text': 'x' * 20})

    assert response.status_code == 200
    assert response.json['accepted'] == 16
    assert response.json['dropped'] == 4
    assert response.json['uart1']['rxCount'] == 16


def test_om11043_uart1_receive_requires_payload(client):
    response = client.post('/api/uart/receive', json={})

    assert response.status_code == 400
    assert 'text' in response.json['error']


def test_om11043_uart1_rejects_als_board():
    runtime = Runtime(start_worker=False, board_model='als')

    try:
        with pytest.raises(ValueError, match='OM11043'):
            runtime.uart1_receive({'text': 'AT'})

        with pytest.raises(ValueError, match='OM11043'):
            runtime.uart1_transmit()
    finally:
        runtime.close()


def test_om11043_uart1_api_rejects_als_board(client_als):
    response = client_als.post('/api/uart/receive', json={'text': 'AT'})

    assert response.status_code == 400
    assert 'OM11043' in response.json['error']


@pytest.fixture
def client_als():
    runtime = Runtime(start_worker=False)
    try:
        yield create_app(runtime).test_client()
    finally:
        runtime.close()


def test_input_levels_and_release(client, rt):
    for level in [1, 0, None]:
        response = client.post('/api/gpio/input', json={'dip': 5, 'level': level})
        assert response.status_code == 200
        if level is None:
            assert '5' not in response.json['inputs']
        else:
            assert (rt.machine.gpio_value(0) >> 9) & 1 == level
    assert client.post('/api/gpio/input', json={'dip': 1, 'level': 1}).status_code == 400


def test_uart_at(client, rt):
    uart = rt.machine.uart1
    assert client.post('/api/esp', json={'enabled': True}).status_code == 200
    rt.machine.write_word(UART1_BASE + 8, 1)
    for byte in b'AT\r\n':
        uart.transmit(byte)
    assert bytes(uart.rx) == b'\r\nOK\r\n'


def test_breadboard_routes_output_to_input_and_led(client, rt):
    def patch(a, b):
        return client.post('/api/lab', json={'op':'add','a':a,'b':b})
    assert patch('P1','A1').status_code == 400
    assert patch('P5','A1').status_code == 200
    patch('B1','P6')
    patch('C1','LED1')
    patch('D1','G')
    gpio = rt.machine.gpio[0]
    gpio.direction = 1 << 9
    for level in (1, 0, 1):
        gpio.latch = level << 9
        assert rt.snapshot()['lab']['levels']['LED1'] == level
        assert (rt.machine.gpio_value(0) >> 8) & 1 == level
    lab = patch('D1','C1').json['lab']
    assert lab['conflicts'] and lab['levels']['LED1'] is None
    assert not client.post('/api/lab',json={'op':'undo'}).json['lab']['conflicts']
    rt.load((ROOT / 'examples/idle.hex').read_text())
    assert len(rt.snapshot()['lab']['wires']) == 4
    assert not client.post('/api/lab',json={'op':'clear'}).json['lab']['wires']


def test_switch_net(client, rt):
    for a,b in [('S1','A2'),('C2','P5'),('P5','C2')]:
        client.post('/api/lab',json=dict(op='add',a=a,b=b))
    assert len(rt.snapshot()['lab']['wires']) == 2
    for level in [1,0]:
        client.post('/api/lab',json=dict(op='switch',id='S1'))
        assert rt.machine.gpio_value(0) >> 9 & 1 == level


def test_modules_driven_by_firmware(rt):
    rt.compile((ROOT.parent / 'modules.c').read_text())
    m = rt.machine
    for slot, name in enumerate('LCD SEG RGB KEY POT SCOPE'.split()):
        m.board.patch(dict(op='place', part=name, slot=slot))
    for a, b in [["P5","LCD.RS"],["P6","LCD.E"],["P7","LCD.D4"],["P8","LCD.D5"],["P9","LCD.D6"],["P10","LCD.D7"],["P26","SEG.A"],["P25","SEG.B"],["P24","SEG.C"],["P23","SEG.D"],["P22","SEG.E"],["P21","SEG.F"],["P29","SEG.G"],["P27","RGB.R"],["P28","RGB.G"],["P30","RGB.B"],["P11","KEY.R1"],["P12","KEY.C1"],["P15","POT.OUT"],["P27","SCOPE.CH1"],["P30","SCOPE.CH2"]]:
        m.board.patch(dict(op='add', a=a, b=b))
    for key, pot, expected in [(None, 50, '800'), (0, 25, '400'), (None, 100, 'FFF')]:
        m.board.patch(dict(op='adjust', part='KEY', value=key))
        m.board.patch(dict(op='adjust', part='POT', value=pot))
        m.run(800000)
        state = rt.snapshot()
        lab = state['lab']
        assert not state['error']
        assert lab['lcd'][0].strip() == 'LPC1768 LAB'
        assert lab['lcd'][1].strip() == expected
        assert lab['levels']['RGB.B'] == int(key is not None)
        assert lab['levels']['RGB.G'] == int(pot >= 50)
        assert lab['levels']['RGB.R'] == lab['levels']['SEG.G']
        assert len(lab['trace']) >= 2
        assert state['uart1']['dll'] == 125 and not state['uart1']['txCount']


def test_module_lifetime(client,rt):
    def patch(**opts):
        return client.post('/api/lab', json=opts)
    assert patch(op='place',part='RGB',slot=1).status_code == 200
    assert patch(op='place',part='SEG',slot=1).status_code == 400
    assert patch(op='add',a='V',b='RGB.R').status_code == 200
    patch(op='place',part='RGB',slot=2)
    rt.load((ROOT / 'examples/idle.hex').read_text())
    lab = rt.snapshot()['lab']
    assert lab['parts'] == {'RGB':2} and lab['levels']['RGB.R']==1
    assert not patch(op='detach',part='RGB').json['lab']['wires']
    assert patch(op='add', a='G', b='RGB.R').status_code == 400


def test_instrument_firmware(rt):
    rt.compile((ROOT.parent/'instruments.c').read_text())
    m = rt.machine
    for i,n in enumerate(['LA','DMM','GEN','SERVO','SCOPE']):
        m.board.patch(dict(op='place',part=n,slot=i))
    for a,b in [["P26","SERVO.SIG"],["P26","LA.D0"],["GEN.OUT","P5"],["P5","LA.D1"],["P6","LA.D2"],["P7","LA.D3"],["P7","DMM.V"],["G","DMM.COM"],["P26","SCOPE.CH1"],["P6","SCOPE.CH2"]]:
        m.board.patch(dict(op='add',a=a,b=b))
    m.uart1.connect_esp(True)
    for _ in range(40):
        m.run(50000)
        if m.gpio[0].latch & (1 << 7):
            break
    # Advance one complete 50 Hz period at the configured core clock.
    m.ticks += m.core_clock_hz() // 50
    m._tick_timers_now()
    assert m.uart1.link and m.uart1.sent==4
    stats=rt.snapshot()['lab']['tools']
    assert stats['voltage']==3.3 and stats['pwm']['P26']['hz']==50
    assert stats['servo']==180 and stats['logic'][-1][4]==1


def test_restore_instruments(client,rt):
    config=dict(version=1,parts={'GEN':0,'DMM':1},wires=[['GEN.OUT','DMM.V'],['G','DMM.COM']],
                inputs={},switches={'S1':1,'S2':0},esp=True,
                generator=dict(wave='Sine',hz=100,duty=30,enabled=True))
    def restore():
        return client.post('/api/lab',json=dict(op='restore',config=config))
    assert restore().json['lab']['tools']['voltage']==1.65
    config['wires'].append(['bad','P5'])
    assert restore().status_code==400 and len(rt.machine.board.wires)==2
    config['generator']['hz']=0
    config['wires']=[]
    assert restore().status_code==400 and len(rt.machine.board.wires)==2


def test_generated_edges_visible_in_both_instruments(rt):
    m=rt.machine
    board=m.board
    for i,name in enumerate(['LA','SCOPE','GEN']):
        board.patch(dict(op='place',part=name,slot=i))
    for node in ['LA.D0','SCOPE.CH1']:
        board.patch(dict(op='add',a=node,b='GEN.OUT'))
    m.realtime=True
    m.elapsed_ns=0
    board.observe()
    m.elapsed_ns=450000000
    board.observe()
    lab=board.lab()
    assert lab['trace']==[row[:2]+[None] for row in lab['tools']['logic']]
    assert [row[0] for row in lab['trace']]==[0,100000000,200000000,300000000,400000000]
