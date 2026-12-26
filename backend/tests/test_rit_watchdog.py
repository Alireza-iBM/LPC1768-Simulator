"""LPC1768 RIT and watchdog registers, board timing and firmware behavior."""
import random
import struct
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine
from simulator.runtime import Runtime

RIT = 0x400B0000
WD = 0x40000000
MAILBOX = 0x10007000
NVIC_ISPR0 = 0xE000E200


class Clock:
    def __init__(self):
        self.ns = 0

    def __call__(self):
        return self.ns


def feed(m):
    m.write_word(WD + 8, 0xAA)
    m.write_word(WD + 8, 0x55)


@pytest.fixture
def timed():
    clock = Clock()
    m = Machine(Path("examples/idle.hex").read_text(), realtime=True, clock_ns=clock)
    m.resume_clock()
    return m, clock


def test_rit_power_register_reset_and_compare_mask(timed):
    m, clock = timed
    power = m.SC + 0xC4
    assert m.read_word(RIT) == 0  # PCONP.PCRIT resets off
    m.write_word(RIT, 100)
    m.write_word(power, m.read_word(power) | (1 << 16))
    assert [m.read_word(RIT + off) for off in (0, 4, 8, 12)] == [0xFFFFFFFF, 0, 12, 0]
    m.write_word(RIT, 0b1101)
    m.write_word(RIT + 4, 0b1010)  # compare x1x1, first match at count 5
    m.write_word(RIT + 8, 0xE)
    clock.ns = 4_000
    assert m.read_word(RIT + 12) == 4
    assert m.read_word(RIT + 8) == 0xE
    clock.ns += 1_000
    assert m.read_word(RIT + 12) == 0  # reset on the comparison edge
    assert m.read_word(RIT + 8) == 0xF
    assert m.read_word(NVIC_ISPR0) & (1 << 29)
    m.write_word(RIT + 8, 0xE)
    assert m.read_word(RIT + 8) == 0xF  # W0 has no effect on RITINT
    m.write_word(RIT + 8, 0xFFFFFFFF)
    assert m.read_word(RIT + 8) == 0xE
    clock.ns += (5 * 10_000_000 + 3) * 1_000
    assert m.read_word(RIT + 12) == 3
    assert m.read_word(RIT + 8) == 0xF
    m.write_word(power, m.read_word(power) & ~(1 << 16))
    clock.ns += 20_000
    assert m.read_word(RIT + 12) == 0
    m.write_word(power, m.read_word(power) | (1 << 16))
    assert m.read_word(RIT + 12) == 3


def test_rit_wrap_and_clock_select_changes(timed):
    m, clock = timed
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << 16))
    m.write_word(RIT, 0)
    m.write_word(RIT + 12, 0xFFFFFFFE)
    clock.ns += 1_000
    assert m.read_word(RIT + 12) == 0xFFFFFFFF
    assert m.read_word(RIT + 8) == 12
    clock.ns += 1_000
    assert m.read_word(RIT + 12) == 0
    assert m.read_word(RIT + 8) == 13  # wraps without auto-clear
    m.write_word(RIT + 8, 13)
    clock.ns += 3_000
    m.write_word(m.SC + 0x1AC, 1 << 26)
    clock.ns += 3_000
    assert m.read_word(RIT + 12) == 15
    m.write_word(RIT + 8, 4)  # disable counting
    clock.ns += 9000
    assert m.read_word(RIT + 12) == 15


def test_masked_rit_batch_matches_tick_oracle(timed):
    m, _ = timed
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << 16))
    rng = random.Random(1768)
    for _ in range(250):
        compare, mask = rng.randrange(256), rng.randrange(256)
        counter = rng.choice((rng.randrange(256), 0xFFFFFFFF - rng.randrange(16)))
        clear = rng.choice((0, 2))
        clocks = rng.randrange(513)
        m.write_word(RIT, compare)
        m.write_word(RIT + 4, mask)
        m.write_word(RIT + 12, counter)
        m.write_word(RIT + 8, 8 | clear | 1)
        matched = False
        for _ in range(clocks):
            counter = (counter + 1) & 0xFFFFFFFF
            if (counter ^ compare) & ~mask == 0:
                matched = True
                if clear:
                    counter = 0
        m.rit.advance(clocks)
        assert m.read_word(RIT + 12) == counter
        assert bool(m.read_word(RIT + 8) & 1) == matched


