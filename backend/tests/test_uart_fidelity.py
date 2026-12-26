"""UART0–3 MMIO and virtual serial nets, UM10360 chapters 14–15."""
from fractions import Fraction
from pathlib import Path
import struct

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine
from simulator.runtime import Runtime
from simulator.server import create_app

BASES = (0x4000C000, 0x40010000, 0x40098000, 0x4009C000)
POWER = (3, 4, 24, 25)


class Clock:
    ns = 0

    def __call__(self):
        return self.ns


@pytest.fixture
def bench():
    clock = Clock()
    m = Machine(Path("examples/idle.hex").read_text(), board_model="om11043",
                realtime=True, clock_ns=clock)
    m.resume_clock()
    return m, clock


def powered(m, n):
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << POWER[n]))
    return BASES[n]


def configure(m, base, *, frame=3, divisor=1, fdr=0x10, fcr=1):
    m.write_word(base + 0xC, frame | 0x80)
    m.write_word(base, divisor & 0xFF)
    m.write_word(base + 4, divisor >> 8)
    m.write_word(base + 0x28, fdr)
    m.write_word(base + 0xC, frame)
    m.write_word(base + 8, fcr)


def mux(m, port, pin, func):
    sh = (pin % 16) * 2
    m.write_word(m.PIN + 8 * port + (4 if pin >= 16 else 0), func << sh, 3 << sh)


def wire(m, a, b):
    m.board.patch({"op": "add", "a": a, "b": b})
    m.observe()


@pytest.mark.parametrize("port", range(4))
def test_uart_reset_dlab_overlay_and_clock_selection(bench, port):
    m, clock = bench
    base = BASES[port]
    if port >= 2:
        assert m.read_word(base + 0x14) == 0
        m.write_word(base + 0x1C, 0xAA)
    powered(m, port)
    assert m.read_word(base + 8) == 1
    assert m.read_word(base + 0x14) == 0x60
    assert m.read_word(base + 0x1C) == 0
    scu, shift = ((0x1A8, 6), (0x1A8, 8), (0x1AC, 16), (0x1AC, 18))[port]
    mask = 3 << shift
    m.write_word(m.SC + scu, 1 << shift, mask)
    configure(m, base, divisor=0x102, fdr=0xA3)
    assert m.uarts[port].baud == Fraction(4_000_000 * 10, 16 * 258 * 13)
    m.write_word(base + 4, 5)
    m.write_word(base + 0xC, 0x83)
    assert m.read_word(base) == 2
    assert m.read_word(base + 4) == 1
    m.write_word(base + 0xC, 3)
    assert m.read_word(base + 4) == 5
    assert m.read_word(base + 8) == 0xC1
    m.write_word(base + 0x1C, 0x100 | port + 1)
    assert m.read_word(base + 0x1C) == port + 1
    assert all(m.read_word(other + 0x1C) == 0 for other in BASES if other != base)


@pytest.mark.parametrize("port", range(4))
def test_uart_transmit_shifter_fifo_flags_and_thre_ack(bench, port):
    m, clock = bench
    base = powered(m, port)
    configure(m, base)
    m.write_word(base + 4, 2)
    assert m.read_word(base + 8) == 0xC2
    assert m.read_word(base + 8) == 0xC1  # IIR acknowledges THRE
    m.write_word(base, ord('a'))
    assert m.read_word(base + 0x14) == 0x20  # THR empty while shifter works
    assert m.uarts[port].drain_transmit() == b''
    clock.ns = 143999
    assert m.read_word(base + 8) == 0xC1
    clock.ns = 144000  # 9 bit periods, excluding one stop bit
    assert m.read_word(base + 8) == 0xC2
    assert m.pending_irq & (1 << (5 + port))
    clock.ns = 159999
    assert m.read_word(base + 0x14) == 0x20
    clock.ns = 160000
    assert m.read_word(base + 0x14) == 0x60
    assert m.uarts[port].drain_transmit() == b'a'


