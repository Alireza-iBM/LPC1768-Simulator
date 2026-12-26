"""Unicorn Cortex-M3 plus only the LPC1768 register subset used by the labs.

No instruction decoding: Unicorn executes all ARM/Thumb instructions. MMIO
callbacks see every peripheral access. Live peripherals use elapsed monotonic time;
offline probes can use deterministic instruction-derived time.
"""
from __future__ import annotations
from dataclasses import dataclass
from io import StringIO
import struct
import time

from intelhex import IntelHex
from unicorn import (Uc, UcError, UC_ARCH_ARM, UC_MODE_THUMB, UC_MODE_MCLASS,
                     UC_HOOK_BLOCK, UC_HOOK_INTR, UC_HOOK_MEM_INVALID,
                     UC_ERR_INSN_INVALID, UC_ERR_READ_UNMAPPED, UC_ERR_WRITE_UNMAPPED,
                     UC_ERR_FETCH_UNMAPPED, UC_ERR_READ_PROT, UC_ERR_WRITE_PROT,
                     UC_ERR_FETCH_PROT)
from unicorn.arm_const import (UC_ARM_REG_SP, UC_ARM_REG_PC, UC_ARM_REG_LR,
    UC_ARM_REG_XPSR, UC_ARM_REG_PRIMASK, UC_ARM_REG_R0, UC_ARM_REG_R1,
    UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_R12,
    UC_ARM_REG_BASEPRI, UC_ARM_REG_FAULTMASK, UC_ARM_REG_CONTROL,
    UC_ARM_REG_MSP, UC_ARM_REG_PSP)

from .board import Board
from .mbed_board import MbedBoard
from .uart import UART_BASES, UARTPeripheral, UART1Peripheral, UARTWithESP
from .buses import Buses, ROUTES
from .can import CAN
from .ethernet import Ethernet, BASE as ETHERNET_BASE
from .rtc import RTC, BASE as RTC_BASE
from .spi import SPI, SSP
from .i2c import I2C, BASES as I2C_BASES
from .displays import LCD, SevenSegment
from .adc import ADCPeripheral
from .dac import DACPeripheral
from .systick import SysTick
from .rit import RepetitiveTimer
from .watchdog import Watchdog
from .timer import OFFSETS as TIMER_OFFSETS, Timer


ICSR = 0xE000ED04
SHCSR = 0xE000ED24
CFSR = 0xE000ED28
HFSR = 0xE000ED2C
DFSR = 0xE000ED30
MMFAR = 0xE000ED34
BFAR = 0xE000ED38
NMI, HARDFAULT, MEMMANAGE, BUSFAULT, USAGEFAULT, SVC = -14, -13, -12, -11, -10, -5
FRAME_REGISTERS = (
    UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3,
    UC_ARM_REG_R12, UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_XPSR,
)
EXCEPTION_ACTIVE_BITS = {
    MEMMANAGE: 0, BUSFAULT: 1, USAGEFAULT: 3, SVC: 7, -4: 8, -2: 10, -1: 11,
}
EXCEPTION_PENDING_BITS = {USAGEFAULT: 12, MEMMANAGE: 13, BUSFAULT: 14, SVC: 15}
FAULT_ENABLE_BITS = {MEMMANAGE: 16, BUSFAULT: 17, USAGEFAULT: 18}
SYSTEM_EXCEPTIONS = (NMI, HARDFAULT, MEMMANAGE, BUSFAULT, USAGEFAULT, SVC, -2, -1)


class FirmwareError(ValueError):
    pass


@dataclass
class GPIO:
    direction: int = 0
    mask: int = 0
    latch: int = 0