@pytest.mark.parametrize("halt", [False, True])
def test_rit_irq_handler_and_debug_halt(halt):
    source = """
    #include <LPC17xx.h>
    #define LOG (*(volatile unsigned *)0x10007000)
    void RIT_IRQHandler(void) { LOG++; LPC_RIT->RICTRL |= 1; }
    int main(void) {
        LPC_SC->PCONP |= 1u << 16;
        LPC_RIT->RICOMPVAL = 100;
        LPC_RIT->RICOUNTER = 0;
        LPC_RIT->RICTRL = CONTROL;
        NVIC_EnableIRQ(RIT_IRQn);
        while (1) {}
    }
    """.replace("CONTROL", str(0xE if halt else 0xA))
    rt = Runtime(start_worker=False, realtime=True)
    clock = Clock()
    try:
        rt.load(Compiler().compile(source).hex)
        m = rt.machine
        m._clock_ns = clock
        rt.control("run")
        m.run(5000, timeout_us=0)
        clock.ns = 4_000  # 100 PCLK at 25 MHz
        m.run(5000, timeout_us=0)
        assert struct.unpack("<I", m.uc.mem_read(MAILBOX, 4))[0] == 1
        assert m.read_word(RIT + 8) & 1 == 0
        rt.control("pause")
        clock.ns += 5000
        assert m.read_word(RIT + 12) == (0 if halt else 25)
        assert bool(m.read_word(RIT + 8) & 1) == (not halt)
        rt.control("resume")
        m.run(5000, timeout_us=0)
        assert struct.unpack("<I", m.uc.mem_read(MAILBOX, 4))[0] == (1 if halt else 2)
    finally:
        rt.close()