def test_fifo_receive_timing_priorities_overrun_and_reset(bench):
    m, clock = bench
    base = powered(m, 0)
    configure(m, base, fcr=0x41)
    uart = m.uarts[0]
    m.write_word(base + 4, 7)
    assert m.read_word(base + 8) == 0xC2
    uart.receive_frame(11)
    clock.ns = 568999
    assert m.read_word(base + 8) == 0xC1
    clock.ns += 1
    assert m.read_word(base + 8) == 0xCC  # CTI below the four-byte trigger
    assert m.read_word(base) == 11
    assert m.read_word(base + 8) == 0xC1
    uart.receive_frame(1, errors=4)
    for value in range(2, 19):
        uart.receive_frame(value)
    assert m.read_word(base + 8) == 0xC6  # line-status has priority over RDA
    assert m.read_word(base + 0x14) & 0x87 == 0x87
    assert not m.read_word(base + 0x14) & 0x86
    assert m.read_word(base + 8) == 0xC4
    assert m.read_word(base + 0x58) & 31 == 16
    assert m.read_word(base) == 1  # overrun discarded incoming bytes
    m.write_word(base + 8, 0x43)
    assert m.read_word(base + 0x58) == 0
    assert m.read_word(base + 8) == 0xC1


def test_tx_fifo_reset_and_ter_preserve_active_character(bench):
    m, clock = bench
    base = powered(m, 2)
    configure(m, base)
    for byte in b'abc':
        m.write_word(base, byte)
    assert m.read_word(base + 0x58) >> 8 == 2
    m.write_word(base + 8, 5)  # TX reset, not the current shift register
    m.write_word(base + 0x30, 0)  # inhibit the next character
    m.write_word(base, ord('d'))
    clock.ns = 1_000_000
    assert m.read_word(base + 0x14) & 0x60 == 0
    assert m.uarts[2].drain_transmit() == b'a'
    m.write_word(base + 0x30, 0x80)
    clock.ns += 160_000
    assert m.read_word(base + 0x14) == 0x60
    assert m.uarts[2].drain_transmit() == b'd'


@pytest.mark.parametrize("frame_tx,frame_rx,value,expect,errors,time", [
    (3, 3, 0xA5, 0xA5, 0, 160000),
    (0xB, 0x1B, 0x41, 0x41, 4, 176000),  # odd versus even parity
    (3, 0, 0x00, 0x00, 8, 160000),       # receiver samples data bit 5 as stop
    (0, 0, 0xFF, 0x1F, 0, 112000),       # five data bits
    (0x43, 3, None, 0, 0x18, 160000),     # held spacing, break and framing error
])
def test_virtual_wire_checks_framing_parity_word_length_and_break(bench, frame_tx, frame_rx,
                                                                value, expect, errors, time):
    m, clock = bench
    tx, rx = powered(m, 0), powered(m, 2)
    configure(m, rx, frame=frame_rx)
    wire(m, "P0.2", "P0.11")
    mux(m, 0, 2, 1)
    mux(m, 0, 11, 1)
    configure(m, tx, frame=frame_tx)
    m.write_word(rx + 4, 5)
    if value is not None:
        m.write_word(tx, value)
    clock.ns = time - 1
    assert not m.read_word(rx + 0x14) & 1
    clock.ns += 1
    assert m.read_word(rx + 8) == (0xC6 if errors else 0xC4)
    assert m.read_word(rx + 0x14) & 0x1D == (errors | 1)
    assert m.read_word(rx) == expect


def test_wire_without_selected_function_does_not_deliver_frames(bench):
    m, clock = bench
    tx, rx = powered(m, 3), powered(m, 1)
    configure(m, tx)
    configure(m, rx)
    wire(m, "P4.28", "P2.1")
    mux(m, 4, 28, 3)
    m.write_word(tx, 0x35)
    clock.ns = 160_000
    assert m.read_word(rx + 0x14) == 0x60
    mux(m, 2, 1, 2)
    m.write_word(tx, 0x35)
    clock.ns += 160_000
    assert m.read_word(rx) == 0x35


def test_uart1_loopback_and_modem_control(bench):
    m, clock = bench
    base = powered(m, 1)
    configure(m, base)
    m.write_word(base + 4, 9)
    m.write_word(base + 0x10, 0x13)  # loopback + DTR + RTS
    assert m.read_word(base + 0x10) == 0x10
    assert m.read_word(base + 8) == 0xC0  # modem change
    assert m.read_word(base + 0x18) == 0x33
    assert m.read_word(base + 0x18) == 0x30  # MSR read clears delta
    m.write_word(base, 0xAA)
    assert m.uart1.tx_level() == 1  # TX wire held at marking state
    clock.ns += 160_000
    assert m.read_word(base + 8) == 0xC4
    assert m.read_word(base) == 0xAA