class Machine:
    FLASH_SIZE = 0x80000
    SC = 0x400FC000
    PIN = 0x4002C000
    GPIOINT = 0x40028080
    GPIO_IRQ_OFFSETS = {0: 4, 2: 0x24}
    # UM10360 chapter 8. Masks describe pads of the LPC1768, independent of board headers.
    GPIO_PAD_MASKS = (0x7FFF8FFF, 0xFFFFC713, 0x3FFF, 0x06000000, 0x30000000)
    PIN_PAIR_MASKS = (0xC0FFFFFF, 0x3FFFFFFF, 0xF03F030F, 0xFFFFFFFF, 0x0FFFFFFF,
                      0, 0, 0x003C0000, 0, 0x0F000000)
    ADC = 0x40034000
    PWM = 0x40018000
    UART1 = UART_BASES[1]
    UART1_END = UART1 + 0x5C
    # UART pad functions from UM10360 tables 80–86, ordered by port.
    UART_TX_PINS = (((0, 2, 1),), ((0, 15, 1), (2, 0, 2)),
                    ((0, 10, 1), (2, 8, 2)), ((0, 0, 2), (0, 25, 3), (4, 28, 3)))
    UART_RX_PINS = (((0, 3, 1),), ((0, 16, 1), (2, 1, 2)),
                    ((0, 11, 1), (2, 9, 2)), ((0, 1, 2), (0, 26, 3), (4, 29, 3)))
    UART_MODEM_INPUTS = (((0, 17, 1), (2, 2, 2)), ((0, 19, 1), (2, 4, 2)),
                         ((0, 21, 1), (2, 6, 2)), ((0, 18, 1), (2, 3, 2)))
    UART_MODEM_OUTPUTS = {'dtr': ((0, 20, 1), (2, 5, 2)), 'rts': ((0, 22, 1), (2, 7, 2))}
    TIMERS = {0x40004000: (1, 1), 0x40008000: (2, 2),
              0x40090000: (3, 22), 0x40094000: (4, 23)}
    # UM10360 tables 80–86. Tuple fields are port, pin and PINSEL function.
    CAPTURE_PINS = {
        0x40004000: ((1, 26, 3), (1, 27, 3)),
        0x40008000: ((1, 18, 3), (1, 19, 3)),
        0x40090000: ((0, 4, 3), (0, 5, 3)),
        0x40094000: ((0, 23, 3), (0, 24, 3)),
    }
    PWM_CAPTURE_PINS = (((1, 28, 2), (2, 6, 1)), ((1, 29, 2),))
    PWM_PINS = {
        **{(2, pin): (1, pin + 1) for pin in range(6)},
        **{(1, pin): (2, channel) for channel, pin in enumerate((18, 20, 21, 23, 24, 26), 1)},
        (3, 25): (3, 2), (3, 26): (3, 3),
    }
    # MAT may be routed to more than one pad at once.
    MATCH_PINS = {
        (1, 28): (3, 0x40004000, 0), (3, 25): (2, 0x40004000, 0),
        (1, 29): (3, 0x40004000, 1), (3, 26): (2, 0x40004000, 1),
        (1, 22): (3, 0x40008000, 0), (1, 25): (3, 0x40008000, 1),
        (0, 6): (3, 0x40090000, 0), (4, 28): (2, 0x40090000, 0),
        (0, 7): (3, 0x40090000, 1), (4, 29): (2, 0x40090000, 1),
        (0, 8): (3, 0x40090000, 2), (0, 9): (3, 0x40090000, 3),
        (0, 10): (3, 0x40094000, 0), (0, 11): (3, 0x40094000, 1),
    }


    def __init__(self, hex_text: str, *, realtime=False, clock_ns=None,
                 board_model='als'):
        self.hex_text = hex_text
        self.realtime = realtime
        self._clock_ns = clock_ns or time.perf_counter_ns
        self._clock_anchor = None
        self._debug_clock_anchor = None
        self.elapsed_ns = 0
        self.pclk_fraction = {}
        self.segments, self.initial_sp, self.entry = self.validate_hex(hex_text)
        self.gpio = [GPIO() for _ in range(5)]
        self.repeater_masks = [0] * 5
        self.repeater_levels = [0] * 5
        # UM10360 tables 46 and 654: PWM1 is powered and exception entry
        # aligns the stack to eight bytes at reset.
        self.reset_requested = False
        self.reset_source = 0
        self.pll_feed_address = None
        self.regs = {self.SC + 0x180: 1, self.SC + 0xC4: 0x042887DE, 0xE000ED14: 0x200}
        self.ticks = 0
        self.gpio_events = 0
        self.irq_count = 0
        self.error = None
        self.lcd = LCD()
        self.seven = SevenSegment(window=50_000_000 if realtime else 300_000)
        self.enabled_irq = 0
        self.pending_irq = 0
        self.pending_system = 0
        self.active_irq = None
        self.fault_address = None
        self.irq_stack = []
        self._defer_irq_stop = False
        self.last_timer_tick = 0
        self.timer_fraction = {}
        self.timers = {base: Timer(self, base, irq, power)
                       for base, (irq, power) in self.TIMERS.items()}
        self.timer_capture_routes = {}
        self.timer_match_routes = [{} for _ in self.gpio]
        self.adc_last = [0] * 8
        self.adc_global = 0
        self.pwm_latched = {i: 0 for i in range(7)}
        self.pwm_capture = Timer(self, self.PWM, 9, 6)
        self.capture_timers = {**self.timers, self.PWM: self.pwm_capture}
        self.pwm_routes = [{} for _ in self.gpio]
        self.pwm_initial_levels = [0] * 7
        if board_model not in ('als', 'om11043'):
            raise ValueError(f'Unsupported board model: {board_model}')
        self.board_model = board_model
        self.uarts = (UARTPeripheral(self, 0), UART1Peripheral(self),
                      UARTPeripheral(self, 2), UARTWithESP(self, 3))
        self.uart1 = self.uarts[1]
        self.uart_mmio = {uart.base: uart for uart in self.uarts}
        self.uart_outputs = [{} for _ in self.gpio]
        self.uart_tx_nodes = [set() for _ in self.uarts]
        self.uart_rx_nodes = [None for _ in self.uarts]
        self.uart_modem_inputs = {}
        self.i2c = {base: I2C(self, number) for number, base in enumerate(I2C_BASES)}
        self.spi = {}
        for irq, name in enumerate(("SPI", "SSP0", "SSP1"), 13):
            controller = SPI if name == "SPI" else SSP
            self.spi[ROUTES[name][0]] = controller(self, name, ROUTES[name], irq)
        self.rtc = RTC()
        self.can = CAN(self)
        self.ethernet = Ethernet(self)
        self.buses = None
        self.auto_wiring = None
        if board_model == 'als':
            self.board = Board(self)
        else:
            self.board = MbedBoard(self)
            self.buses = Buses(self)
        self.dac = DACPeripheral(self)
        self.adc = ADCPeripheral(self)
        self.systick = SysTick(self)
        self._stclk_level = None
        self.rit = RepetitiveTimer(self)
        self.watchdog = Watchdog(self)
        self.systick_last_tick = 0
        self.systick_fraction = 0
        self.uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB | UC_MODE_MCLASS)
        self.uc.mem_map(0, self.FLASH_SIZE)
        self.uc.mem_map(0x10000000, 0x8000)
        self.uc.mem_map(0x2007C000, 0x8000)
        for start, data in self.segments:
            self.uc.mem_write(start, data)
        for base, size in [(0x40000000, 0x100000), (0x2009C000, 0x1000), (ETHERNET_BASE, 0x1000),
                           (0xE000E000, 0x2000)]:
            self.uc.mmio_map(base, size, self._read, base, self._write, base)
        # Deterministic probes count every translated block. Live execution
        # can synchronize wall-clock peripherals at MMIO and bounded slices,
        # avoiding a Python callback on every iteration of a pure delay loop.
        self._block_hook = None
        if not self.realtime:
            self._block_hook = self.uc.hook_add(UC_HOOK_BLOCK, self._block)
        self.uc.hook_add(UC_HOOK_INTR, self._interrupt)
        self.uc.hook_add(UC_HOOK_MEM_INVALID, self._record_fault_address)
        self.uc.reg_write(UC_ARM_REG_SP, self.initial_sp)
        self.uc.reg_write(UC_ARM_REG_PC, self.entry)
        self.uc.reg_write(UC_ARM_REG_XPSR, 1 << 24)
        self._ext_sample = (0, 0)
        self._gpio_irq_samples = {}
        self.observe()

    @classmethod
    def validate_hex(cls, text):
        if not isinstance(text, str) or len(text) > 3_000_000:
            raise FirmwareError('Intel HEX must be text, at most 3 MB.')
        lines = [s.strip() for s in text.splitlines() if s.strip()]
        if not lines or lines[-1].upper() != ':00000001FF':
            raise FirmwareError('Intel HEX is missing its end-of-file record.')
        try:
            ih = IntelHex(StringIO(text))
            segments = []
            for start, end in ih.segments():
                if not (0 <= start < end <= cls.FLASH_SIZE or
                        0x10000000 <= start < end <= 0x10008000 or
                        0x2007C000 <= start < end <= 0x20084000):
                    raise FirmwareError(f'HEX data outside LPC1768 flash/SRAM: 0x{start:08X}.')
                segments.append((start, ih.tobinarray(start=start, end=end - 1).tobytes()))
            if any(a not in ih.addresses() for a in range(8)):
                raise FirmwareError('HEX must contain a Cortex-M vector table at flash address 0.')
            sp, pc = struct.unpack('<II', ih.tobinarray(start=0, end=7).tobytes())
            if not ((0x10000000 < sp <= 0x10008000 or 0x2007C000 < sp <= 0x20084000) and sp % 8 == 0):
                raise FirmwareError(f'Invalid initial stack pointer 0x{sp:08X}.')
            if not pc & 1 or not 8 <= (pc & ~1) < cls.FLASH_SIZE or (pc & ~1) not in ih.addresses():
                raise FirmwareError(f'Invalid Thumb reset vector 0x{pc:08X}.')
            return segments, sp, pc
        except FirmwareError:
            raise
        except Exception as e:
            raise FirmwareError(f'Invalid Intel HEX: {e}') from e

    def _fail(self, message):
        if self.error is None:
            self.error = message
        self.uc.emu_stop()

    def request_reset(self, source):
        if not self.reset_requested:
            self.reset_requested = True
            self.reset_source = source
        self.uc.emu_stop()

    def _block(self, uc, address, size, _):
        self.ticks += max(1, size // 2)
        self._tick_timers_now()
        self._tick_adc_now()
        # Stop only for an exception that can actually preempt this context.
        if not self._defer_irq_stop and self._next_irq() is not None:
            uc.emu_stop()

    def _read(self, uc, offset, size, base):
        address = base + offset
        try:
            value = self.read_word(address & ~3)
            return (value >> ((address & 3) * 8)) & ((1 << (size * 8)) - 1)
        except (FirmwareError, ValueError) as e:
            self._fail(str(e))
            return 0

    def _write(self, uc, offset, size, value, base):
        address = base + offset
        try:
            self.write_word(address & ~3, value << ((address & 3) * 8),
                            ((1 << (size * 8)) - 1) << ((address & 3) * 8))
        except (FirmwareError, ValueError) as e:
            self._fail(str(e))

    def function(self, port, pin):
        index = port * 2 + pin // 16
        return (self.regs.get(self.PIN + index * 4, 0) >> (2 * (pin % 16))) & 3

    def pin_pull(self, port, pin):
        index = port * 2 + pin // 16
        mode = (self.regs.get(self.PIN + 0x40 + index * 4, 0) >> (2 * (pin % 16))) & 3
        bit = 1 << pin
        if not self.GPIO_PAD_MASKS[port] & bit:
            return None
        if mode == 1:
            return int(bool(self.repeater_levels[port] & bit))
        return 1 if mode == 0 else 0 if mode == 3 else None

    def _pwm_channel_enabled(self, channel):
        ctrl = self.regs.get(self.PWM + 4, 0)
        return (self.pwm_capture.powered and ctrl & 0xB == 9
                and bool(self.regs.get(self.PWM + 0x4C, 0) & (1 << (8 + channel))))

    def _pwm_dual(self, channel):
        return channel > 1 and bool(self.regs.get(self.PWM + 0x4C, 0) & (1 << channel))

    def _pwm_dual_level(self, channel, phase, matches):
        level = self.pwm_initial_levels[channel]
        top = matches[0]
        rise, fall = matches[channel - 1], matches[channel]
        events = [(rise, 1), (fall, 0)]
        # For coincident edges apply the clear last.
        for point, value in sorted(events, key=lambda event: (event[0], -event[1])):
            if 0 < point < top and point <= phase:
                level = value
        return level

    def _pwm_boundary(self, previous=None):
        top = self.pwm_latched[0]
        for channel in range(2, 7):
            if not self._pwm_dual(channel):
                continue
            rise, fall = self.pwm_latched[channel - 1], self.pwm_latched[channel]
            level = self.pwm_initial_levels[channel]
            if previous is not None:
                level = self._pwm_dual_level(channel, previous[0] - 1, previous)
            at_start = (0, top)
            set_edge, clear_edge = rise in at_start, fall in at_start
            if (previous is not None and not (set_edge or clear_edge)
                    and 0 not in (previous[channel - 1], previous[channel])):
                # Rule 3 of UM10360 24.4.2 retains an old end-of-cycle edge once.
                set_edge = previous[channel - 1] == previous[0]
                clear_edge = previous[channel] == previous[0]
            self.pwm_initial_levels[channel] = 0 if clear_edge else 1 if set_edge else level

    def pwm_channel_level(self, channel):
        if not self._pwm_channel_enabled(channel):
            return None
        phase = (self.regs.get(self.PWM + 8, 0) - 1) & 0xFFFFFFFF
        if self._pwm_dual(channel):
            return self._pwm_dual_level(channel, phase, self.pwm_latched)
        return int(phase < self.pwm_latched[channel])

    def pwm_pulse(self, channel):
        """For internally clocked periodic outputs, return onset and width in TC ticks."""
        top = self.pwm_latched[0]
        if (not self._pwm_channel_enabled(channel) or not top
                or not self.regs.get(self.PWM + 0x14, 0) & 2 or self.regs.get(self.PWM + 0x70, 0) & 3):
            return None
        fall = self.pwm_latched[channel]
        if not self._pwm_dual(channel):
            return 0, min(top, fall)
        rise = self.pwm_latched[channel - 1]
        if rise <= top and fall <= top:
            return rise % top, (fall - rise) % top
        if rise <= top:
            return 0, top
        if fall <= top:
            return 0, 0
        return 0, top * self.pwm_initial_levels[channel]

    def pwm_pin(self, pin):
        channel = self.pwm_routes[2].get(pin)
        return self.pwm_channel_level(channel) if channel is not None else None

    def pin_output(self, port, pin):
        if not self.GPIO_PAD_MASKS[port] & (1 << pin):
            return None
        route = self.timer_match_routes[port].get(pin)
        if route is not None:
            timer, channel = route
            level = int(bool(timer.read(0x3C) & (1 << channel))) if timer.powered else None
        elif pin in self.pwm_routes[port]:
            level = self.pwm_channel_level(self.pwm_routes[port][pin])
        elif pin in self.uart_outputs[port]:
            uart, signal = self.uart_outputs[port][pin]
            if not uart.powered:
                return None
            level = uart.tx_level() if signal == 'tx' else uart.modem_output(signal)
        elif self.function(port, pin) == 0 and self.gpio[port].direction & (1 << pin):
            level = int(bool(self.gpio[port].latch & (1 << pin)))
        else:
            return None
        if (self.regs.get(self.PIN + 0x68 + port * 4, 0) & (1 << pin)
                and level == 1):
            return None
        return level

    def gpio_value(self, port):
        if self.pwm_routes[port] or self.timer_match_routes[port] or self.uart_outputs[port]:
            self._tick_timers_now()
        return self._port_levels(port, self.board.sampled_gpio(port)) & ~self.gpio[port].mask

    @staticmethod
    def _zero_pin_pairs(value):
        value = ~(value | (value >> 1)) & 0x55555555
        value = (value | (value >> 1)) & 0x33333333
        value = (value | (value >> 2)) & 0x0F0F0F0F
        value = (value | (value >> 4)) & 0x00FF00FF
        return (value | (value >> 8)) & 0xFFFF

    def _pin_pair_mask(self, port, offset):
        base = self.PIN + offset + port * 8
        lo = self._zero_pin_pairs(self.regs.get(base, 0))
        hi = self._zero_pin_pairs(self.regs.get(base + 4, 0))
        return lo | (hi << 16)

    def _port_levels(self, port, sample):
        g = self.gpio[port]
        external_mask, external_value = sample
        gpio_functions = self._pin_pair_mask(port, 0)
        pullups = self._pin_pair_mask(port, 0x40) | self.repeater_levels[port] & self.repeater_masks[port]
        open_drain = self.regs.get(self.PIN + 0x68 + port * 4, 0)
        driven = g.direction & gpio_functions & ~(open_drain & g.latch)
        value = (g.latch & driven) | (pullups & ~driven)
        for routes in (self.timer_match_routes[port], self.pwm_routes[port], self.uart_outputs[port]):
            for pin in routes:
                level = self.pin_output(port, pin)
                if level is not None:
                    value = (value & ~(1 << pin)) | (level << pin)
        value = (value & ~external_mask) | external_value
        return value & self.GPIO_PAD_MASKS[port]

    def _sample_repeaters(self, sample_gpio):
        for port, mask in enumerate(self.repeater_masks):
            if mask:
                self.repeater_levels[port] = self._port_levels(port, sample_gpio(port)) & mask

    def _pin_register_mask(self, offset):
        if offset < 0x28:
            return self.PIN_PAIR_MASKS[offset // 4]
        if offset == 0x28:
            return 1 << 3  # PINSEL10 trace port enable
        if 0x40 <= offset < 0x68:
            return self.PIN_PAIR_MASKS[(offset - 0x40) // 4]
        if 0x68 <= offset <= 0x78:
            return self.GPIO_PAD_MASKS[(offset - 0x68) // 4]
        return 0xF if offset == 0x7C else 0  # I2CPADCFG

    def _update_pin_mode(self, address, value, mask):
        index = (address - (self.PIN + 0x40)) // 4
        port, half = divmod(index, 2)
        shift = half * 16
        old = self.regs.get(address, 0)
        new = (old & ~mask) | value
        # A two-bit field of 01 selects repeater mode.
        repeaters = (self._zero_pin_pairs(new ^ 0x55555555) << shift) & self.GPIO_PAD_MASKS[port]
        newly_enabled = repeaters & ~self.repeater_masks[port]
        if newly_enabled:
            baseline = self._port_levels(port, self.board.sampled_gpio(port))
            self.repeater_levels[port] = (self.repeater_levels[port] & ~newly_enabled) | (baseline & newly_enabled)
        self.repeater_masks[port] = (self.repeater_masks[port] & ~(0xFFFF << shift)) | repeaters
        self.repeater_levels[port] &= self.repeater_masks[port]

    def _update_timer_routes(self):
        capture_routes = {
            (base, channel): (port, pin)
            for base, channels in self.CAPTURE_PINS.items()
            for channel, (port, pin, function) in enumerate(channels)
            if self.function(port, pin) == function
        }
        for channel, candidates in enumerate(self.PWM_CAPTURE_PINS):
            for port, pin, function in candidates:  # lowest port wins
                if self.function(port, pin) == function:
                    capture_routes[self.PWM, channel] = (port, pin)
                    break
        for (base, channel), pad in self.timer_capture_routes.items():
            if capture_routes.get((base, channel)) != pad:
                self.capture_timers[base].observe_capture(channel, None, None)
        self.timer_capture_routes = capture_routes
        for routes in self.pwm_routes:
            routes.clear()
        for (port, pin), (function, channel) in self.PWM_PINS.items():
            if self.function(port, pin) == function:
                self.pwm_routes[port][pin] = channel
        for routes in self.timer_match_routes:
            routes.clear()
        for (port, pin), (function, base, channel) in self.MATCH_PINS.items():
            if self.function(port, pin) == function:
                self.timer_match_routes[port][pin] = (self.timers[base], channel)

    def _update_uart_routes(self):
        for outputs in self.uart_outputs:
            outputs.clear()
        for uart, tx_pads, rx_pads in zip(self.uarts, self.UART_TX_PINS, self.UART_RX_PINS):
            nodes = self.uart_tx_nodes[uart.number]
            nodes.clear()
            for port, pin, func in tx_pads:
                if self.function(port, pin) == func:
                    self.uart_outputs[port][pin] = (uart, 'tx')
                    nodes.add(f'P{port}.{pin}')
            self.uart_rx_nodes[uart.number] = next(
                (f'P{port}.{pin}' for port, pin, func in rx_pads if self.function(port, pin) == func), None)
        for signal, pads in self.UART_MODEM_OUTPUTS.items():
            for port, pin, func in pads:
                if self.function(port, pin) == func:
                    self.uart_outputs[port][pin] = (self.uart1, signal)
        old_inputs = self.uart_modem_inputs
        self.uart_modem_inputs = {}
        for bit, pads in enumerate(self.UART_MODEM_INPUTS):
            for port, pin, func in pads:
                if self.function(port, pin) == func:
                    self.uart_modem_inputs[bit] = (port, pin)
                    break
        if old_inputs and not self.uart_modem_inputs:
            self.uart1.modem_inputs(0)

    def _observe_uart_modem(self, sample_gpio):
        if not self.uart_modem_inputs or not self.uart1.powered:
            return
        port_values = {}
        asserted = 0
        for bit, (port, pin) in self.uart_modem_inputs.items():
            if port not in port_values:
                port_values[port] = self._port_levels(port, sample_gpio(port))
            if not port_values[port] & (1 << pin):
                asserted |= 1 << bit
        self.uart1.modem_inputs(asserted)

    def _advance_serial(self, delta):
        for controller in self.spi.values():
            controller.advance(delta)
        for controller in self.i2c.values():
            if controller.operation:
                controller.advance(delta)
        if not delta or not any(uart.frame is not None or uart.rx or uart.regs.get(4, 0)
                                for uart in self.uarts):
            return
        events = []
        for uart in self.uarts:
            if uart.powered:
                events.extend((age, uart.number, frame) for age, frame in uart.advance(delta))
        if events:
            nets = self.board.nets if self.board_model == 'om11043' else self.board.groups()
            frame_routes = {uart.number: set() for uart in self.uarts}
            for net in nets:
                if {'V', 'G', 'GND'}.intersection(net):
                    continue
                drivers = [u.number for u in self.uarts if u.powered and self.uart_tx_nodes[u.number].intersection(net)]
                if len(drivers) != 1:
                    continue
                frame_routes[drivers[0]].update(number for number, pad in enumerate(self.uart_rx_nodes)
                                               if pad is not None and pad in net)
            for age, sender, frame in sorted(events, key=lambda event: (-event[0], event[1])):
                for number in frame_routes[sender]:
                    receiver = self.uarts[number]
                    if receiver.loopback:
                        continue
                    result = receiver.decode_frame(frame)
                    if result is not None:
                        receiver.receive_frame(*result, age=age)
        for uart in self.uarts:
            uart.request_irq()

    def _observe_timer_capture(self, sample_gpio):
        levels = {}
        for (base, channel), pad in self.timer_capture_routes.items():
            port, pin = pad
            if port not in levels:
                levels[port] = self._port_levels(port, sample_gpio(port))
            self.capture_timers[base].observe_capture(channel, pad, (levels[port] >> pin) & 1)

    def _observe_stclk(self, sample_gpio):
        if self.function(3, 26) != 1:
            self._stclk_level = None
            return
        level = bool(self._port_levels(3, sample_gpio(3)) & (1 << 26))
        if self._stclk_level is False and level and (not self.realtime or self._clock_anchor is not None):
            self.systick.external_edges(1)
        self._stclk_level = level

    def observe(self):
        if self.realtime or self.timer_capture_routes or self.dac.enabled:
            self._tick_timers_now()
        if self.board_model == 'om11043':
            self.buses.observe()
            self.board.observe()
            self._sample_repeaters(self.board.sampled_gpio)
            self._sample_pin_interrupts(self.board.sampled_gpio)
            self._observe_stclk(self.board.sampled_gpio)
            self._observe_uart_modem(self.board.sampled_gpio)
            if self.adc.trigger_source in self.adc.TRIGGER_PINS:
                self.adc.observe_trigger_pin(self.board.sampled_gpio)
            if self.timer_capture_routes:
                self._observe_timer_capture(self.board.sampled_gpio)
            return
        signals = self.board.signals()
        powered = self.board.jumpers['JP16'] == 'closed'
        lcd_connected = all(f'LCD{i}' in signals for i in range(4))
        nib = sum(signals.get(f'LCD{i}', 0) << i for i in range(4))
        self.lcd.observe(powered and lcd_connected and 'LCD_EN' in signals,
                         signals.get('LCD_EN', 0), signals.get('LCD_RS', 0), nib)
        selected = sum(signals.get(f'DIG{i}', 0) << i for i in range(4))
        pattern = sum(signals.get(f'SEG{i}', 0) << i for i in range(8))
        connected = self.board.has_signal_connection('DIG') and self.board.has_signal_connection('SEG')
        self.seven.observe(self.elapsed_ns if self.realtime else self.ticks,
                           selected if connected else -1, pattern, dwell_tick=self.ticks)
        self._sample_repeaters(self.board.cached_gpio)
        self._sample_pin_interrupts(self.board.cached_gpio)
        self._observe_stclk(self.board.cached_gpio)
        self._observe_uart_modem(self.board.cached_gpio)
        if self.adc.trigger_source in self.adc.TRIGGER_PINS:
            self.adc.observe_trigger_pin(self.board.cached_gpio)
        if self.timer_capture_routes:
            self._observe_timer_capture(self.board.cached_gpio)

    def _sample_pin_interrupts(self, sample_gpio):
        ext_select = self.regs.get(self.PIN + 0x10, 0)
        ext_mask = sum(1 << n for n in range(4) if (ext_select >> (20 + 2 * n)) & 3 == 1) if ext_select else 0
        port2 = None
        if ext_mask:
            port2 = self._port_levels(2, sample_gpio(2))
            levels = (port2 >> 10) & ext_mask
            old_mask, old_levels = self._ext_sample
            mode = self.regs.get(self.SC + 0x148, 0)
            polarity = self.regs.get(self.SC + 0x14C, 0)
            active = ext_mask & ~(levels ^ polarity)
            edge = old_mask & (levels ^ old_levels)
            hits = active & (~mode | edge)
            if hits:
                address = self.SC + 0x140
                self.regs[address] = self.regs.get(address, 0) | hits
            self._ext_sample = (ext_mask, levels)
        else:
            self._ext_sample = (0, 0)

        if self.regs[self.SC + 0xC4] & (1 << 15):
            for port, offset in self.GPIO_IRQ_OFFSETS.items():
                base = self.GPIOINT + offset
                rising = self.regs.get(base + 12, 0)
                falling = self.regs.get(base + 16, 0)
                if not (rising or falling):
                    self._gpio_irq_samples.pop(port, None)
                    continue
                levels = port2 if port == 2 and port2 is not None else self._port_levels(port, sample_gpio(port))
                old_levels = self._gpio_irq_samples.get(port, levels)
                self._gpio_irq_samples[port] = levels
                gpio_pins = self._pin_pair_mask(port, 0)
                for address, hits in ((base, ~old_levels & levels & rising),
                                      (base + 4, old_levels & ~levels & falling)):
                    if hits & gpio_pins:
                        self.regs[address] = self.regs.get(address, 0) | (hits & gpio_pins)
        else:
            self._gpio_irq_samples.clear()

        ext_flags = self.regs.get(self.SC + 0x140, 0)
        requests = ext_flags << 18
        if self._gpio_interrupt_status():
            requests |= 1 << 21
        if self.active_irq is not None and self.active_irq >= 0:
            requests &= ~(1 << self.active_irq)
        self.pending_irq |= requests

    def _gpio_interrupt_status(self):
        if not self.regs[self.SC + 0xC4] & (1 << 15):
            return 0
        status = 0
        for port, offset in self.GPIO_IRQ_OFFSETS.items():
            base = self.GPIOINT + offset
            if self.regs.get(base, 0) or self.regs.get(base + 4, 0):
                status |= 1 << port
        return status

    def _gpio_interrupt_register(self, address):
        for port, offset in self.GPIO_IRQ_OFFSETS.items():
            index = address - (self.GPIOINT + offset)
            if index in (0, 4, 8, 12, 16):
                return port, offset, index
        return None

    def _gpio_addr(self, address):
        off = address - 0x2009C000
        port, reg = divmod(off, 0x20)
        return (port, reg) if 0 <= port < 5 and reg in (0, 0x10, 0x14, 0x18, 0x1C) else None

    def _clock_gated(self, address):
        # UM10360 table 46. Retain the last configured pins while gated.
        # Model inaccessible reads as zero and discard writes.
        if RTC_BASE <= address < RTC_BASE + 0x80:
            return not self.regs[self.SC + 0xc4] & (1 << 9)
        if (0x2009C000 <= address < 0x2009C0A0 or self.PIN <= address <= self.PIN + 0x7C
                or self.GPIOINT <= address <= self.GPIOINT + 0x34):
            return not (self.regs[self.SC + 0xC4] & (1 << 15))
        return False

    def read_word(self, address):
        if ETHERNET_BASE <= address < ETHERNET_BASE + 0x1000:
            return self.ethernet.read(address - ETHERNET_BASE)
        if self._clock_gated(address):
            return 0
        if self.SC <= address < self.SC + 0x4000:
            self.pll_feed_address = None
        if RTC_BASE <= address < RTC_BASE + 0x80:
            self._tick_timers_now()
            return self.rtc.read(address - RTC_BASE)
        spi = self.spi.get(address & ~0x3f)
        if spi is not None:
            self._tick_timers_now()
            return spi.read(address - spi.base) if spi.powered else 0
        i2c = self.i2c.get(address & ~0x3f)
        if i2c is not None:
            self._tick_timers_now()
            return i2c.read(address - i2c.base)
        if 0x40038000 <= address < 0x40048060:
            result = self.can.read(address)
            if result is not None:
                return result
        gaddr = self._gpio_addr(address)
        if gaddr:
            p, r = gaddr
            g = self.gpio[p]
            return {0: g.direction, 0x10: g.mask, 0x14: lambda: self.gpio_value(p),
                    0x18: g.latch, 0x1C: 0}[r]() if r == 0x14 else {0:g.direction,0x10:g.mask,0x18:g.latch,0x1C:0}[r]
        if self.PIN <= address <= self.PIN+0x7C:
            return self.regs.get(address, 0)
        if address == self.GPIOINT:
            return self._gpio_interrupt_status()
        if self._gpio_interrupt_register(address):
            return self.regs.get(address, 0)
        if self.SC <= address <= self.SC+0x1C8 and address-self.SC in self._sc_offsets():
            off = address - self.SC
            if off == 0x1A0:
                v = self.regs.get(address, 0)
                return v | (0x40 if v & 0x20 else 0)
            return self.regs.get(address, 0)
        if self.ADC <= address <= self.ADC+0x34:
            off = address - self.ADC
            if off in (0, 4, 0xC, 0x30, 0x34) or 0x10 <= off <= 0x2C and off % 4 == 0:
                if self.adc.trigger_source >= 4 or self.dac.enabled:
                    self._tick_timers_now()
                return self.adc.read(off)
        if address in (self.dac.BASE, self.dac.BASE + 4, self.dac.BASE + 8):
            self._tick_timers_now()
            return self.dac.read(address - self.dac.BASE)
        uart = self.uart_mmio.get(address & ~0x3FFF)
        if uart is not None and uart.has_offset(address - uart.base):
            if not uart.powered:
                return 0
            self._tick_timers_now()
            return uart.read(address - uart.base)
        if 0xE000E010 <= address <= 0xE000E01C:
            self._tick_timers_now()
            return self.systick.read(address - 0xE000E010)
        if self.watchdog.BASE <= address <= self.watchdog.BASE + 16:
            self._tick_timers_now()
            return self.watchdog.read(address - self.watchdog.BASE)
        if self.rit.BASE <= address <= self.rit.BASE + 12:
            self._tick_timers_now()
            return self.rit.read(address - self.rit.BASE) if self.rit.powered else 0
        if address == ICSR:
            return self._interrupt_status()
        if address == SHCSR:
            return self._handler_status()
        if address in (CFSR, HFSR, DFSR, MMFAR, BFAR):
            return self.regs.get(address, 0)
        if address == 0xE000ED0C:
            return 0xFA050000 | self.regs.get(address, 0)
        if address in (0xE000ED18, 0xE000ED1C, 0xE000ED20):
            return self.regs.get(address, 0)
        if address in (0xE000E100, 0xE000E104, 0xE000E180, 0xE000E184,
                       0xE000E200, 0xE000E204, 0xE000E280, 0xE000E284,
                       0xE000E300, 0xE000E304):
            if address < 0xE000E200:
                bitmap = self.enabled_irq
            elif address < 0xE000E300:
                bitmap = self.pending_irq
            else:
                bitmap = 0 if self.active_irq is None or self.active_irq < 0 else 1 << self.active_irq
                for irq in self.irq_stack:
                    if irq >= 0:
                        bitmap |= 1 << irq
            return (bitmap >> (32 if address & 4 else 0)) & 0xFFFFFFFF
        if address == 0xE000ED00:
            return 0x410FC231
        if address in (0xE000ED08, 0xE000ED10, 0xE000ED14) or 0xE000E400 <= address <= 0xE000E420:
            return self.regs.get(address, 0)
        timer = self.timers.get(address & ~0x3FFF)
        if timer is not None and address - timer.base in TIMER_OFFSETS:
            self._tick_timers_now()
            return timer.read(address - timer.base) if timer.powered else 0
        if self.PWM <= address <= self.PWM + 0x70 and address - self.PWM in self._pwm_offsets():
            self._tick_timers_now()
            return self.regs.get(address, 0) if self.pwm_capture.powered else 0
        raise FirmwareError(f'Unsupported register read at 0x{address:08X}.')

    @staticmethod
    def _sc_offsets():
        return {0,0x80,0x84,0x88,0x8C,0xA0,0xA4,0xA8,0xAC,0xC0,0xC4,0x104,
                0x108,0x10C,0x110,0x118,0x140,0x148,0x14C,0x180,0x184,0x188,
                0x1A0,0x1A8,0x1AC,0x1B0,0x1B8,0x1C0,0x1C4,0x1C8}

    def _feed_pll(self, address, byte, armed):
        # UM10360 4.5.8 and 4.6.6. STAT holds the applied configuration.
        if byte == 0xAA:
            self.pll_feed_address = address
        elif armed and byte == 0x55:
            base = address - 12
            shift = 24 if base == self.SC + 0x80 else 8
            control = self.regs.get(base, 0)
            config = self.regs.get(base + 4, 0)
            # Lock is instantaneous in this model.
            self.regs[base + 8] = config | ((control | ((control & 1) << 2)) << shift)

    def write_word(self, address, value, mask=0xFFFFFFFF):
        if ETHERNET_BASE <= address < ETHERNET_BASE + 0x1000:
            self.ethernet.write(address - ETHERNET_BASE, value, mask)
            return
        if self._clock_gated(address):
            return
        armed = self.pll_feed_address == address
        if self.SC <= address < self.SC + 0x4000:
            self.pll_feed_address = None
        if RTC_BASE <= address < RTC_BASE + 0x80:
            self._tick_timers_now()
            self.rtc.write(address - RTC_BASE, value, mask)
            self.rtc.request_irq(self)
            return
        spi = self.spi.get(address & ~0x3f)
        if spi is not None:
            self._tick_timers_now()
            if spi.powered:
                spi.write(address - spi.base, value, mask)
            return
        i2c = self.i2c.get(address & ~0x3f)
        if i2c is not None:
            self._tick_timers_now()
            i2c.write(address - i2c.base, value, mask)
            return
        if 0x40038000 <= address < 0x40048060 and self.can.write(address, value, mask):
            return
        value &= mask
        def store():
            self.regs[address] = ((self.regs.get(address, 0) & ~mask) | value) & 0xFFFFFFFF
        ga = self._gpio_addr(address)
        if ga:
            p,r = ga
            mask &= self.GPIO_PAD_MASKS[p]
            value &= mask
            g = self.gpio[p]
            if r == 0:
                g.direction = (g.direction & ~mask) | value
            elif r == 0x10:
                g.mask = (g.mask & ~mask) | value
            else:
                bits = mask & ~g.mask
                if r == 0x14:
                    g.latch = (g.latch & ~bits) | (value & bits)
                elif r == 0x18:
                    g.latch |= value & bits
                else:
                    g.latch &= ~(value & bits)
                self.gpio_events += 1
            self.observe()
            return
        if address == self.GPIOINT:
            return  # overall interrupt status is read-only
        if register := self._gpio_interrupt_register(address):
            port, offset, index = register
            if index == 8:
                base = self.GPIOINT + offset
                self.regs[base] = self.regs.get(base, 0) & ~value
                self.regs[base + 4] = self.regs.get(base + 4, 0) & ~value
            elif index in (12, 16):
                value &= self.GPIO_PAD_MASKS[port]
                store()
            self.observe()
            return
        if self.PIN <= address <= self.PIN+0x7C:
            offset = address - self.PIN
            mask &= self._pin_register_mask(offset)
            value &= mask
            if 0x40 <= offset < 0x68:
                self._update_pin_mode(address, value, mask)
            if offset < 0x28:
                self._tick_timers_now()  # settle old CAP wiring before changing PINSEL
            store()
            if offset < 0x28:
                self._update_timer_routes()
                self._update_uart_routes()
                if self.auto_wiring:
                    self.auto_wiring.pin_configuration(self)
                    self.auto_wiring.serial_configuration(self, self.uarts[3])
            self.observe()
            return
        if self.SC <= address <= self.SC+0x1C8 and address-self.SC in self._sc_offsets():
            # Account the preceding interval at the old clock/power settings
            # before applying the new clock configuration.
            self._tick_timers_now()
            self._tick_adc_now()
            off = address - self.SC
            if off in (0x88, 0xA8):
                return  # PLL status is read-only
            if off in (0x8C, 0xAC):
                if mask & 0xFF == 0xFF:
                    self._feed_pll(address, value & 0xFF, armed)
                return
            value &= {0x80: 3, 0x84: 0x00FF7FFF, 0xA0: 3, 0xA4: 0x7F,
                      0x104: 0xFF, 0x108: 0xF, 0x10C: 3, 0x1A0: 0x30,
                      0x1C4: 0xFF, 0xC4: 0xEFEFF7DE, 0x140: 0xF, 0x148: 0xF, 0x14C: 0xF}.get(off, 0xFFFFFFFF)
            if off == 0x180:
                self.regs[address] &= ~(value & 0x3F)
            elif address == self.SC+0x140:
                self.regs[address] = self.regs.get(address, 0) & ~value
            else:
                store()
            if off == 0xC4 and self.auto_wiring:
                self.auto_wiring.pin_configuration(self)
                self.auto_wiring.serial_configuration(self, self.uarts[3])
            self.observe()
            return
        if address in (self.dac.BASE, self.dac.BASE + 4, self.dac.BASE + 8):
            self._tick_timers_now()
            self.dac.write(address - self.dac.BASE, value, mask)
            if self.board.has_signal_connection('SCOPE'):
                self.observe()
            return
        if address in (self.ADC,self.ADC+0xC,self.ADC+0x34):
            if self.adc.trigger_source >= 4 or self.dac.enabled:
                self._tick_timers_now()
            self.adc.write(address - self.ADC, value, mask)
            if address == self.ADC and self.adc.trigger_source in self.adc.TRIGGER_PINS:
                self.observe()  # establish a baseline before the next external edge
            return
        uart = self.uart_mmio.get(address & ~0x3FFF)
        if uart is not None and uart.has_offset(address - uart.base):
            if uart.powered:
                self._tick_timers_now()
                uart.write(address - uart.base, value, mask)
                if self.auto_wiring and address - uart.base == 0x0C and not uart.dlab:
                    self.auto_wiring.serial_configuration(self, uart)
            return
        if 0xE000E010 <= address <= 0xE000E01C:
            self._tick_timers_now()
            self.systick.write(address - 0xE000E010, value, mask)
            return
        if self.watchdog.BASE <= address <= self.watchdog.BASE + 16:
            self._tick_timers_now()
            if not self.reset_requested:
                self.watchdog.write(address - self.watchdog.BASE, value, mask)
            return
        if self.rit.BASE <= address <= self.rit.BASE + 12:
            self._tick_timers_now()
            if self.rit.powered:
                self.rit.write(address - self.rit.BASE, value, mask)
            return
        if address == ICSR:
            if value & (1 << 31):
                self.pending_system |= 1 << (NMI + 16)
            if value & (1 << 27):
                self.pending_system &= ~(1 << 14)
            if value & (1 << 28):
                self.pending_system |= 1 << 14
            if value & (1 << 25):
                self.pending_system &= ~(1 << 15)
            if value & (1 << 26):
                self.pending_system |= 1 << 15
            return
        if address == SHCSR:
            enables = mask & 0x70000
            self.regs[address] = (self.regs.get(address, 0) & ~enables) | (value & enables)
            for irq, bit in EXCEPTION_PENDING_BITS.items():
                if mask & (1 << bit):
                    self.pending_system &= ~(1 << (irq + 16))
                    if value & (1 << bit):
                        self.pending_system |= 1 << (irq + 16)
            return
        if address in (CFSR, HFSR, DFSR):
            self.regs[address] = self.regs.get(address, 0) & ~value
            return
        if address in (MMFAR, BFAR):
            store()
            return
        if address == 0xE000EF00:
            irq = value & 0x1FF
            if irq < 35:
                self.pending_irq |= 1 << irq
            return
        if address in (0xE000ED18, 0xE000ED1C, 0xE000ED20) or 0xE000E400 <= address <= 0xE000E420:
            # SHPR1/2/3 and IPR0..8: only five priority bits per implemented byte.
            value &= {0xE000ED18: 0x00F8F8F8, 0xE000ED1C: 0xF8000000,
                      0xE000ED20: 0xF8F800F8, 0xE000E420: 0x00F8F8F8}.get(address, 0xF8F8F8F8)
            store()
            return
        if address in (0xE000E100, 0xE000E104, 0xE000E180, 0xE000E184,
                       0xE000E200, 0xE000E204, 0xE000E280, 0xE000E284):
            # UM10360 table 51: only IRQ32..34 exist in the second bank.
            bits = ((value & 7) << 32) if address & 4 else value
            attr = 'enabled_irq' if address < 0xE000E200 else 'pending_irq'
            old = getattr(self, attr)
            setattr(self, attr, old & ~bits if address & 0x80 else old | bits)
            return
        if address == 0xE000ED0C:
            if value >> 16 == 0x05FA:
                self.regs[address] = value & 0x700
                if value & 4:
                    self.request_reset(1 << 4)  # RSID.SYSRESET
            return
        if address in (0xE000ED08,0xE000ED10,0xE000ED14):
            if address == 0xE000ED08:
                value &= 0x3FFFFF00  # UM10360 table 659
            store()
            return
        timer = self.timers.get(address & ~0x3FFF)
        if timer is not None and address - timer.base in TIMER_OFFSETS:
            self._tick_timers_now()
            if timer.powered:
                offset = address - timer.base
                timer.write(offset, value, mask)
                if offset == 0x3C:
                    self.observe()
            return
        base = self.PWM
        off = address - base
        if off in self._pwm_offsets():
            self._tick_timers_now()
            if not self.pwm_capture.powered or off in (0x2C, 0x30, 0x34, 0x38):
                return
            previous_tcr = self.regs.get(base+4, 0)
            field_masks = {0: 0x73F, 4: 0xB, 0x14: 0x1FFFFF, 0x28: 0x3F,
                           0x4C: 0x7E7C, 0x50: 0x7F, 0x70: 0xF}
            mask &= field_masks.get(off, 0xFFFFFFFF)
            value &= mask
            if off == 0:
                self.regs[address] = self.regs.get(address, 0) & ~value
            elif off not in (8, 0x10) or not previous_tcr & 2:
                store()
            tcr = self.regs.get(base+4, 0)
            if off == 4 and tcr & 2:
                self.regs[base+8] = int(bool(tcr & 8))
                self.regs[base+0x10] = 0
                self.timer_fraction[base] = 0
                self.pclk_fraction[base] = 0
                self.pwm_initial_levels = [0] * 7
                self._pwm_boundary()
            if off == 4 and tcr & 8 and not previous_tcr & 8:
                self.regs[base+8] = max(1, self.regs.get(base+8, 0))
                self._pwm_boundary()
            if off == 0x70 or off == 4 and (tcr ^ previous_tcr) & 3:
                self.pwm_capture.sampled_levels[:] = self.pwm_capture.capture_levels
            # Match registers are direct in timer mode and shadowed in PWM mode.
            if off in self._pwm_match_offsets() and not tcr & 8:
                channel = self._pwm_match_offsets().index(off)
                self.pwm_latched[channel] = self.regs[address]
            return
        raise FirmwareError(f'Unsupported register write at 0x{address:08X}.')

    @staticmethod
    def _pwm_offsets():
        return {0, 4, 8, 0xC, 0x10, 0x14, 0x18, 0x1C, 0x20, 0x24, 0x28,
                0x2C, 0x30, 0x34, 0x38, 0x40, 0x44, 0x48, 0x4C, 0x50, 0x70}

    def timer_dma_requests(self):
        """Timer requests currently selected on GPDMA inputs 8–15."""
        self._tick_timers_now()
        selected = self.regs.get(self.SC + 0x1C4, 0)
        requests = sum(timer.dma_requests << (2 * index)
                       for index, timer in enumerate(self.timers.values()) if timer.powered)
        return (selected & requests) << 8

    def acknowledge_timer_dma_request(self, line):
        if not 8 <= line <= 15 or not self.timer_dma_requests() & (1 << line):
            return
        timer_index, channel = divmod(line - 8, 2)
        tuple(self.timers.values())[timer_index].dma_requests &= ~(1 << channel)

    def _tick_adc_now(self):
        self.adc.sync()

    def resume_clock(self):
        if self.realtime and self._clock_anchor is None:
            self._tick_timers_now()
            self._debug_clock_anchor = None
            self._clock_anchor = self._clock_ns()

    def pause_clock(self, *, debug=False):
        if self.realtime:
            self._tick_timers_now()
            self._tick_adc_now()
            self._clock_anchor = None
            self._debug_clock_anchor = self._clock_ns() if debug else None

    def core_clock_hz(self):
        source = self.regs.get(self.SC + 0x10C, 0) & 3
        oscillator = {0: 4_000_000, 1: 12_000_000, 2: 32_768}.get(source, 4_000_000)
        divider = (self.regs.get(self.SC + 0x104, 0) & 255) + 1
        pll = self.regs.get(self.SC + 0x88, 0)
        if (pll >> 24) & 3 == 3:
            multiplier = (pll & 0x7FFF) + 1
            predivider = ((pll >> 16) & 255) + 1
            return oscillator * 2 * multiplier // (predivider * divider)
        return oscillator // divider

    def peripheral_clock_hz(self, base):
        register, shift = {
            0x40004000: (0x1A8, 2), 0x40008000: (0x1A8, 4),
            0x40090000: (0x1AC, 12), 0x40094000: (0x1AC, 14),
            self.PWM: (0x1A8, 12), RepetitiveTimer.BASE: (0x1AC, 26),
            0x40020000: (0x1A8, 16), 0x40088000: (0x1AC, 10), 0x40030000: (0x1A8, 20),
            I2C_BASES[0]: (0x1A8, 14), I2C_BASES[1]: (0x1AC, 6),
            I2C_BASES[2]: (0x1AC, 20),
            UART_BASES[0]: (0x1A8, 6), UART_BASES[1]: (0x1A8, 8),
            UART_BASES[2]: (0x1AC, 16), UART_BASES[3]: (0x1AC, 18),
        }[base]
        selection = (self.regs.get(self.SC + register, 0) >> shift) & 3
        return self.core_clock_hz() // (4, 1, 2, 8)[selection]

    def _advance_rit(self, delta, *, debug_halted=False):
        if not delta or not self.rit.running(debug_halted):
            return
        if self.realtime:
            numerator = delta * self.peripheral_clock_hz(self.rit.BASE)
            denominator = 1_000_000_000
        else:
            select = (self.regs.get(self.SC + 0x1AC, 0) >> 26) & 3
            numerator = delta * (8 // (4, 1, 2, 8)[select])
            denominator = 8
        clocks, self.rit.fraction = divmod(numerator + self.rit.fraction, denominator)
        self.rit.advance(clocks)

    def _advance_watchdog(self, delta):
        if not self.watchdog.active_mode & Watchdog.ENABLE:
            return
        divider = (4, 1, 2, 8)[self.regs.get(self.SC + 0x1A8, 0) & 3]
        self.watchdog.advance(delta, core_hz=self.core_clock_hz(), pclk_divider=divider)

    def _advance_dac(self, delta):
        if not (self.dac.control & self.dac.COUNTER_ENABLE or self.dac.settle_at is not None):
            return
        divider = (4, 1, 2, 8)[(self.regs.get(self.SC + 0x1A8, 0) >> 22) & 3]
        self.dac.advance(delta, self.core_clock_hz(), divider, realtime=self.realtime)

    def _tick_timers_now(self):
        if self.reset_requested:
            return
        if self.realtime:
            if self._clock_anchor is None:
                if self._debug_clock_anchor is not None:
                    now = self._clock_ns()
                    self._advance_rit(max(0, now - self._debug_clock_anchor), debug_halted=True)
                    self._debug_clock_anchor = now
                return
            now = self._clock_ns()
            delta = max(0, now - self._clock_anchor)
            self._clock_anchor = now
            self.elapsed_ns += delta
            total = self.systick_fraction + delta * self.core_clock_hz()
            core_ticks, self.systick_fraction = divmod(total, 1_000_000_000)
            self.systick.advance(core_ticks)
            self._advance_rit(delta)
            self.rtc.advance(delta, self)
            self._advance_watchdog(delta)
            self._advance_dac(delta)
            self._advance_serial(delta)
            for base in (*self.TIMERS, self.PWM):
                if not delta or not self._timer_clock_active(base):
                    continue
                total = self.pclk_fraction.get(base, 0) + delta * self.peripheral_clock_hz(base)
                clocks, self.pclk_fraction[base] = divmod(total, 1_000_000_000)
                self._advance_timer_clocks(base, clocks)
        else:
            self.systick.advance(self.ticks - self.systick_last_tick)
            self.systick_last_tick = self.ticks
            delta = self.ticks - self.last_timer_tick
            if delta:
                self.last_timer_tick = self.ticks
                self._advance_rit(delta)
                self.rtc.advance(delta, self)
                self._advance_watchdog(delta)
                self._advance_dac(delta)
                self._advance_serial(delta)
                self._advance_timers(delta)

    def _timer_clock_active(self, base):
        if base == self.PWM:
            ctrl = self.regs.get(base + 4, 0)
            return self.pwm_capture.powered and not ctrl & 2 and bool(ctrl & 1 or self.regs.get(base + 0x28, 0))
        return self.timers[base].needs_clock()

    def timer_event_time(self, base, clocks_after):
        hz = self.peripheral_clock_hz(base)
        if self.realtime:
            elapsed = (clocks_after * 1_000_000_000 + self.pclk_fraction.get(base, 0)) // hz
            return max(0, self.elapsed_ns - elapsed)
        divider = max(1, self.core_clock_hz() // hz)
        elapsed = clocks_after * divider + self.timer_fraction.get(base, 0)
        return max(0, self.ticks - elapsed)

    def _advance_timer_clocks(self, base, clocks):
        if base == self.PWM:
            self._advance_pwm_clocks(clocks)
        else:
            self.timers[base].advance(clocks)

    def _advance_pwm_clocks(self, clocks):
        if not clocks:
            return
        base = self.PWM
        ctcr = self.regs.get(base + 0x70, 0)
        mode = ctcr & 3
        if self.pwm_capture.sampled_levels != self.pwm_capture.capture_levels:
            edge = self.pwm_capture._sample_capture(mode, ctcr >> 2)
            if self.regs.get(base + 4, 0) & 1 and (not mode or edge):
                self._advance_prescaler(base, 1)
            clocks -= 1
        if not mode and clocks and self.regs.get(base + 4, 0) & 1:
            self._advance_prescaler(base, clocks)

    def _advance_prescaler(self, base, clocks):
        pc = self.regs.get(base + 0x10, 0)
        pr = self.regs.get(base + 0xC, 0)
        steps = 0
        if pc > pr:
            # Lowering PR or writing PC does not reinterpret past clocks. PC
            # must wrap and reach equality with PR before the next TC increment.
            until_reset = ((pr - pc) & 0xFFFFFFFF) + 1
            if clocks < until_reset:
                self.regs[base + 0x10] = (pc + clocks) & 0xFFFFFFFF
                return
            clocks -= until_reset
            steps, pc = 1, 0
        additional, self.regs[base + 0x10] = divmod(pc + clocks, pr + 1)
        self._advance_counter(base, steps + additional)

    def _advance_timers(self, delta):
        for base in (*self.TIMERS, self.PWM):
            if not self._timer_clock_active(base):
                continue
            # Offline ticks represent deterministic core-clock progress. The
            # same PCLK selection and readable PR/PC prescaler still apply.
            divider = max(1, self.core_clock_hz() // self.peripheral_clock_hz(base))
            count = self.timer_fraction.get(base,0) + delta
            clocks, self.timer_fraction[base] = divmod(count, divider)
            self._advance_timer_clocks(base, clocks)

    def _advance_counter(self, base, steps):
        if base != self.PWM:
            self.timers[base].advance(steps * (self.timers[base].read(0xC) + 1))
            return
        if not steps:
            return
        irq = 9 if base == self.PWM else self.TIMERS[base][0]
        counter = self.regs.get(base+8,0)
        mcr = self.regs.get(base+0x14,0)
        pwm_mode = base == self.PWM and bool(self.regs.get(base+4, 0) & 8)
        if pwm_mode:
            # PWM holds TC=1..MR0, unlike Timer mode's zero-based count.
            # Work in elapsed cycle phase internally; Table447 resets TC to1.
            # Match actions occur on the edge after the held matching value,
            # so MR0 still specifies MR0 clocks rather than MR0-1 clocks.
            counter = (counter - 1) & 0xFFFFFFFF
        offsets = self._pwm_match_offsets() if base == self.PWM else (0x18,0x1C,0x20,0x24)

        def configured_matches():
            return [(self.pwm_latched[i] if pwm_mode else self.regs.get(base+off,0),
                     (mcr>>(3*i))&7, i) for i,off in enumerate(offsets)
                    if (mcr>>(3*i))&7 or (pwm_mode and i == 0)]

        matches = configured_matches()
        while steps:
            distances=[(((match-counter)&0xFFFFFFFF) or 0x100000000,action,i)
                       for match,action,i in matches]
            distance=min((d for d,_,_ in distances),default=steps+1)
            if distance>steps:
                counter=(counter+steps)&0xFFFFFFFF
                break
            counter=(counter+distance)&0xFFFFFFFF
            steps-=distance
            reset=stop=False
            for d,action,i in distances:
                if d!=distance:
                    continue
                if action&1:
                    self.regs[base]=self.regs.get(base,0)|(1<<self._match_ir_bit(base, i))
                    self.pending_irq|=1<<irq
                reset|=bool(action&2)
                stop|=bool(action&4)
                if pwm_mode and i == 0:
                    self._latch_pwm()
                    matches = configured_matches()
            if reset:
                counter=0
            if stop:
                self.regs[base+4]&=~1
                self.regs[base+0x10] = 0
                self.pclk_fraction[base] = 0
                self.timer_fraction[base] = 0
                break
            # IR flags latch rather than queue. Batch whole reset periods after
            # a host stall so a fast PWM cannot cause millions of Python loops.
            if reset:
                period = min((v for v, action, _ in matches if action & 2 and v), default=0)
                stop_in_period = any(0 < v <= period and action & 4 for v, action, _ in matches)
                if period and not stop_in_period and steps >= period:
                    for match, action, i in matches:
                        if 0 < match <= period and action & 1:
                            self.regs[base] = self.regs.get(base, 0) | (1 << self._match_ir_bit(base, i))
                            self.pending_irq |= 1 << irq
                    if pwm_mode:
                        self._pwm_boundary(self.pwm_latched)
                    steps %= period
        self.regs[base+8] = (counter + int(pwm_mode)) & 0xFFFFFFFF

    @staticmethod
    def _pwm_match_offsets():
        return (0x18, 0x1C, 0x20, 0x24, 0x40, 0x44, 0x48)

    @staticmethod
    def _match_ir_bit(base, channel):
        return channel + 4 if base == Machine.PWM and channel >= 4 else channel

    def _latch_pwm(self):
        old = self.pwm_latched.copy()
        enabled = self.regs.get(self.PWM + 0x50, 0)
        for channel, offset in enumerate(self._pwm_match_offsets()):
            if enabled & (1 << channel):
                self.pwm_latched[channel] = self.regs.get(self.PWM + offset, 0)
        self.regs[self.PWM + 0x50] = 0
        self._pwm_boundary(old)

    def pwm_level(self):
        self._tick_timers_now()
        return self.pwm_channel_level(4) if self.pwm_routes[1].get(23) == 4 else None

    def pwm_duty(self):
        self._tick_timers_now()
        if self.pwm_routes[1].get(23) != 4 or self.regs.get(self.PIN + 0x6C, 0) & (1 << 23):
            return 0.0
        pulse = self.pwm_pulse(4)
        return pulse[1] / self.pwm_latched[0] if pulse is not None else 0.0

    def _interrupt_status(self):
        active = 0 if self.active_irq is None else self.active_irq + 16
        highest = self._highest_pending_irq()
        pending = 0 if highest is None or self._irq_masked(highest, ignore_primask=True) else highest + 16
        return (active | (int(not self.irq_stack) << 11) | (pending << 12)
                | (int(bool(self.pending_irq)) << 22)
                | (int(bool(self.pending_system & (1 << 15))) << 26)
                | (int(bool(self.pending_system & (1 << 14))) << 28)
                | (int(bool(self.pending_system & (1 << (NMI + 16)))) << 31))

    def _handler_status(self):
        status = self.regs.get(SHCSR, 0)
        for irq in (*self.irq_stack, self.active_irq):
            if irq in EXCEPTION_ACTIVE_BITS:
                status |= 1 << EXCEPTION_ACTIVE_BITS[irq]
        for irq, bit in EXCEPTION_PENDING_BITS.items():
            if self.pending_system & (1 << (irq + 16)):
                status |= 1 << bit
        return status

    def _irq_priority(self, irq):
        if irq in (NMI, HARDFAULT):
            return -2 if irq == NMI else -1
        address = 0xE000E400 + irq if irq >= 0 else 0xE000ED18 + 12 + irq
        return (self.regs.get(address & ~3, 0) >> (8 * (address & 3))) & 0xF8

    def _highest_pending_irq(self):
        pending = self.pending_irq & self.enabled_irq
        candidates = [
            irq for irq in SYSTEM_EXCEPTIONS
            if self.pending_system & (1 << (irq + 16))
            and (irq not in FAULT_ENABLE_BITS or self.regs.get(SHCSR, 0) & (1 << FAULT_ENABLE_BITS[irq]))
        ]
        while pending:
            candidates.append((pending & -pending).bit_length() - 1)
            pending &= pending - 1
        return min(candidates, key=lambda irq: (self._irq_priority(irq), irq), default=None)

    def _exception_masks(self):
        uc = self.uc
        mask_regs = (UC_ARM_REG_FAULTMASK, UC_ARM_REG_PRIMASK, UC_ARM_REG_BASEPRI)
        if self.active_irq is not None or not uc.reg_read(UC_ARM_REG_CONTROL) & 1:
            return tuple(uc.reg_read(reg) for reg in mask_regs)
        # Unicorn exposes these registers through guest MRS, which reads zero in
        # unprivileged Thread mode. Read the actual masks in Handler mode and
        # restore xPSR before executing any guest instruction.
        xpsr = uc.reg_read(UC_ARM_REG_XPSR)
        uc.reg_write(UC_ARM_REG_XPSR, xpsr | 3)
        try:
            return tuple(uc.reg_read(reg) for reg in mask_regs)
        finally:
            uc.reg_write(UC_ARM_REG_XPSR, xpsr)

    def _priority_group_mask(self):
        group = (self.regs.get(0xE000ED0C, 0) >> 8) & 7
        return ~((1 << (group + 1)) - 1)

    def _irq_masked(self, irq, *, ignore_primask=False):
        if irq == NMI:
            return False
        faultmask, primask, basepri = self._exception_masks()
        if faultmask:
            return True
        if irq == HARDFAULT:
            return False
        if primask and not ignore_primask:
            return True
        group_mask = self._priority_group_mask()
        threshold = basepri & 0xF8
        return bool(threshold and (self._irq_priority(irq) & group_mask) >= (threshold & group_mask))

    def _can_preempt(self, irq):
        if self._irq_masked(irq):
            return False
        priority = self._irq_priority(irq)
        group_mask = self._priority_group_mask()
        if self.active_irq is None:
            return True
        active_priority = self._irq_priority(self.active_irq)
        if priority < 0 or active_priority < 0:
            return priority < active_priority
        return (priority & group_mask) < (active_priority & group_mask)

    def _next_irq(self):
        if not (self.pending_system or self.pending_irq & self.enabled_irq):
            return None
        irq = self._highest_pending_irq()
        return irq if irq is not None and self._can_preempt(irq) else None

    def _deliver_irq(self):
        irq = self._next_irq()
        if irq is not None:
            self._enter_exception(irq)

    def _enter_exception(self, irq):
        uc = self.uc
        vtor = self.regs.get(0xE000ED08, 0)
        try:
            handler = int.from_bytes(uc.mem_read(vtor + (16 + irq) * 4, 4), 'little')
        except UcError:
            self._discard_pending(irq)
            self._escalate_fault(irq, 1 << 1)
            return
        if not handler & 1:
            self._discard_pending(irq)
            self._raise_fault(USAGEFAULT, 1 << 17, source=irq)
            return

        control = uc.reg_read(UC_ARM_REG_CONTROL)
        on_psp = self.active_irq is None and bool(control & 2)
        # R13 selects the active bank and remains readable in unprivileged Thread mode.
        stack_top = uc.reg_read(UC_ARM_REG_SP)
        padding = 4 if self.regs.get(0xE000ED14, 0) & (1 << 9) and stack_top & 4 else 0
        frame = stack_top - 32 - padding
        values = [uc.reg_read(reg) for reg in FRAME_REGISTERS]
        values[-1] = (values[-1] & ~(1 << 9)) | (int(bool(padding)) << 9)
        try:
            uc.mem_write(frame, struct.pack('<8I', *values))
        except UcError:
            self._discard_pending(irq)
            self._fail(f'Exception {irq + 16} cannot stack at 0x{frame & 0xFFFFFFFF:08X}.')
            return
        uc.reg_write(UC_ARM_REG_SP, frame)
        if self.active_irq is not None:
            self.irq_stack.append(self.active_irq)
            exc_return = 0xFFFFFFF1
        else:
            exc_return = 0xFFFFFFFD if on_psp else 0xFFFFFFF9
        uc.reg_write(UC_ARM_REG_LR, exc_return)
        # Clear IT/ICI state when entering a handler and switch to Handler mode.
        uc.reg_write(UC_ARM_REG_XPSR, (values[-1] & 0xF8000000) | (1 << 24) | (16 + irq))
        uc.reg_write(UC_ARM_REG_CONTROL, control & ~2)
        uc.reg_write(UC_ARM_REG_PC, handler)
        self._discard_pending(irq)
        self.active_irq = irq
        self.irq_count += 1

    def _discard_pending(self, irq):
        if irq < 0:
            self.pending_system &= ~(1 << (irq + 16))
        else:
            self.pending_irq &= ~(1 << irq)

    def _escalate_fault(self, source, status):
        self.regs[HFSR] = self.regs.get(HFSR, 0) | status
        if source in (HARDFAULT, NMI) or not self._can_preempt(HARDFAULT):
            self._fail(f'Cortex-M3 lockup at PC 0x{self.uc.reg_read(UC_ARM_REG_PC):08X}.')
            return
        self._enter_exception(HARDFAULT)

    def _raise_fault(self, irq, status, *, source=None):
        self.regs[CFSR] = self.regs.get(CFSR, 0) | status
        if source == irq or source in (HARDFAULT, NMI):
            self._escalate_fault(source, 1 << 30)
        elif self.regs.get(SHCSR, 0) & (1 << FAULT_ENABLE_BITS[irq]) and self._can_preempt(irq):
            self._enter_exception(irq)
        else:
            self._escalate_fault(source, 1 << 30)

    def _refresh_interrupts(self):
        # NVIC pending is cleared on entry, but a peripheral whose flag remains
        # asserted must request service again after exception return.
        self._tick_adc_now()
        self.observe()
        self.rit.request_irq()
        self.watchdog.request_irq()
        self.rtc.request_irq(self)
        self.ethernet.request_irq()
        for controller in self.can.controllers:
            controller.request_irq()
        for controller in self.spi.values():
            controller.request_irq()
        for controller in self.i2c.values():
            controller.request_irq()
        for uart in self.uarts:
            uart.request_irq()
        for timer in self.timers.values():
            timer.request_irq()
        self.pwm_capture.request_irq()

    def _exception_return(self, uc):
        # Unicorn reports EXC_RETURN in PC with the Thumb bit stripped.
        token = uc.reg_read(UC_ARM_REG_PC) | 1
        to_thread = token in (0xFFFFFFF9, 0xFFFFFFFD)
        if not (to_thread or token == 0xFFFFFFF1) or to_thread == bool(self.irq_stack):
            self._raise_fault(USAGEFAULT, 1 << 18)
            return
        on_psp = token == 0xFFFFFFFD
        stack_reg = UC_ARM_REG_PSP if on_psp else UC_ARM_REG_MSP
        frame = uc.reg_read(stack_reg)
        try:
            values = struct.unpack('<8I', uc.mem_read(frame, 32))
        except UcError:
            self._raise_fault(BUSFAULT, 1 << 11)  # UNSTKERR
            return
        xpsr = values[-1]
        previous_irq = self.irq_stack[-1] if self.irq_stack else None
        expected_ipsr = 0 if previous_irq is None else previous_irq + 16
        if (xpsr & 0x1FF) != expected_ipsr:
            self._raise_fault(USAGEFAULT, 1 << 18)
            return
        if not xpsr & (1 << 24):
            self._raise_fault(USAGEFAULT, 1 << 17)
            return
        uc.reg_write(stack_reg, frame + 32 + (4 if xpsr & (1 << 9) else 0))
        for reg, value in zip(FRAME_REGISTERS[:-2], values[:-2]):
            uc.reg_write(reg, value)
        control = uc.reg_read(UC_ARM_REG_CONTROL)
        uc.reg_write(UC_ARM_REG_CONTROL, (control & ~2) | (2 if on_psp else 0))
        if self.active_irq != NMI:
            uc.reg_write(UC_ARM_REG_FAULTMASK, 0)
        uc.reg_write(UC_ARM_REG_XPSR, xpsr & ~(1 << 9))
        uc.reg_write(UC_ARM_REG_PC, values[-2] | 1)
        self.active_irq = self.irq_stack.pop() if self.irq_stack else None

    def _interrupt(self, uc, intno, _):
        if intno == 8 and self.active_irq is not None:
            self._exception_return(uc)
            uc.emu_stop()
        elif intno == 2:  # Unicorn has advanced PC over the SVC instruction.
            if self._can_preempt(SVC):
                self._enter_exception(SVC)
            else:
                self._escalate_fault(SVC, 1 << 30)
            uc.emu_stop()
        else:
            self._fail(f'Unsupported CPU exception {intno} at PC 0x{uc.reg_read(UC_ARM_REG_PC):08X}.')

    def _record_fault_address(self, uc, access, address, size, value, user_data):
        self.fault_address = address
        return False

    def _handle_execution_fault(self, errno):
        if errno == UC_ERR_INSN_INVALID:
            self._raise_fault(USAGEFAULT, 1 << 16)
        elif errno in (UC_ERR_FETCH_UNMAPPED, UC_ERR_FETCH_PROT):
            self._raise_fault(BUSFAULT, 1 << 8)  # IBUSERR
        elif errno in (UC_ERR_READ_UNMAPPED, UC_ERR_WRITE_UNMAPPED, UC_ERR_READ_PROT, UC_ERR_WRITE_PROT):
            self.regs[BFAR] = self.fault_address
            self._raise_fault(BUSFAULT, (1 << 9) | (1 << 15))
        else:
            return False
        return True

    def invalidate_translations(self):
        # Native Unicorn does not retrofit newly added hooks into translated
        # loops. The WASM bridge instruments blocks from its first execution
        # and has no ctl_remove_cache API.
        invalidate = getattr(self.uc, 'ctl_remove_cache', None)
        if invalidate is not None:
            for start, end in ((0, self.FLASH_SIZE), (0x10000000, 0x10008000),
                               (0x2007C000, 0x20084000)):
                invalidate(start, end)

    def _execute_slice(self, pc, end, *, count, timeout):
        self.fault_address = None
        try:
            self.uc.emu_start(pc | 1, end, count=count, timeout=timeout)
        except UcError as error:
            if not self.error and not self._handle_execution_fault(error.errno):
                raise

    def run(self, instructions=20000, *, timeout_us=None, until=None, fast=False):
        if self.reset_requested:
            return
        if self.error:
            raise FirmwareError(self.error)
        if timeout_us is None:
            # Offline instruction budgets must not be shortened by host load.
            # The live Runtime supplies its own short responsiveness deadline.
            timeout_us = 100_000 if self.realtime else 0
        try:
            if self._block_hook is None and not fast:
                self._block_hook = self.uc.hook_add(UC_HOOK_BLOCK, self._block)
                self.invalidate_translations()
            self._tick_timers_now()
            self._refresh_interrupts()
            if self.reset_requested:
                return
            self._deliver_irq()
            if self.error:
                raise FirmwareError(self.error)
            pc = self.uc.reg_read(UC_ARM_REG_PC)
            # EXC_RETURN stops Unicorn so we can restore the software frame.
            # In live mode, reserve part of this bounded slice for foreground
            # work after that return. Otherwise a 1 ms SysTick on a slower host
            # can become pending before every slice and starve main forever.
            live_irq = fast and self.realtime and self.active_irq is not None
            first_budget = max(1, instructions // 2) if live_irq else instructions
            self._execute_slice(pc, self.FLASH_SIZE if until is None else until,
                              count=first_budget, timeout=timeout_us)
            remaining = instructions - first_budget
            if live_irq and self.active_irq is None and remaining and not self.error and not self.reset_requested:
                pc = self.uc.reg_read(UC_ARM_REG_PC)
                # A retained precise hook still records dwell and pending
                # flags, but may not cancel this reserved foreground budget.
                self._defer_irq_stop = True
                try:
                    self._execute_slice(pc, self.FLASH_SIZE if until is None else until,
                                      count=remaining, timeout=timeout_us)
                finally:
                    self._defer_irq_stop = False
            if self._block_hook is None:
                # This is a scheduling budget, not a cycle counter. A timeout
                # or exception return may retire fewer instructions.
                self.ticks += instructions
            self._tick_timers_now()
            self._tick_adc_now()
            if self.error:
                raise FirmwareError(self.error)
        except UcError as e:
            self.error = f'Firmware execution failed at PC 0x{self.uc.reg_read(UC_ARM_REG_PC):08X}: {e}'
            raise FirmwareError(self.error) from e

    def snapshot(self):
        if self.dac.enabled or any(self.pwm_routes) or any(uart.frame for uart in self.uarts):
            self._tick_timers_now()
        uarts = {str(u.number): u.snapshot() for u in self.uarts}
        if self.board_model == 'om11043':
            gpio = []
            for port in range(5):
                gpio.append({
                    'port': port,
                    'direction': f'0x{self.gpio[port].direction:08X}',
                    'latch': f'0x{self.gpio[port].latch:08X}',
                    'value': f'0x{self.gpio_value(port):08X}',
                })
            leds = []
            for led in self.board.led_pins():
                output = self.pin_output(led['port'], led['pin'])
                leds.append({
                    **led,
                    'output': output,
                    'on': None,
                })
            return {'boardModel': self.board_model, 'boardName': self.board.name,
                    'leds': leds, 'gpio': gpio, 'inputs': dict(self.board.inputs), 'lab': self.board.lab(),
                    'uart1': uarts['1'], 'uarts': uarts, 'buses': self.buses.snapshot(),
                    'ethernet': self.ethernet.snapshot(),
                    'ticks': self.ticks, 'elapsedSeconds': self.elapsed_ns / 1_000_000_000,
                    'gpioEvents': self.gpio_events, 'interrupts': self.irq_count,
                    'pc': f'0x{self.uc.reg_read(UC_ARM_REG_PC):08X}',
                    'warnings': self.board.warnings[:], 'error': self.error}

        signals = self.board.signals()
        segments = self.seven.patterns(self.elapsed_ns if self.realtime else self.ticks,
                                      dwell_tick=self.ticks)
        if not (self.board.has_signal_connection('SEG') and self.board.has_signal_connection('DIG')):
            segments = [0]*4
        pwm = 0.0
        for group in self.board.groups():
            if 'PWM_LED' in group:
                pwm = self.pwm_duty() if 'P1.23' in group else float(signals.get('PWM_LED',0))
                if 'P1.23' in group and self.function(1,23) == 0:
                    pwm = float(signals.get('PWM_LED',0))
        return {'uarts': uarts, 'leds':[bool(signals.get(f'LED{i}',0)) for i in range(8)],
                'lcd':self.lcd.lines(self.board.jumpers['JP16'] == 'closed'),
                'segments':segments,'pwm':pwm,'cables':self.board.cables[:],
                **self.board.wiring_snapshot(signals),
                'jumpers':dict(self.board.jumpers),'pots':dict(self.board.pots),
                'keys':sorted(self.board.keys),'sw2':self.board.sw2,'sw2Pin':self.board.sw2_pin,
                'ticks':self.ticks,'elapsedSeconds':self.elapsed_ns / 1_000_000_000,
                'gpioEvents':self.gpio_events,'lcdEdges':self.lcd.edges,
                'interrupts':self.irq_count,'pc':f'0x{self.uc.reg_read(UC_ARM_REG_PC):08X}',
                'warnings':self.board.warnings[:], 'error':self.error,
                'gpio':[{'direction':f'0x{g.direction:08X}','latch':f'0x{g.latch:08X}'} for g in self.gpio]}