@pytest.mark.parametrize("source,hz", [(0, 4_000_000), (1, 1_000_000), (2, 32_768)])
def test_watchdog_clock_sources_underflow_boundary_and_sticky_irq(timed, source, hz):
    m, clock = timed
    assert m.read_word(WD + 12) == 0xFF
    m.write_word(WD + 4, 1)
    assert m.read_word(WD + 4) == 0xFF
    m.write_word(WD + 12, 123)  # read-only
    m.write_word(WD + 16, source | (1 << 31))
    m.write_word(WD + 16, 3)
    assert m.read_word(WD + 16) == source | (1 << 31)
    m.write_word(WD, 1)
    m.write_word(WD + 8, 0xAA)
    m.read_word(WD + 12)  # incomplete first feed must be ignored
    clock.ns += 2_000_000_000
    assert m.read_word(WD + 12) == 0xFF
    assert m.read_word(WD) == 1
    feed(m)
    m.write_word(WD, 0)
    assert m.read_word(WD) == 1  # set-only until underflow/reset
    clock.ns += (256 * 4 * 1_000_000_000 // hz) - 1
    assert m.read_word(WD + 12) == 0
    assert m.read_word(WD) == 1
    clock.ns += 1
    assert m.read_word(WD) == 0xC
    assert m.pending_irq & 1
    m.write_word(WD, 0)
    assert m.read_word(WD) == 8  # WDTOF clears on 0, WDINT stays latched
    m.pending_irq = 0
    m._refresh_interrupts()
    assert m.pending_irq & 1


def test_watchdog_reload_keeps_committed_mode_until_feed(timed):
    m, clock = timed
    m.write_word(WD, 1)
    m.write_word(WD + 4, 511)
    feed(m)
    clock.ns += 100_000  # 100 decrements at IRC/4
    assert m.read_word(WD + 12) == 411
    m.write_word(WD + 4, 255)
    assert m.read_word(WD + 12) == 411
    m.write_word(WD, 3)  # reset bit not committed yet
    clock.ns += 412_000
    assert m.read_word(WD) == 12
    assert not m.reset_requested
    m.write_word(WD, 3)
    feed(m)
    assert m.read_word(WD + 12) == 255
    clock.ns += 256_000
    m.run(1, timeout_us=0)
    assert m.reset_requested and m.reset_source == 4


def test_watchdog_bad_feed_resets_on_second_pclk(timed):
    m, clock = timed
    m.write_word(WD, 3)
    feed(m)
    m.write_word(WD + 8, 0xAA)
    m.read_word(m.SC + 0xC4)  # non-WDT accesses do not break a feed
    m.write_word(WD + 8, 0x55)
    clock.ns = 1_000
    assert m.read_word(WD + 12) == 254
    m.write_word(WD + 8, 0xAA)
    m.read_word(WD + 12)
    clock.ns += 1_000
    m.read_word(WD + 12)
    assert not m.reset_requested
    clock.ns += 1_000
    m.run(1, timeout_us=0)
    assert m.reset_requested and m.reset_source == 4
    assert not m.watchdog.status & m.watchdog.TIMEOUT  # feed error, not underflow


@pytest.mark.parametrize("stepping", [False, True])
def test_compiled_watchdog_restart_preserves_rsid_and_timeout_flag(stepping):
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    int main(void) {
        if (LPC_SC->RSID & 4) {
            LOG[1] = LPC_WDT->WDMOD;
            LOG[2] = LPC_SC->RSID;
            LPC_SC->RSID = 4;
            while (1) {}
        }
        LPC_SC->RSID = 1;
        LOG[0] = 123;
        LPC_RTC->GPREG4 = 0x1234abcd;
        LPC_WDT->WDTC = 255;
        LPC_WDT->WDMOD = 3;
        LPC_WDT->WDFEED = 0xAA;
        LPC_WDT->WDFEED = 0x55;
        while (1) {}
    }
    """
    rt = Runtime(start_worker=False)
    try:
        rt.load(Compiler().compile(source).hex)
        original = rt.machine
        if not stepping:
            rt.control("run")
        for _ in range(80):
            if stepping:
                rt.debug({"action": "step", "count": 1000})
            else:
                rt._run_slice()
            if rt.machine is not original:
                break
        assert original.reset_requested
        assert rt.machine is not original
        assert rt.machine.read_word(rt.machine.SC + 0x180) == 4
        assert rt.machine.read_word(0x40024054) == 0x1234abcd
        assert rt.machine.read_word(WD) == 4
        assert rt.machine.read_word(WD + 16) == 0
        assert rt.status == ("paused" if stepping else "running")
        rt.machine.run(5000)
        assert struct.unpack("<3I", rt.machine.uc.mem_read(MAILBOX, 12)) == (123, 4, 4)
        assert rt.machine.read_word(rt.machine.SC + 0x180) == 0
        rt.control("reset")
        assert rt.machine.read_word(WD) == 4
        assert rt.machine.read_word(rt.machine.SC + 0x180) == 2
    finally:
        rt.close()


def test_watchdog_clock_switch_preserves_partial_prescale(timed):
    m, clock = timed
    m.write_word(WD + 16, 1)  # 1 MHz PCLK at reset
    m.write_word(WD, 1)
    feed(m)
    clock.ns += 2_000  # two source clocks, half a prescaler period
    m.write_word(m.SC + 0x1A8, 1)  # WDT PCLK = CCLK = 4 MHz
    clock.ns += 499
    assert m.read_word(WD + 12) == 255
    clock.ns += 1
    assert m.read_word(WD + 12) == 254


def test_compiled_watchdog_irq_uses_vector_zero():
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    void WDT_IRQHandler(void) {
        LOG[0] = __get_IPSR();
        LOG[1] = LPC_WDT->WDMOD;
        LPC_WDT->WDMOD = 0;
        NVIC_DisableIRQ(WDT_IRQn);
        LOG[2]++;
    }
    int main(void) {
        NVIC_EnableIRQ(WDT_IRQn);
        LPC_WDT->WDMOD = 1;
        LPC_WDT->WDFEED = 0xAA;
        LPC_WDT->WDFEED = 0x55;
        while (1) {}
    }
    """
    m = Machine(Compiler().compile(source).hex)
    for _ in range(8):
        m.run(20_000)
    assert struct.unpack("<3I", m.uc.mem_read(MAILBOX, 12)) == (16, 12, 1)
    assert m.read_word(WD) == 8
    assert not m.reset_requested
