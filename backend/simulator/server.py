"""Loopback-only API and production frontend server."""
from pathlib import Path
import atexit
import os
import sys
import base64
import binascii
from ipaddress import IPv4Address

desktop = __name__ == '__main__' and sys.argv[1:] == ['--desktop']
if desktop:
    if sys.version_info < (3, 11):
        sys.exit('Requires Python 3.11+')
    from .desktop_lifecycle import watch_owner
    stopping = watch_owner()

from flask import Flask, request, jsonify, send_from_directory
from werkzeug.exceptions import HTTPException

from .runtime import AlreadyRunning, Runtime, ROOT, CATALOG
from .board import MAPPING
from .erts import EXERCISES, exercise_files, run_exercise


def create_app(runtime=None):
    app = Flask(__name__, static_folder=None)
    app.json.sort_keys = False
    app.config['MAX_CONTENT_LENGTH'] = 3_500_000
    rt = runtime or Runtime(board_model=os.environ.get('LPC_BOARD_MODEL', 'als'))
    demo = os.getenv('LPC_RUN_P129')
    if runtime is None and rt.board_model == 'om11043' and demo in ('1', 'eight'):
        if demo=='eight':
            for i in range(8):
                name='LED' if i==0 else f'LED#{i+1}'
                rt.machine.board.patch(dict(op='place',part=name,
                    position=[-255+170*(i%4),483+150*(i//4)]))
                rt.machine.board.patch(dict(op='add',a=f'P2.{i}',b=name+'.IN'))
        else:
            rt.machine.board.patch(dict(op='place',part='LED',position=[236,4] if demo=='1' else [-225,490]))
            rt.machine.board.patch(dict(op='add',a='P1.29',b='LED.IN'))
        example = 'Eight_LEDs' if demo == 'eight' else 'P129_Blink'
        rt.compile((ROOT/'examples'/example/'main.c').read_text(encoding='utf-8'))
        rt.control('run')
    app.extensions['runtime'] = rt
    if runtime is None:
        atexit.register(rt.close)

    @app.before_request
    def local_only():
        # Same-origin browser API; the Vite development server proxies /api.
        origin = request.headers.get('Origin')
        if origin and origin.rstrip('/') != request.host_url.rstrip('/'):
            return jsonify(error='This local API accepts same-origin requests only.'),403
        if request.host.split(':')[0] not in ('127.0.0.1','localhost','test.local'):
            return jsonify(error='Use localhost or 127.0.0.1.'),403

    @app.errorhandler(AlreadyRunning)
    def already_running(error):
        return jsonify(error=str(error)), 409

    @app.errorhandler(ValueError)
    def invalid(error):
        return jsonify(error=str(error)),400

    @app.errorhandler(HTTPException)
    def http_error(error):
        return jsonify(error=error.description),error.code

    def body():
        data = request.get_json()
        if not isinstance(data,dict):
            raise ValueError('Expected a JSON object.')
        return data

    @app.get('/api/info')
    def info():
        board_mapping = (rt.machine.board.mapping
                         if rt.board_model == 'om11043' else MAPPING)
        return jsonify(board=board_mapping,compiler=rt.compiler.info(),exercises=CATALOG,
                       ertsExercises=[dict(id=name, title=title, hint=hint)
                                      for name, (title, hint) in EXERCISES.items()]
                                     if rt.board_model == 'om11043' else [],
                       backend='Unicorn 2.1.4 / Cortex-M3',
                       timing='Real elapsed time for timers/PWM; host-limited CPU' if rt.realtime
                       else 'Deterministic instruction ticks (offline)')

    @app.get('/api/erts/<name>/source')
    def erts_source(name):
        if rt.board_model != 'om11043':
            raise ValueError('Select OM11043.')
        files = exercise_files(name, editable_only=True)
        return jsonify(source=files['main.c'], files=files)

    @app.post('/api/erts/run')
    def erts_run():
        data = body()
        return jsonify(run_exercise(rt, data.get('id'), data.get('source'), data.get('files')))

    @app.post('/api/erts/cancel')
    def erts_cancel():
        return jsonify(rt.cancel_exercise(body().get('id')))

    @app.get('/api/state')
    def state():
        return jsonify(rt.snapshot())

    @app.get('/api/examples/<name>')
    def example(name):
        spec = next((s for s in CATALOG if s['id'] == name),None)
        if not spec:
            raise ValueError('Unknown reference example.')
        return jsonify(source=(ROOT/'examples'/spec['file']).read_text(encoding='utf-8'))

    @app.post('/api/compile')
    def compile_code():
        if 'files' in body():
            return jsonify(rt.compile_project(body()['files']))
        source = body().get('source')
        if not isinstance(source,str):
            raise ValueError('Expected C source text.')
        return jsonify(rt.compile(source, body().get('language', 'c')))

    @app.post('/api/firmware')
    def firmware():
        data = body()
        name = data.get('name','Uploaded HEX')
        if not isinstance(name,str) or len(name)>200:
            raise ValueError('Firmware filename must be at most 200 characters.')
        try:
            elf = base64.b64decode(data.get('elfBase64', ''), validate=True)
        except (ValueError, TypeError, binascii.Error) as e:
            raise ValueError('Invalid base64 ELF.') from e
        return jsonify(rt.load(data.get('hex'), name, elf=elf))

    @app.post('/api/control')
    def control():
        return jsonify(rt.control(body().get('action')))

    @app.post('/api/debug')
    def debug():
        return jsonify(rt.debug(body()))

    @app.post('/api/physical')
    def physical():
        return jsonify(rt.physical(body()))

    @app.post('/api/check')
    def check():
        return jsonify(rt.check(body().get('exercise')))

    @app.post('/api/lab')
    def lab():
        with rt.lock:
            if rt.board_model != 'om11043':
                raise ValueError('Select OM11043.')
            op = body()
            if isinstance(op,dict) and op.get('op')=='canRx':
                rt.machine.buses.receive(op.get('channel'),op.get('id'),op.get('bytes'),
                                         op.get('extended',False),op.get('rtr',False))
            elif op.get('op') == 'connectInstrument':
                part = rt.machine.board.connect_instrument(op.get('kind'), op.get('pin'))
                rt.machine.observe()
                return jsonify({**rt.snapshot(), 'connectedInstrument': part})
            elif op.get('op') == 'spiMode':
                rt.machine.buses.set_spi_mode(op.get('part'), op.get('mode'))
            elif op.get('op') == 'ethernetPing':
                if rt.status != 'running':
                    raise ValueError('Run the firmware before sending a ping.')
                addresses = (op.get('source'), op.get('target'))
                if any(not isinstance(address, str) for address in addresses):
                    raise ValueError('Enter source and target IPv4 addresses.')
                source, target = map(IPv4Address, addresses)
                if source == target or any(address.is_multicast or address.is_unspecified
                                          for address in (source, target)):
                    raise ValueError('Choose distinct unicast IPv4 addresses.')
                rt.machine.ethernet.peer.ping(source.packed, target.packed)
            elif op.get('op')=='clearBusLog':
                rt.machine.buses.events.clear()
            else:
                rt.machine.board.patch(op)
            rt.machine.observe()
            return jsonify(rt.snapshot())

    @app.post('/api/esp')
    def connect_esp():
        data = body()
        with rt.lock:
            if rt.board_model != 'om11043' or not isinstance(data, dict):
                raise ValueError('Expected OM11043 UART.')
            port = data.get('port', 1)
            if type(port) is not int or port not in (1, 3):
                raise ValueError('Choose UART1 or UART3 for ESP8266.')
            if port == 1 and os.environ.get('LPC_FIRMWARE_ESP') == '1':
                raise ValueError('Include sim_esp8266.h to connect ESP8266 on UART1.')
            rt.machine.uarts[port].connect_esp(data.get('enabled'))
            return jsonify(rt.snapshot())

    @app.post('/api/gpio/input')
    def gpio_input():
        data = body()
        with rt.lock:
            if rt.board_model != 'om11043' or not isinstance(data, dict):
                raise ValueError('Expected OM11043 input.')
            board = rt.machine.board
            dip = str(data.get('dip'))
            level = data.get('level')
            if dip not in board.dip_gpio_mapping() or 'level' not in data:
                raise ValueError('Select a mapped DIP pin and level.')
            if level is None:
                board.inputs.pop(dip, None)
            elif type(level) is int and level in (0, 1):
                board.inputs[dip] = level
            else:
                raise ValueError('Choose 0, 1 or release.')
            return jsonify(rt.snapshot())

    @app.post('/api/uart/receive')
    def uart_receive():
        return jsonify(rt.uart_receive(body()))

    @app.post('/api/uart/transmit/read')
    def uart_transmit():
        data = body() if request.is_json else {}
        return jsonify(rt.uart_transmit(data.get('port')))

    @app.get('/board/layout.json')
    def layout():
        return send_from_directory(ROOT/'board','layout.json')

    @app.get('/assets/board.jpg')
    def photo():
        return send_from_directory(ROOT, 'WhatsApp Image 2026-10-28 at 9.05.56 PM (1).jpeg')

    @app.get('/')
    @app.get('/<path:name>')
    def frontend(name='index.html'):
        dist = ROOT/'dist'
        if not (dist/'index.html').is_file():
            return 'Build the frontend first: bun install && bun run build',503
        return send_from_directory(dist,name)

    return app


if __name__ == '__main__':
    if desktop:
        from .desktop_lifecycle import serve_desktop
        if not stopping.is_set():
            serve_desktop(create_app(), stopping)
    else:
        create_app().run(host='127.0.0.1',port=int(os.environ.get('LPC_LAB_PORT','8765')),
                         threaded=True,debug=False,use_reloader=False)
