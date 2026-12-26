import json
import re

import pytest

from simulator.runtime import Runtime, ROOT
from simulator.server import create_app

APP = ROOT.parent / 'app'


def _client_paths():
    source = (APP / 'lib/core/backend/backend_api.dart').read_text(encoding='utf-8')
    paths = set()
    for literal in re.findall(r"'(/api/[^']*)'", source):
        paths.add(re.sub(r'\$[A-Za-z_][A-Za-z0-9_]*', '<name>', literal))
    return paths


@pytest.fixture
def ui():
    runtime = Runtime(start_worker=False, board_model='om11043')
    application = create_app(runtime)
    yield application, application.test_client()
    runtime.close()


def test_app_calls_only_routes_the_backend_serves(ui):
    application, _ = ui
    served = {rule.rule for rule in application.url_map.iter_rules()}

    assert _client_paths() <= served
    assert {
        '/api/info',
        '/api/state',
        '/api/examples/<name>',
        '/api/compile',
        '/api/firmware',
        '/api/control',
        '/api/uart/receive',
        '/api/uart/transmit/read',
    } <= _client_paths()


def test_info_payload_matches_the_app_board_identity(ui):
    _, client = ui
    info = client.get('/api/info').get_json()

    board = info['board']
    assert board['board']['name'] == 'mbed NXP LPC1768'
    assert board['board']['model'] == 'OM11043'
    assert isinstance(info['backend'], str)
    assert all('id' in item and 'title' in item for item in info['exercises'])


def test_state_payload_has_every_field_the_app_reads(ui):
    _, client = ui
    state = client.get('/api/state').get_json()

    assert {
        'boardModel', 'boardName', 'status', 'loaded', 'firmwareName',
        'diagnostics', 'error', 'pc', 'ticks', 'elapsedSeconds',
        'leds', 'gpio', 'uart1',
    } <= set(state)
    assert state['boardModel'] == 'om11043'
    assert state['status'] == 'empty'
    assert len(state['leds']) == 4
    assert all(led['on'] is None and led['output'] in (0, 1, None)
               for led in state['leds'])
    assert len(state['gpio']) == 5
    assert all({'direction', 'latch', 'value'} <= set(port)
               for port in state['gpio'])
    assert state['uart1']['fifoSize'] == 16


def test_uart_bridge_payloads_match_the_app(ui):
    application, client = ui

    received = client.post('/api/uart/receive', json={'text': 'AT'}).get_json()
    assert {'accepted', 'dropped', 'uart1'} <= set(received)
    assert received['accepted'] == 2
    assert received['uart1']['rxCount'] == 2

    drained = client.post('/api/uart/transmit/read', json={}).get_json()
    assert {'bytes', 'uart1'} <= set(drained)
    assert drained['bytes'] == []
    assert application.extensions['runtime'].board_model == 'om11043'


def test_firmware_and_control_payloads_match_the_app(ui):
    _, client = ui
    firmware = (ROOT / 'examples/idle.hex').read_text(encoding='utf-8')

    loaded = client.post(
        '/api/firmware',
        json={'hex': firmware, 'name': 'idle.hex'},
    ).get_json()
    assert loaded['loaded'] is True
    assert loaded['firmwareName'] == 'idle.hex'

    running = client.post('/api/control', json={'action': 'run'}).get_json()
    assert running['status'] == 'running'

    rejected = client.post('/api/control', json={'action': 'bogus'})
    assert rejected.status_code == 400
    assert rejected.get_json()['error'] == 'Unknown runtime control.'


def test_board_mapping_asset_matches_the_backend():
    asset = json.loads(
        (APP / 'assets/hardware/mbed_lpc1768/board_mapping.json').read_text(
            encoding='utf-8'))
    backend = json.loads(
        (ROOT / 'board/mbed_om11043_mapping.json').read_text(encoding='utf-8'))

    assert asset['board'] == backend['board']
    assert asset['dip_gpio_mapping'] == backend['dip_gpio_mapping']
    assert [led['gpio'] for led in asset['onboard_leds']] == \
           [led['gpio'] for led in backend['onboard_leds']]
    assert asset['uart'] == backend['uart']
