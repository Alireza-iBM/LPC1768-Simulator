"""UM10360 chapter 21 waveform, pin mux and IRQ regressions."""
import random
import struct
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

TIMER_CASES = (
    (0x40004000, 1, 1, (1, 26), (1, 27), (1, 28)),
    (0x40008000, 2, 2, (1, 18), (1, 19), (1, 22)),
    (0x40090000, 3, 22, (0, 4), (0, 5), (0, 6)),
    (0x40094000, 4, 23, (0, 23), (0, 24), (0, 10)),
)


class Pclk:
    """4 MHz IRC with the reset divide-by-four setting gives a 1 us PCLK."""

    def __init__(self):
        self.ns = 0

    def __call__(self):
        return self.ns

    def advance(self, cycles=1):
        self.ns += cycles * 1000


@pytest.fixture
def bench():
    clock = Pclk()
    machine = Machine(Path("examples/idle.hex").read_text(), board_model="om11043",
                      realtime=True, clock_ns=clock)
    machine.resume_clock()
    return machine, clock


def set_pin_function(m, pad, function):
    port, pin = pad
    address = m.PIN + 4 * (2 * port + pin // 16)
    shift = 2 * (pin % 16)
    m.write_word(address, function << shift, 3 << shift)


def patch(m, device, pad):
    port, pin = pad
    m.board.patch({"op": "add", "a": device, "b": f"P{port}.{pin}"})
    m.observe()


def toggle(m, switch):
    m.board.patch({"op": "switch", "id": switch})
    m.observe()


@pytest.mark.parametrize("base,irq,power,cap0,cap1,mat", TIMER_CASES)
def test_ctcr_counts_only_selected_edges_and_captures_other_channel(bench, base, irq, power, cap0, cap1, mat):
    m, clock = bench
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << power))
    patch(m, "S1", cap0)
    patch(m, "S2", cap1)
    set_pin_function(m, cap0, 3)
    set_pin_function(m, cap1, 3)
    m.write_word(base + 0x0C, 1)     # one TC increment for every two selected edges
    m.write_word(base + 0x70, 1)     # rising CAPn.0
    m.write_word(base + 0x28, 0x3F)  # CAPn.0 already serves as the count source
    m.write_word(base + 0x04, 1)
    clock.advance(500)
    assert m.read_word(base + 0x08) == 0
    toggle(m, "S1")
    assert m.read_word(base + 0x10) == 0
    clock.advance()
    assert m.read_word(base + 0x10) == 1
    toggle(m, "S1")  # falling edge ignored
    clock.advance()
    assert m.read_word(base + 0x10) == 1
    toggle(m, "S1")
    clock.advance()
    assert m.read_word(base + 0x08) == 1
    assert m.read_word(base + 0x2C) == 0
    toggle(m, "S2")
    clock.advance()
    assert m.read_word(base + 0x30) == 1
    assert m.read_word(base) == 1 << 5
    assert m.read_word(0xE000E200) & (1 << irq)
    m.write_word(base + 0x30, 123)
    assert m.read_word(base + 0x30) == 1
    m.write_word(base, 0)
    assert m.read_word(base) == 1 << 5
    m.write_word(base, 1 << 5)
    assert m.read_word(base) == 0


@pytest.mark.parametrize("mode,expected", [(1, 2), (2, 1), (3, 3), (6, 1), (0xA, 0)])
def test_ctcr_edge_selection_rejects_unsampled_glitches(bench, mode, expected):
    m, clock = bench
    base = 0x40004000
    for switch, pad in (("S1", (1, 26)), ("S2", (1, 27))):
        patch(m, switch, pad)
        set_pin_function(m, pad, 3)
    m.write_word(base + 0x70, mode)
    m.write_word(base + 4, 1)
    toggle(m, "S1")
    toggle(m, "S1")  # pulse entirely between two PCLK samples
    clock.advance()
    for _ in range(3):
        toggle(m, "S1")
        toggle(m, "S2")
        clock.advance()
    assert m.read_word(base + 8) == expected
    m.write_word(base + 4, 0)
    toggle(m, "S1")
    toggle(m, "S2")
    clock.advance(3)
    m.write_word(base + 4, 1)
    clock.advance()
    assert m.read_word(base + 8) == expected  # no replay after stop/start


@pytest.mark.parametrize("base,irq,power,cap0,cap1,mat", TIMER_CASES)
def test_external_match_drives_board_without_enabling_match_interrupt(bench, base, irq, power, cap0, cap1, mat):
    m, clock = bench
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << power))
    m.board.patch({"op": "place", "part": "LED", "position": [40, 40]})
    patch(m, "LED.IN", mat)
    set_pin_function(m, mat, 3)
    m.write_word(base + 0x18, 5)
    m.write_word(base + 0x3C, 3 << 4)
    m.write_word(base + 4, 1)
    clock.advance(5)
    assert m.read_word(base + 8) == 5
    assert m.read_word(base + 0x3C) & 1 == 0
    clock.advance()
    assert m.read_word(base + 0x3C) & 1 == 1
    assert m.snapshot()["lab"]["levels"]["LED.IN"] == 1
    assert m.read_word(base) == 0
    assert not (m.read_word(0xE000E200) & (1 << irq))
    set_pin_function(m, mat, 0)
    assert m.snapshot()["lab"]["levels"]["LED.IN"] is None


