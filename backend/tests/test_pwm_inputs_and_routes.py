"""PWM1 capture, counter and output routing from UM10360 chapter 24."""
from pathlib import Path
import struct

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

PWM = Machine.PWM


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


def mux(m, port, pin, func):
    sh = (pin % 16) * 2
    m.write_word(m.PIN + 8 * port + (4 if pin >= 16 else 0), func << sh, 3 << sh)


def write_registers(m, values):
    for offset, value in values:
        m.write_word(PWM + offset, value)


def level_at(m, clock, time_us, pin):
    clock.ns = time_us * 1000
    return (m.read_word(0x2009C014 + pin[0] * 0x20) >> pin[1]) & 1


@pytest.mark.parametrize("rise,fall,expected", [
    (2, 7, [0, 0, 1, 1, 1, 1, 1, 0, 0, 0]),
    (7, 2, [1, 1, 0, 0, 0, 0, 0, 1, 1, 1]),
    (2, 2, [0] * 10),
    (0, 10, [0] * 10),
    (2, 11, [1] * 10),
    (11, 2, [0] * 10),
])
def test_double_edge_steady_levels_for_crossing_and_boundary_matches(bench, rise, fall, expected):
    m, clock = bench
    mux(m, 1, 20, 2)
    write_registers(m, [(0x18, 10), (0x1C, rise), (0x20, fall),
                        (0x14, 2), (0x4C, (1 << 10) | (1 << 2)), (4, 9)])
    assert [level_at(m, clock, i, (1, 20)) for i in range(10, 20)] == expected
    assert m.pwm_pulse(2)[1] == sum(expected)


def test_ler_retains_old_boundary_edge_once(bench):
    m, clock = bench
    mux(m, 1, 20, 2)
    write_registers(m, [(0x18, 10), (0x1C, 10), (0x20, 4), (0x14, 2),
                        (0x4C, (1 << 10) | 4), (4, 9)])
    assert level_at(m, clock, 8, (1, 20)) == 0
    write_registers(m, [(0x1C, 3), (0x20, 6), (0x50, 6)])
    assert level_at(m, clock, 9, (1, 20)) == 0
    assert level_at(m, clock, 10, (1, 20)) == 1
    assert m.read_word(PWM + 0x50) == 0
    assert level_at(m, clock, 16, (1, 20)) == 0
    assert level_at(m, clock, 20, (1, 20)) == 0
    assert level_at(m, clock, 23, (1, 20)) == 1


@pytest.mark.parametrize("channel,alternate,func", [
    (1, (1, 18), 2), (2, (1, 20), 2), (3, (1, 21), 2),
    (4, (1, 23), 2), (5, (1, 24), 2), (6, (1, 26), 2),
    (2, (3, 25), 3), (3, (3, 26), 3),
])
def test_pwm_routes_parallel_on_port2_and_each_alternate_pad(bench, channel, alternate, func):
    m, clock = bench
    primary = (2, channel - 1)
    mux(m, *primary, 1)
    mux(m, *alternate, func)
    match = (0x18, 0x1C, 0x20, 0x24, 0x40, 0x44, 0x48)[channel]
    write_registers(m, [(0x18, 10), (match, 4), (0x14, 2),
                        (0x4C, 1 << (8 + channel)), (4, 9)])
    assert level_at(m, clock, 2, alternate) == level_at(m, clock, 2, primary) == 1
    assert level_at(m, clock, 7, alternate) == level_at(m, clock, 7, primary) == 0
    assert level_at(m, clock, 12, alternate) == level_at(m, clock, 12, primary) == 1


def test_pwm_external_count_and_capture_with_multiple_pcap_routes(bench):
    m, clock = bench
    for a, b in (("S1", "P1.28"), ("S2", "P2.6"), ("S2", "P1.29")):
        m.board.patch({"op": "add", "a": a, "b": b})
    m.observe()
    mux(m, 1, 28, 2)
    mux(m, 2, 6, 1)
    mux(m, 1, 29, 2)
    mux(m, 2, 0, 1)
    write_registers(m, [(0x70, 3), (0x28, 0x3F), (0x18, 10),
                        (0x1C, 4), (0x14, 2), (0x4C, 1 << 9), (4, 9)])
    clock.ns += 1_000_000
    assert m.read_word(PWM + 8) == 1
    m.board.patch({"op": "switch", "id": "S1"})
    m.observe()
    clock.ns += 1000
    assert m.read_word(PWM + 8) == 2
    assert m.read_word(PWM + 0x2C) == 0  # selected as the external clock
    m.board.patch({"op": "switch", "id": "S2"})
    m.observe()
    clock.ns += 1000
    assert m.read_word(PWM + 8) == 2  # lower port PCAP1.0 route is still selected
    assert m.read_word(PWM + 0x30) == 2
    assert m.read_word(PWM) & 0x30 == 0x20
    assert m.read_word(0xE000E200) & (1 << 9)
    m.write_word(PWM + 0x30, 0xFFFF)
    m.write_word(PWM, 0x20)
    assert m.read_word(PWM + 0x30) == 2
    assert m.read_word(PWM) & 0x30 == 0


def test_compiled_pwm_capture_interrupt_reads_captured_tc():
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    void PWM1_IRQHandler(void) {
        LOG[0] = LPC_PWM1->CR0;
        LOG[1] = LPC_PWM1->IR;
        LPC_PWM1->IR = 16;
        LOG[2]++;
    }
    int main(void) {
        LPC_PINCON->PINSEL3 |= 2u << 24;
        LPC_PWM1->TC = 123;
        LPC_PWM1->CCR = 5;
        NVIC_EnableIRQ(PWM1_IRQn);
        while (1) {}
    }
    """
    m = Machine(Compiler().compile(source).hex, board_model="om11043")
    m.board.patch({"op": "add", "a": "S1", "b": "P1.28"})
    m.observe()
    m.run(5000)
    m.board.patch({"op": "switch", "id": "S1"})
    m.observe()
    for _ in range(4):
        m.run(5000)
    assert struct.unpack("<3I", m.uc.mem_read(0x10007000, 12)) == (123, 16, 1)
