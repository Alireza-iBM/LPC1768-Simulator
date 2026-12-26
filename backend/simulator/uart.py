"""LPC1768 UARTs, UM10360 chapters 14 and 15."""
from __future__ import annotations

from collections import deque
from dataclasses import dataclass
from fractions import Fraction


UART_BASES = (0x4000C000, 0x40010000, 0x40098000, 0x4009C000)
POWER_BITS = (3, 4, 24, 25)
FIFO_SIZE = 16
TX_LIMIT = 4096
RX_TRIGGERS = (1, 4, 8, 14)
MODEM_DELTA = 0xF
RLS = 6
RDA = 4
CTI = 12
THRE = 2


@dataclass(frozen=True)
class SerialFrame:
    byte: int
    bits: tuple[int, ...]
    bit_period: Fraction
    duration: Fraction
    break_signal: bool = False

    def level(self, elapsed):
        if self.break_signal:
            return 0
        index = int(elapsed / self.bit_period)
        return self.bits[index] if index < len(self.bits) else 1


class UARTPeripheral:
    OFFSETS = frozenset({0, 4, 8, 0xC, 0x14, 0x1C, 0x20, 0x28, 0x30, 0x58})
    MODEM_OFFSETS = frozenset({0x10, 0x18, 0x4C, 0x50, 0x54})

    def __init__(self, machine, number):
        self.machine = machine
        self.number = number
        self.base = UART_BASES[number]
        self.regs = {0x28: 0x10, 0x30: 0x80}
        self.divisor = {0: 1, 4: 0}
        self.rx = deque()
        self.rx_errors = deque()
        self.terminal_input = deque()
        self.tx = bytearray()
        self.holding = deque()
        self.frame = None
        self.deadline = 0
        self.clock = 0
        self.last_rx_activity = 0
        self.fcr = 0
        self.overrun = False
        self.tx_dropped = 0
        self.thre_ack = False
        self.thre_at = 0
        self.multi_queued = False
        self.modem_state = 0
        self.modem_external = 0
        self.modem_delta = 0
        self.rts_asserted = False
        self.break_reported = False

    def has_offset(self, offset):
        if offset in self.OFFSETS:
            return True
        return offset in self.MODEM_OFFSETS if self.number == 1 else offset == 0x24

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xC4] & (1 << POWER_BITS[self.number]))

    @property
    def dlab(self):
        return bool(self.regs.get(0xC, 0) & 0x80)

    @property
    def fifo(self):
        return bool(self.fcr & 1)

    @property
    def capacity(self):
        return FIFO_SIZE if self.fifo else 1

    @property
    def rx_trigger(self):
        return RX_TRIGGERS[self.fcr >> 6] if self.fifo else 1

    @property
    def loopback(self):
        return self.number == 1 and bool(self.regs.get(0x10, 0) & 0x10)

    @property
    def baud(self):
        divadd, mul = self.regs[0x28] & 15, self.regs[0x28] >> 4
        divisor = self.divisor[0] + (self.divisor[4] << 8)
        if not divisor or not mul or divadd >= mul or (divadd and not self.divisor[4] and divisor < 2):
            return None
        return Fraction(self.machine.peripheral_clock_hz(self.base) * mul,
                        16 * divisor * (mul + divadd))

    def _bit_period(self):
        baud = self.baud
        if baud is None:
            return None
        scale = 1_000_000_000 if self.machine.realtime else self.machine.core_clock_hz()
        return Fraction(scale, 1) / baud

    def _format(self):
        ctrl = self.regs.get(0xC, 0)
        data_bits = 5 + (ctrl & 3)
        parity = (ctrl >> 4) & 3 if ctrl & 8 else None
        stop = Fraction(3, 2) if ctrl & 4 and data_bits == 5 else 2 if ctrl & 4 else 1
        return data_bits, parity, stop

    @staticmethod
    def _parity(data, parity):
        ones = data.bit_count() & 1
        return (1 - ones, ones, 1, 0)[parity]

    def _make_frame(self, data, period, *, break_signal=False):
        width, parity, stop = self._format()
        data &= (1 << width) - 1
        bits = [0] + [(data >> i) & 1 for i in range(width)]
        if parity is not None:
            bits.append(self._parity(data, parity))
        duration = (len(bits) + stop) * period
        return SerialFrame(data, tuple(bits), period, duration, break_signal)

    def decode_frame(self, frame):
        period = self._bit_period()
        if not self.powered or period is None or self.regs.get(0x4C, 0) & 2:
            return None
        if frame.break_signal:
            return 0, 0x18
        width, parity, _ = self._format()
        def sample(index):
            return frame.level((Fraction(index) + Fraction(1, 2)) * period)

        if sample(0):
            return None  # no valid start at the receiver's sample point
        data = sum(sample(i + 1) << i for i in range(width))
        errors = 0
        if parity is not None and sample(width + 1) != self._parity(data, parity):
            errors |= 4
        if not sample(width + 1 + (parity is not None)):
            errors |= 8
        return data, errors

    def _try_shift(self):
        if self.frame is not None or not self.powered or not self.regs[0x30] & 0x80:
            return
        ctl = self.regs.get(0x10, 0)
        if ctl & 0x80 and not self.modem_state & 1:
            return  # auto-CTS, active-low input is stored as asserted
        period = self._bit_period()
        if period is None:
            return
        if self.regs.get(0xC, 0) & 0x40:
            if not self.break_reported:
                self.frame = self._make_frame(0, period, break_signal=True)
                self.deadline = self.clock + self.frame.duration
                self.break_reported = True
            return
        if not self.holding:
            return
        self.frame = self._make_frame(self.holding.popleft(), period)
        self.deadline = self.clock + self.frame.duration
        if not self.holding:
            _, _, stops = self._format()
            self.thre_at = self.clock
            if self.fifo and not self.multi_queued:
                self.thre_at += self.frame.duration - stops * period
            self.thre_ack = False
            self.multi_queued = False

    def advance(self, delta):
        """Return frame completions at offsets from the end of this interval."""
        end = self.clock + delta
        events = []
        while self.frame is not None and self.deadline <= end:
            self.clock = self.deadline
            frame, self.frame = self.frame, None
            if not frame.break_signal:
                self.transmit(frame.byte)
            if self.loopback:
                decoded = self.decode_frame(frame)
                if decoded is not None:
                    self.receive_frame(*decoded)
            else:
                events.append((end - self.clock, frame))
            self._try_shift()
        self.clock = end
        return events

    def tx_level(self):
        if self.loopback:
            return 1
        if self.regs.get(0xC, 0) & 0x40:
            return 0
        if self.frame is None:
            return 1
        return self.frame.level(self.clock - (self.deadline - self.frame.duration))

    def transmit(self, byte):
        self.tx.append(byte & 0xFF)
        if len(self.tx) > TX_LIMIT:
            del self.tx[:-TX_LIMIT]

    def _refill_input(self):
        while self.terminal_input and len(self.rx) < self.capacity:
            self.receive_frame(self.terminal_input.popleft())

    def receive_bytes(self, data):
        """Virtual terminal queue. Fill the receiver as space becomes available."""
        if not isinstance(data, (bytes, bytearray)):
            raise ValueError('Expected UART receive bytes.')
        capacity = max(0, FIFO_SIZE - len(self.rx) - len(self.terminal_input)) if self.powered else 0
        accepted = min(capacity, len(data))
        self.terminal_input.extend(data[:accepted])
        self._refill_input()
        return accepted, len(data) - accepted

    def receive_frame(self, byte, errors=0, age=0):
        """Accept a complete frame at the LPC receiver boundary."""
        if not self.powered:
            return
        self.last_rx_activity = self.clock - age
        if len(self.rx) >= self.capacity:
            self.overrun = True
        else:
            self.rx.append(byte & 255)
            self.rx_errors.append(errors & 0x1C)
            self._update_modem()
        self.request_irq()

    def drain_transmit(self):
        data = bytes(self.tx)
        self.tx.clear()
        return data

    def _line_status(self):
        error = self.rx_errors[0] if self.rx_errors else 0
        return (int(bool(self.rx)) | (int(self.overrun) << 1) | error
                | (int(not self.holding) << 5) | (int(not self.holding and self.frame is None) << 6)
                | (int(any(self.rx_errors)) << 7))

    def _character_timeout(self):
        if not self.fifo or not self.rx or len(self.rx) >= self.rx_trigger:
            return False
        period = self._bit_period()
        if period is None:
            return False
        width, parity, stop = self._format()
        word = 1 + width + (parity is not None) + stop
        rclks = (word * 7 - 2) * 8 + (self.rx_trigger - len(self.rx)) * 8 + 1
        return self.clock - self.last_rx_activity >= period * rclks / 16

    def _modem_irq(self, ier):
        delta = self.modem_delta
        auto_cts = bool(self.regs.get(0x10, 0) & 0x80)
        return bool((ier & 8 and delta & (0xE if auto_cts else 0xF))
                    or (ier & 0x80 and delta & 1))

    def _interrupt_reason(self):
        ier = self.regs.get(4, 0)
        if ier & 4 and self._line_status() & 0x1E:
            return RLS
        if ier & 1:
            if len(self.rx) >= self.rx_trigger:
                return RDA
            if self._character_timeout():
                return CTI
        if ier & 2 and not self.holding and not self.thre_ack and self.clock >= self.thre_at:
            return THRE
        if self.number == 1 and self._modem_irq(ier):
            return 0
        return 1

    def request_irq(self):
        irq = 5 + self.number
        if self.powered and self.machine.active_irq != irq and self._interrupt_reason() != 1:
            self.machine.pending_irq |= 1 << irq

    def _update_modem(self):
        if self.number != 1:
            return
        ctrl = self.regs.get(0x10, 0)
        if not ctrl & 0x40:
            self.rts_asserted = bool(ctrl & 2)
        elif len(self.rx) >= self.rx_trigger:
            self.rts_asserted = False
        elif len(self.rx) <= (0, 1, 4, 8)[self.fcr >> 6]:
            self.rts_asserted = True
        state = (int(self.rts_asserted) | ((ctrl & 1) << 1)) if self.loopback else self.modem_external
        changes = (self.modem_state ^ state) & MODEM_DELTA
        if state & 4:
            changes &= ~4  # TERI records the trailing edge only
        self.modem_delta |= changes
        self.modem_state = state

    def modem_inputs(self, asserted):
        self.modem_external = asserted & MODEM_DELTA
        self._update_modem()
        self._try_shift()
        self.request_irq()

    def modem_output(self, signal):
        if self.loopback:
            return 1
        return int(not (self.rts_asserted if signal == 'rts' else self.regs.get(0x10, 0) & 1))

    def read(self, offset):
        if self.dlab and offset in self.divisor:
            return self.divisor[offset]
        if offset == 0:
            value = self.rx.popleft() if self.rx else 0
            if self.rx_errors:
                self.rx_errors.popleft()
            self.last_rx_activity = self.clock
            self._refill_input()
            self._update_modem()
            self._try_shift()  # a resumed loopback CTS can release a queued frame
            return value
        if offset == 8:
            reason = self._interrupt_reason()
            if reason == THRE:
                self.thre_ack = True
            return reason | (0xC0 if self.fifo else 0)
        if offset == 0x10:
            value = self.regs.get(offset, 0)
            if value & 0x40:
                value = (value & ~2) | (int(self.rts_asserted) << 1)
            return value & ~3 if self.loopback else value
        if offset == 0x14:
            value = self._line_status()
            self.overrun = False
            if self.rx_errors:
                self.rx_errors[0] = 0
            return value
        if offset == 0x18:
            value = (self.modem_state << 4) | self.modem_delta
            self.modem_delta = 0
            return value
        if offset == 0x58:
            return len(self.rx) | (len(self.holding) << 8)
        return self.regs.get(offset, 0)

    def _write_fcr(self, value, mask):
        previous = self.fcr
        mask &= 0xC9
        setting = (previous & ~mask) | (value & mask)
        transition = (previous ^ setting) & 1
        self.fcr = setting if setting & 1 else 0
        if transition or self.fifo and value & 2:
            self.rx.clear()
            self.rx_errors.clear()
            self.terminal_input.clear()
            self.overrun = False
        if transition or self.fifo and value & 4:
            self.holding.clear()
            self.multi_queued = False
            self.thre_at = self.clock
            self.thre_ack = False
        self._update_modem()

    def write(self, offset, value, mask=0xFFFFFFFF):
        if self.dlab and offset in self.divisor:
            mask &= 255
            self.divisor[offset] = (self.divisor[offset] & ~mask) | (value & mask)
        elif offset == 0:
            if not mask & 0xFF:
                return
            if len(self.holding) < self.capacity:
                self.holding.append(value & 255)
                self.multi_queued |= len(self.holding) >= 2
                self.thre_ack = False
            else:
                self.tx_dropped += 1
        elif offset == 8:
            self._write_fcr(value, mask)
        elif offset not in (0x14, 0x18, 0x58):
            masks = {4: 0x38F if self.number == 1 else 0x307, 0xC: 0xFF, 0x10: 0xD3,
                     0x1C: 0xFF, 0x20: 7, 0x24: 0x3F, 0x28: 0xFF,
                     0x30: 0x80, 0x4C: 0x3F, 0x50: 0xFF, 0x54: 0xFF}
            mask &= masks.get(offset, 0)
            old = self.regs.get(offset, 0)
            new = self.regs[offset] = (old & ~mask) | (value & mask)
            if offset == 0xC and not new & 0x40:
                self.break_reported = False
            elif offset == 0x10:
                self._update_modem()
            elif offset == 4 and new & 2 and not old & 2:
                self.thre_ack = False
        self._try_shift()
        self.request_irq()

    def snapshot(self):
        baud = self.baud
        return {
            'dll': self.divisor[0], 'dlm': self.divisor[4], 'fdr': self.regs[0x28],
            'fifoSize': FIFO_SIZE, 'fifoEnabled': self.fifo,
            'baud': float(baud) if baud is not None else None,
            'powered': self.powered, 'lsr': self._line_status(),
            'rxCount': len(self.rx) + len(self.terminal_input), 'txCount': len(self.tx),
            'txPending': len(self.holding) + int(self.frame is not None), 'txDropped': self.tx_dropped,
        }