def test_match_reset_and_stop_follow_figures_115_and_116(bench):
    m, clock = bench
    timer0, timer1 = 0x40004000, 0x40008000
    for base, action in ((timer0, 3), (timer1, 5)):
        for offset, value in ((0xC, 2), (0x18, 6), (0x14, action), (4, 1)):
            m.write_word(base + offset, value)
    clock.advance(18)
    for base in (timer0, timer1):
        assert (m.read_word(base + 8), m.read_word(base + 0x10), m.read_word(base)) == (6, 0, 0)
    clock.advance(1)
    assert (m.read_word(timer0 + 8), m.read_word(timer0 + 0x10), m.read_word(timer0)) == (6, 1, 1)
    assert (m.read_word(timer1 + 8), m.read_word(timer1 + 0x10), m.read_word(timer1 + 4)) == (6, 0, 0)
    assert m.read_word(timer1) == 1
    clock.advance(2)
    assert (m.read_word(timer0 + 8), m.read_word(timer0 + 0x10), m.read_word(timer0)) == (0, 0, 1)


def test_dual_mat_routes_and_simultaneous_matches(bench):
    m, clock = bench
    base = 0x40004000
    for pin, function in [((1, 28), 3), ((3, 25), 2), ((1, 29), 3), ((3, 26), 2)]:
        set_pin_function(m, pin, function)
    m.write_word(base + 0x18, 1)
    m.write_word(base + 0x1C, 1)
    m.write_word(base + 0x14, 3 | (1 << 3))
    m.write_word(base + 0x3C, (3 << 4) | (1 << 6) | 2)
    m.write_word(base + 4, 1)
    clock.advance(2)
    assert m.read_word(base) == 3
    assert m.read_word(base + 0x3C) & 3 == 1
    assert m.pin_output(1, 28) == m.pin_output(3, 25) == 1
    assert m.pin_output(1, 29) == m.pin_output(3, 26) == 0


def test_dma_match_requests_obey_mux_w1c_and_ack(bench):
    m, clock = bench
    for index, (base, _, power, *_) in enumerate(TIMER_CASES):
        m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << power))
        m.write_word(base + 0x18, index + 1)
        m.write_word(base + 0x1C, index + 1)
        m.write_word(base + 4, 1)
    clock.advance(5)
    m.read_word(0x40094008)
    assert m.timer_dma_requests() == 0
    m.write_word(m.SC + 0x1C4, 0xFFFFFFFF)
    assert m.read_word(m.SC + 0x1C4) == 0xFF
    assert m.timer_dma_requests() == 0xFF00
    for index, (base, *_) in enumerate(TIMER_CASES):
        m.write_word(base, 1)
        assert not m.timer_dma_requests() & (1 << (8 + index * 2))
        m.acknowledge_timer_dma_request(9 + index * 2)
    assert m.timer_dma_requests() == 0


def test_compiled_capture_handler_on_selected_board_input():
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    void TIMER2_IRQHandler(void) {
        LOG[0] = LPC_TIM2->CR0;
        LOG[1] = LPC_TIM2->IR;
        LPC_TIM2->IR = 1u << 4;
        LOG[2]++;
    }
    int main(void) {
        LPC_SC->PCONP |= 1u << 22;
        LPC_PINCON->PINSEL0 |= 3u << 8;
        LPC_TIM2->CCR = 5;
        LPC_TIM2->TC = 123;
        NVIC_EnableIRQ(TIMER2_IRQn);
        while (1) {}
    }
    """
    m = Machine(Compiler().compile(source).hex, board_model="om11043")
    patch(m, "S1", (0, 4))
    m.run(5000)
    toggle(m, "S1")
    for _ in range(8):
        m.run(5000)
    assert struct.unpack("<3I", m.uc.mem_read(0x10007000, 12)) == (123, 16, 1)


@pytest.mark.parametrize("seed", [68, 173])
def test_bulk_match_schedule_agrees_with_pclk_by_pclk_oracle(bench, seed):
    m, clock = bench
    base = 0x40004000
    rng = random.Random(seed)
    for _ in range(100):
        pr = rng.randrange(5)
        mr = [rng.randrange(10) for _ in range(4)]
        actions = [rng.randrange(8) for _ in range(4)]
        emc = [rng.randrange(4) for _ in range(4)]
        ticks = rng.randrange(1, 250)
        tc = pc = flags = output = serviced = 0
        running, reset_pending = True, False
        for _ in range(ticks):
            if not running:
                break
            for channel, match in enumerate(mr):
                bit = 1 << channel
                if tc != match or serviced & bit:
                    continue
                serviced |= bit
                if actions[channel] & 1:
                    flags |= bit
                reset_pending |= bool(actions[channel] & 2)
                running &= not bool(actions[channel] & 4)
                if emc[channel] == 1:
                    output &= ~bit
                elif emc[channel] == 2:
                    output |= bit
                elif emc[channel] == 3:
                    output ^= bit
            if not running:
                if reset_pending:
                    tc = pc = 0
                break
            if pc == pr:
                tc = 0 if reset_pending else tc + 1
                pc = serviced = 0
                reset_pending = False
            else:
                pc += 1
        m.write_word(base + 4, 2)
        m.write_word(base, 0x3F)
        m.write_word(base + 0x0C, pr)
        for channel, value in enumerate(mr):
            m.write_word(base + 0x18 + channel * 4, value)
        m.write_word(base + 0x14, sum(action << (3 * i) for i, action in enumerate(actions)))
        m.write_word(base + 0x3C, sum(action << (4 + 2 * i) for i, action in enumerate(emc)))
        m.write_word(base + 4, 1)
        clock.advance(ticks)
        assert (m.read_word(base + 8), m.read_word(base + 0x10), m.read_word(base),
                m.read_word(base + 0x3C) & 15, bool(m.read_word(base + 4) & 1)) == (tc, pc, flags, output, running)
