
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
    # External serial device -> MCU RX FIFO through the API.
    response = client.post('/api/uart/receive', json={'text': 'AT\r\n'})

    assert response.status_code == 200
    assert response.json['accepted'] == 4
    assert response.json['dropped'] == 0
    assert response.json['uart1']['rxCount'] == 4

    # Firmware polls RBR and LSR.
    assert rt.machine.read_word(UART1_BASE) == ord('A')
    assert rt.machine.read_word(UART1_BASE + 0x14) == 0x61  # THRE|TEMT|DR
    for expected in 'T\r\n':
        assert rt.machine.read_word(UART1_BASE) == ord(expected)
    assert rt.machine.read_word(UART1_BASE + 0x14) == 0x60  # FIFO empty

    # Firmware -> external serial device through the API.
    rt.machine.write_word(UART1_BASE, ord('O'))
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