class UARTWithESP(UARTPeripheral):
    """UART with an optional offline ESP8266 AT adapter."""
    def __init__(self, machine, number):
        super().__init__(machine, number)
        self.esp_enabled = False
        self.esp_device = None
        self.pending = deque()
        self.mode = 1
        self.joined = self.link = False
        self.expect = self.sent = 0
        self.command = bytearray()
        self.overflow = False

    def connect_esp(self, enabled):
        if type(enabled) is not bool:
            raise ValueError('Expected boolean enabled.')
        self.esp_enabled = enabled
        self._reset_esp()

    def attach_esp(self, device):
        if self.esp_device != device:
            self.esp_device = device
            self._reset_esp()

    def _reset_esp(self):
        self.joined = self.link = False
        self.mode = 1
        self.expect = self.sent = 0
        self.pending.clear()
        self.command.clear()
        self.overflow = False

    def _refill_input(self):
        super()._refill_input()
        while self.powered and self.pending and len(self.rx) < self.capacity:
            self.receive_frame(self.pending.popleft())

    def snapshot(self):
        return {**super().snapshot(), 'espEnabled': self.esp_enabled or self.esp_device is not None,
                'espDevice': self.esp_device,
                'mode': self.mode, 'joined': self.joined, 'link': self.link, 'sent': self.sent}

    def transmit(self, value):
        super().transmit(value)
        if (self.esp_enabled or self.esp_device is not None) and not self.loopback:
            if self.expect:
                self.command.append(value & 255)
                if len(self.command)==self.expect:
                    self.sent+=self.expect
                    self.respond(b'SEND OK\r\n+IPD,%d:'%self.expect+bytes(self.command))
                    self.command.clear()
                    self.expect=0
            elif value==10:
                cmd = bytes(self.command).rstrip(b'\r')
                self.respond(b'ERROR' if self.overflow else self.execute(cmd))
                self.command.clear()
                self.overflow=False
            elif len(self.command)<128:
                self.command.append(value & 255)
            else:
                self.overflow=True

    def respond(self, reply):
        self.pending.extend((b'\r\n' + reply + b'\r\n')[: TX_LIMIT - len(self.pending)])
        self._refill_input()

    def execute(self, cmd):
        if cmd in (b'AT',b'ATE0'):
            return b'OK'
        if cmd==b'AT+RST':
            self.mode=1
            self.joined=self.link=False
            return b'OK\r\nready'
        if cmd==b'AT+GMR':
            return b'OM11043 virtual ESP8266\r\nOK'
        if cmd==b'AT+CWMODE?':
            return b'+CWMODE:%d\r\nOK'%self.mode
        if cmd in (b'AT+CWMODE=1',b'AT+CWMODE=2',b'AT+CWMODE=3'):
            self.mode=int(cmd[-1:])
            if self.mode==2:
                self.joined=self.link=False
            return b'OK'
        if cmd==b'AT+CWJAP="LAB",""' and self.mode!=2:
            self.joined=True
            return b'WIFI CONNECTED\r\nWIFI GOT IP\r\nOK'
        if cmd==b'AT+CWQAP':
            self.joined=self.link=False
            return b'WIFI DISCONNECT\r\nOK'
        if cmd==b'AT+CIFSR' and self.joined:
            return b'+CIFSR:STAIP,"192.0.2.2"\r\nOK'
        if cmd==b'AT+CIPSTATUS':
            return b'STATUS:%d\r\nOK'%(3 if self.link else 2 if self.joined else 5)
        if cmd==b'AT+CIPSTART="TCP","echo.lab",7' and self.joined:
            self.link=True
            return b'CONNECT\r\nOK'
        if cmd.startswith(b'AT+CIPSEND=') and self.link:
            value=cmd.split(b'=')[1]
            if value.isdigit() and 1<=int(value)<=1024:
                self.expect=int(value)
                return b'OK\r\n>'
        if cmd==b'AT+CIPCLOSE' and self.link:
            self.link=False
            return b'CLOSED\r\nOK'
        return b'ERROR'



class UART1Peripheral(UARTWithESP):
    def __init__(self, machine):
        super().__init__(machine, 1)
