"""One bounded firmware worker; all mutations serialize with CPU execution."""
from __future__ import annotations
from io import BytesIO
from elftools.elf.elffile import ELFFile
from pathlib import Path
import json
import threading
import time
from uuid import uuid4

from .engine import Machine, FirmwareError
from .compiler import Compiler
from .board import MAPPING
from .debugger import Debugger
from .auto_wiring import AutoWiring
from .erts import configure_exercise

ROOT = Path(__file__).resolve().parents[1]
CATALOG = json.loads((ROOT / 'examples/catalog.json').read_text(encoding='utf-8'))


class AlreadyRunning(ValueError):
    def __init__(self):
        super().__init__('Program is already running.')


class Runtime:
    def __init__(self, start_worker=True, *, realtime=None, board_model='als'):
        if board_model not in ('als', 'om11043'):
            raise ValueError(f'Unsupported board model: {board_model}')
        self.board_model = board_model
        self.lock = threading.RLock()
        self.wake = threading.Event()
        self.closed = threading.Event()
        self.realtime = start_worker if realtime is None else realtime
        self.machine = Machine((ROOT / 'examples/idle.hex').read_text(),
                               realtime=self.realtime, board_model=self.board_model)
        self.debugger = Debugger(self.machine)
        self.loaded = False
        self.status = 'empty'
        self.name = 'No firmware loaded'
        self.diagnostics = 'Compile Embedded C or upload an Intel HEX file.'
        self.compiler = Compiler()
        self._exercise = None
        self._firmware_id = None
        self._before_exercise = None
        self.thread = None
        if start_worker:
            self.thread = threading.Thread(target=self._worker, name='lpc1768-cpu', daemon=True)
            self.thread.start()

    def _worker(self):
        while not self.closed.is_set():
            self.wake.wait(.1)
            if not self.wake.is_set():
                continue
            cooperative = self._run_slice()
            # Leave time for other desktop apps between bounded bursts.
            # Short periodic matches use the original scheduling cadence.
            time.sleep(.003 if cooperative else 0)

    def _run_slice(self):
        with self.lock:
            if self.status != 'running':
                self.wake.clear()
                return
            try:
                limit = self.debugger.execution_limit()
                # Keep instruction dwell for multiplexed displays and precise
                # hooks for debugging. Other live workloads can execute pure
                # C delay loops without calling Python for every block.
                fast = (self.realtime and not self.debugger.breakpoints
                        and not (self.machine.board.has_signal_connection('SEG')
                                 and self.machine.board.has_signal_connection('DIG')))
                cooperative = fast and self.board_model == 'om11043'
                # Keep the wall-clock deadline, but let firmware that does
                # most of its work in RAM retire more instructions per burst.
                bulk = cooperative and not self._needs_fast_service()
                budget = 240000 if bulk else (6000 if cooperative else 20000)
                # Manual, offline stepping is bounded by the instruction count.
                # A host deadline can expire before startup reaches a reset.
                deadline_us = 2000 if bulk else 1000
                if not self.realtime and self.thread is None:
                    deadline_us = 0
                self.machine.run(budget, timeout_us=deadline_us,
                                 until=limit, fast=fast)
                if self.machine.reset_requested:
                    self._system_reset()
                    return
                if self.machine.auto_wiring:
                    self.machine.auto_wiring.gpio_outputs(self.machine)
                self.debugger.complete_slice(limit)
                if self.debugger.hit:
                    self.machine.pause_clock(debug=True)
                    self.status = 'paused'
                    self.wake.clear()
                return cooperative and not self._needs_fast_service()
            except FirmwareError as e:
                self.status = 'error'
                self.diagnostics = str(e)
                self.wake.clear()
                self.machine.pause_clock()

    def _needs_fast_service(self):
        machine = self.machine
        systick = machine.systick
        if systick.ctrl & 1 and (not systick.ctrl & 4
                or 250 * (systick.load + 1) <= machine.core_clock_hz()):
            return True
        for timer in machine.timers.values():
            if timer.powered and timer.running:
                match_control = timer.read(0x14)
                for channel in range(4):
                    if match_control & (2 << (3 * channel)):
                        period = (timer.read(0xC) + 1) * (timer.read(0x18 + channel * 4) + 1)
                        if 250 * period <= machine.peripheral_clock_hz(timer.base):
                            return True
        return False

    def close(self):
        self.closed.set()
        self.wake.set()
        if self.thread:
            self.thread.join(timeout=2)
        if not self.thread or not self.thread.is_alive():
            with self.lock:
                self.machine.pause_clock()
                self._dispose(self.machine)
                if self._before_exercise is not None:
                    self._dispose(self._before_exercise[0])
                    self._before_exercise = None

    @staticmethod
    def _dispose(machine):
        # Native Unicorn owns its weakref finalizer. The WASM binding needs
        # explicit disposal to release its engine and Python callback proxies.
        close = getattr(machine.uc, 'close', None)
        if close is not None:
            close()

    def _system_reset(self):
        # Replace Unicorn only once the MMIO callback has returned. Preserve
        # SRAM, latched reset sources, external connections and execution mode.
        old = self.machine
        old.pause_clock()
        candidate = Machine(old.hex_text, realtime=self.realtime, board_model=self.board_model)
        for base in (0x10000000, 0x2007C000):
            candidate.uc.mem_write(base, bytes(old.uc.mem_read(base, 0x8000)))
        candidate.regs[Machine.SC + 0x180] = old.regs[Machine.SC + 0x180] | old.reset_source
        candidate.watchdog.status = old.watchdog.status & old.watchdog.TIMEOUT
        self._replace(candidate)
        self.debugger.attach(candidate)
        if self.status == 'running':
            candidate.resume_clock()
        self.diagnostics = ('Watchdog reset.' if old.reset_source == old.watchdog.RESET_CAUSE
                            else 'Firmware requested a system reset.')

    def _replace(self, candidate):
        previous = self.machine
        if self.board_model == 'als':
            old = self.machine.board
            # Programming/reset restarts the MCU, not the separately powered LCD.
            # Retain DDRAM and 4-bit transaction phase until firmware reinitializes
            # the controller; observe below applies the reset GPIO signal levels.
            candidate.lcd = self.machine.lcd
            b = candidate.board
            b.cables = [c[:] for c in old.cables]
            b.wires = [w[:] for w in old.wires]
            b.jumpers = dict(old.jumpers)
            b.pots = dict(old.pots)
            b.sw2, b.sw2_pin = old.sw2, old.sw2_pin
            b.keys = set(old.keys)
        else:
            board = candidate.board
            board.wires = [edge[:] for edge in previous.board.wires]
            board.switches = previous.board.switches.copy()
            board.inputs = previous.board.inputs.copy()
            for name, slot in previous.board.parts.items():
                board.component('place',dict(part=name,slot=slot))
            candidate.buses.eeprom[:] = previous.buses.eeprom
            candidate.buses.ram[:] = previous.buses.ram
            candidate.buses.spi_modes.update(previous.buses.spi_modes)
            for device,memory in previous.buses.memories.items():
                if '#' in device and device in board.parts:
                    candidate.buses.memories[device]=memory.copy()
            for suffix,tools in board.banks.items():
                tools.configure(previous.board.banks[suffix].generator)
            candidate.uart1.connect_esp(previous.uart1.esp_enabled)
            candidate.uarts[3].connect_esp(previous.uarts[3].esp_enabled)
            board.pots.update(previous.board.pots)
            board.keys.update(previous.board.keys)
            board.rebuild()
        # Reset and firmware replacement retain the virtual VBAT domain.
        candidate.rtc = previous.rtc
        candidate.auto_wiring = previous.auto_wiring
        candidate.observe()
        self.machine = candidate
        self._dispose(previous)

    def _restore_before_exercise(self):
        previous = self._before_exercise
        self.machine.pause_clock()
        self._dispose(self.machine)
        (self.machine, self.debugger, self.loaded,
         self.status, self.name, self.diagnostics, self._firmware_id) = previous
        self._before_exercise = self._exercise = None
        self.wake.clear()

    def cancel_exercise(self, name):
        with self.lock:
            if self._exercise is None or self._exercise != name:
                raise ValueError('This exercise is no longer active.')
            self._restore_before_exercise()
            return self.snapshot()

    def require_stopped(self):
        if self.status == 'running':
            raise AlreadyRunning()

    def load(self, text, name='Uploaded HEX', diagnostics='HEX loaded and validated.', *,
             elf: bytes = b'', exercise=None, auto_wire=False, preset=False):
        candidate = Machine(text, realtime=self.realtime,
                            board_model=self.board_model) # validation is atomic
        try:
            debugger = Debugger(candidate, elf)
            esp = False
            if elf and self.board_model == "om11043":
                symbols = ELFFile(BytesIO(elf)).get_section_by_name(".symtab")
                esp = bool(symbols and symbols.get_symbol_by_name("__lpc_sim_esp8266"))
            if preset:
                configure_exercise(candidate, exercise)
        except Exception:
            self._dispose(candidate)
            raise
        with self.lock:
            self.machine.pause_clock()
            if exercise is not None:
                if self._before_exercise is None:
                    self._before_exercise = (self.machine, self.debugger, self.loaded,
                                             self.status, self.name, self.diagnostics,
                                             self._firmware_id)
                else:
                    self._dispose(self.machine)
                self.machine = candidate
            else:
                if self._before_exercise is not None:
                    self._restore_before_exercise()
                if self.machine.auto_wiring:
                    self.machine.auto_wiring.clear(self.machine.board)
                self._replace(candidate)
            self._exercise = exercise
            if self.board_model == "om11043":
                candidate.auto_wiring = AutoWiring(auto_wire, exercise)
                candidate.uart1.connect_esp(esp)
            self.debugger = debugger
            self.loaded = True
            self._firmware_id = uuid4().hex
            self.name, self.status = name, 'ready'
            self.diagnostics = diagnostics
            self.wake.clear()
            return self.snapshot()

    def compile(self, source, language="c"):
        result = self.compiler.compile(source) if language == "c" else self.compiler.compile(source, language=language)
        return self._load_compilation(result, language)

    def compile_project(self, files):
        return self._load_compilation(self.compiler.compile_project(files), "c")

    def _load_compilation(self, result, language):
        state = self.load(result.hex, 'Compiled assembly program' if language == 'asm' else 'Compiled C program',
                          result.diagnostics, elf=getattr(result, 'elf', b''), auto_wire=language == 'c')
        return {'state':state,'hex':result.hex,'diagnostics':result.diagnostics}

    def control(self, action):
        with self.lock:
            if action in ('run','resume'):
                self.require_stopped()
                if not self.loaded:
                    raise ValueError('Compile or upload firmware before running.')
                if self.machine.error:
                    raise ValueError('Reset the firmware after a runtime error.')
                self.debugger.resume()
                self.status = 'running'
                self.machine.resume_clock()
                self.wake.set()
            elif action == 'pause':
                self.machine.pause_clock(debug=self.status in ('running', 'paused'))
                if self.status == 'running':
                    self.status = 'paused'
                self.wake.clear()
            elif action in ('stop','reset'):
                running = self.status == 'running' and action == 'reset'
                self.machine.pause_clock()
                candidate = Machine(self.machine.hex_text, realtime=self.realtime,
                                    board_model=self.board_model)
                if action == 'reset':
                    rsid = Machine.SC + 0x180
                    candidate.regs[rsid] = (self.machine.regs[rsid] & ~self.machine.watchdog.RESET_CAUSE) | 2
                    candidate.watchdog.status = self.machine.watchdog.status & self.machine.watchdog.TIMEOUT
                self._replace(candidate)
                self.debugger.attach(self.machine)
                self.status = 'running' if running else ('ready' if self.loaded else 'empty')
                self.diagnostics = 'MCU reset. Ribbon cables, patch wires and jumper settings retained.'
                if running:
                    self.machine.resume_clock()
                    self.wake.set()
                else:
                    self.wake.clear()
            else:
                raise ValueError('Unknown runtime control.')
            return self.snapshot()

    def debug(self, data):
        if not isinstance(data, dict):
            raise ValueError('Expected a JSON object.')
        with self.lock:
            action = data.get('action')
            memory = None
            if action == 'state':
                pass
            elif action == 'memory':
                memory = self.debugger.memory(data.get('address'), data.get('length'))
            elif action == 'breakpoint':
                self.debugger.breakpoint(data)
            elif action == 'clear-breakpoints':
                self.debugger.breakpoints.clear()
                self.debugger._sync_hook()
            elif action == 'step':
                count = data.get('count', 1)
                if type(count) is not int or not 1 <= count <= 1000:
                    raise ValueError('Step count must be an integer from 1 to 1000.')
                if not self.loaded:
                    raise ValueError('Compile or upload firmware before stepping.')
                if self.machine.error:
                    raise ValueError('Reset the firmware after a runtime error.')
                self.machine.pause_clock(debug=True)
                self.wake.clear()
                self.status = 'paused'
                self.debugger.hit = False
                self.debugger.skip = None
                self.debugger.stepping = True
                try:
                    self.machine.run(count, timeout_us=100000)
                    if self.machine.auto_wiring:
                        self.machine.auto_wiring.gpio_outputs(self.machine)
                    if self.machine.reset_requested:
                        self._system_reset()
                        self.debugger.stop_reason = 'reset'
                    else:
                        self.debugger.stop_reason = 'step'
                except FirmwareError as e:
                    self.status = 'error'
                    self.diagnostics = str(e)
                    self.debugger.stop_reason = 'error'
                    raise
                finally:
                    self.debugger.stepping = False
            else:
                raise ValueError('Unknown debugger action.')
            debug = self.debugger.snapshot()
            if memory is not None:
                debug['memory'] = memory
            return {'state': self.snapshot(), 'debug': debug}

    def physical(self, data):
        if self.board_model != 'als':
            raise ValueError('Physical controls are not available for the OM11043 board.')
        with self.lock:
            b = self.machine.board
            action = data.get('action')
            if action == 'connect':
                b.connect(data.get('a'),data.get('b'))
            elif action == 'disconnect':
                if not isinstance(data.get('header'),str) or data.get('header') not in MAPPING['headers']:
                    raise ValueError('Unknown header.')
                b.disconnect(data['header'])
            elif action == 'connect-wire':
                b.connect_wire(data.get('a'), data.get('b'))
            elif action == 'disconnect-wire':
                b.disconnect_wire(data.get('a'), data.get('b'))
            elif action == 'disconnect-all':
                b.disconnect_all(data.get('kind', 'all'))
            elif action == 'jumper':
                b.set_jumper(data.get('name'),data.get('value'))
            elif action == 'switch':
                if not isinstance(data.get('pressed'),bool):
                    raise ValueError('Switch pressed must be true or false.')
                b.sw2 = data['pressed']
            elif action == 'key':
                key = data.get('key')
                if type(key) is not int or not 0 <= key < 16 or not isinstance(data.get('pressed'),bool):
                    raise ValueError('Key must be 0–15, with a boolean pressed state.')
                if data['pressed']:
                    b.keys.add(key)
                else:
                    b.keys.discard(key)
            elif action == 'pot':
                channel, voltage = data.get('channel'),data.get('voltage')
                if type(channel) is not int or channel not in (4,5) or type(voltage) not in (float,int) or not 0 <= voltage <= 3.3:
                    raise ValueError('POT voltage must be 0–3.3 V on channel 4 or 5.')
                b.pots[channel] = voltage
            elif action == 'sw2-profile':
                if data.get('pin') not in (7,9):
                    raise ValueError('SW2 profile must be CNB1 pin 7 or 9.')
                b.sw2_pin = data['pin']
                b._graph_key = None
            elif action == 'release-inputs':
                b.sw2 = False
                b.keys.clear()
            else:
                raise ValueError('Unknown physical input action.')
            self.machine.observe()
            return self.snapshot()

    def check(self, exercise):
        if self.board_model != 'als':
            raise ValueError('Exercise checks currently support the ALS trainer board only.')
        spec = next((e for e in CATALOG if e['id'] == exercise),None)
        if not spec:
            raise ValueError('Unknown exercise.')
        with self.lock:
            b = self.machine.board
            issues = []
            highlight = set()
            for cable in spec['cables']:
                if not any(set(cable) == set(c) for c in b.cables):
                    issues.append('Connect ' + ' ↔ '.join(cable))
                    highlight.update(cable)
            for name,setting in spec['jumpers'].items():
                if b.jumpers[name] != setting:
                    issues.append(f'Set {name} to {setting}')
                    highlight.add(name)
            if any('CNB1' in c for c in spec['cables']) and b.sw2_pin != 7:
                issues.append('This reference uses the lab SW2 profile: CNB1 pin 7.')
            for cable in b.cables:
                if not any(set(cable) == set(c) for c in spec['cables']):
                    issues.append('Extra cable: ' + ' ↔ '.join(cable) + '; verify it does not conflict.')
                    highlight.update(cable)
            # References are specified as ribbons; a wire can ground or drive a
            # pin they use, so every patch wire is reported for review.
            for wire in b.wires:
                issues.append('Patch wire: ' + ' ↔ '.join(wire) + '; the reference uses ribbon cables only.')
                highlight.update(b.endpoint(end)[0] for end in wire)
            return {'ok':not issues,'issues':issues,'highlight':sorted(highlight)}

    def _serial_port(self, port):
        if port is None:
            if self.board_model != 'om11043':
                raise ValueError('The default UART1 console is on OM11043. Specify a port for ALS.')
            port = 1  # legacy virtual UART1 console
        if type(port) is not int or port not in range(4):
            raise ValueError('UART port must be an integer from 0 through 3.')
        return self.machine.uarts[port]

    def uart_receive(self, data):
        if not isinstance(data, dict):
            raise ValueError('Expected a JSON object.')
        with self.lock:
            self.machine._tick_timers_now()
            uart = self._serial_port(data.get('port'))
            payload = _uart1_payload(data)
            accepted, dropped = uart.receive_bytes(payload)
            return {**self.snapshot(), 'port': uart.number, 'accepted': accepted, 'dropped': dropped}

    def uart_transmit(self, port=None):
        with self.lock:
            self.machine._tick_timers_now()
            uart = self._serial_port(port)
            data = uart.drain_transmit()
            return {**self.snapshot(), 'port': uart.number, 'bytes': list(data)}

    def uart1_receive(self, data):
        return self.uart_receive(data)

    def uart1_transmit(self):
        return self.uart_transmit()

    def snapshot(self):
        with self.lock:
            return {**self.machine.snapshot(),'status':self.status,'loaded':self.loaded,
                    'firmwareName':self.name,'diagnostics':self.diagnostics,
                    'exerciseId':self._exercise,'firmwareId':self._firmware_id}


def _uart1_payload(data):
    import base64
    import binascii

    text = data.get('text')
    if text is not None:
        if not isinstance(text, str) or len(text.encode('utf-8')) > 4096:
            raise ValueError('text must be a string of at most 4096 bytes.')
        return text.encode('utf-8')
    encoded = data.get('bytesBase64')
    if encoded is None:
        raise ValueError("Provide 'text' or 'bytesBase64'.")
    try:
        payload = base64.b64decode(encoded, validate=True)
    except (ValueError, TypeError, binascii.Error) as e:
        raise ValueError('Invalid base64 bytes.') from e
    if len(payload) > 4096:
        raise ValueError('At most 4096 bytes per UART receive request.')
    return payload