def test_uart1_virtual_cts_blocks_and_releases_transmission(bench):
    m, clock = bench
    base = powered(m, 1)
    configure(m, base)
    wire(m, "S1", "P0.17")
    m.board.patch({"op": "switch", "id": "S1"})  # CTS is active-low
    mux(m, 0, 17, 1)
    m.write_word(base + 0x10, 0x80)
    m.write_word(base, ord("Z"))
    clock.ns += 1_000_000
    assert m.read_word(base + 0x14) & 0x60 == 0
    m.board.patch({"op": "switch", "id": "S1"})
    m.observe()
    clock.ns += 160_000
    assert m.read_word(base + 0x14) == 0x60
    assert m.uart1.drain_transmit() == b'Z'


def test_compiled_uart3_receiver_interrupt_from_uart0_on_virtual_wires():
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    void UART3_IRQHandler(void) {
        LOG[0] = LPC_UART3->IIR;
        LOG[1] = LPC_UART3->RBR;
        LOG[2]++;
    }
    int main(void) {
        LPC_SC->PCONP |= 1u << 25;
        LPC_PINCON->PINSEL0 = 1u << 4 | 2u << 2;
        LPC_UART0->LCR = 3;
        LPC_UART3->LCR = 3;
        LPC_UART0->FCR = 1;
        LPC_UART3->FCR = 1;
        LPC_UART3->IER = 1;
        NVIC_EnableIRQ(UART3_IRQn);
        LPC_UART0->THR = 0x5A;
        for (;;) {}
    }
    """
    m = Machine(Compiler().compile(source).hex, board_model="om11043")
    wire(m, "P0.2", "P0.1")
    for _ in range(5):
        m.run(5000)
    assert struct.unpack("<3I", m.uc.mem_read(0x10007000, 12)) == (0xC4, 0x5A, 1)


def test_virtual_serial_api_can_select_a_port_while_keeping_legacy_default():
    rt = Runtime(start_worker=False, board_model="als")
    try:
        m = rt.machine
        base = powered(m, 3)
        configure(m, base)
        client = create_app(rt).test_client()
        assert client.post("/api/uart/receive", json={"port": True, "text": "G"}).status_code == 400
        reply = client.post("/api/uart/receive", json={"port": 3, "text": "G"})
        assert (reply.status_code, reply.json["port"], reply.json["accepted"]) == (200, 3, 1)
        assert m.read_word(base) == ord("G")
        assert m.read_word(BASES[1]) == 0
        m.write_word(base, ord("Y"))
        m.ticks += 10 * 16 * 4
        reply = client.post("/api/uart/transmit/read", json={"port": 3})
        assert reply.json["bytes"] == [ord("Y")]
    finally:
        rt.close()


def test_pconp_gate_preserves_uart_tx_and_discards_gated_access(bench):
    m, clock = bench
    base = powered(m, 3)
    configure(m, base)
    m.write_word(base, ord('a'))
    clock.ns = 80000
    power = m.read_word(m.SC + 0xC4)
    m.write_word(m.SC + 0xC4, power & ~(1 << 25))
    assert m.read_word(base + 0x14) == 0
    m.write_word(base, ord('z'))
    clock.ns += 1_000_000
    m.write_word(m.SC + 0xC4, power)
    clock.ns += 79999
    assert m.read_word(base + 0x14) == 0x20
    clock.ns += 1
    assert m.read_word(base + 0x14) == 0x60
    assert m.uarts[3].drain_transmit() == b'a'


def test_uart1_auto_rts_reasserts_at_previous_fifo_level(bench):
    m, _ = bench
    base = powered(m, 1)
    configure(m, base, fcr=0x81)  # trigger 8 with reassertion at 4
    mux(m, 0, 22, 1)
    m.write_word(base + 0x10, 0x40)
    assert m.pin_output(0, 22) == 0
    for value in range(8):
        m.uart1.receive_frame(value)
    assert m.pin_output(0, 22) == 1
    for _ in range(3):
        m.read_word(base)
    assert m.pin_output(0, 22) == 1
    m.read_word(base)
    assert m.pin_output(0, 22) == 0


def test_uart1_loopback_flow_control_resumes_queued_frames_after_reads(bench):
    m, clock = bench
    base = powered(m, 1)
    configure(m, base, fcr=0x41)
    m.write_word(base + 0x10, 0xD0)  # loopback + auto-CTS + auto-RTS
    for byte in b'abcdef':
        m.write_word(base, byte)
    clock.ns += 1_000_000  # enough for all six frames if CTS were ignored
    assert m.read_word(base + 0x58) == 4 | (2 << 8)
    assert bytes(m.read_word(base) for _ in range(3)) == b'abc'
    clock.ns += 1_000_000
    assert m.read_word(base + 0x58) == 3
    assert bytes(m.read_word(base) for _ in range(3)) == b'def'
