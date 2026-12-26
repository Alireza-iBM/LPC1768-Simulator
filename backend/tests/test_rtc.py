"""UM10360 ch. 27: virtual 1 Hz clock, alarm, interrupt and backup registers."""
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine
from simulator.runtime import Runtime

BASE = 0x40024000
IDLE = Path("examples/idle.hex").read_text()


def machine(source=None):
    image = Compiler().compile('#include "LPC17xx.h"\n' + source).hex if source else IDLE
    return Machine(image)


def advance(m, seconds):
    m.ticks += seconds * m.core_clock_hz()
    m._tick_timers_now()


@pytest.mark.parametrize("year,month,day,doy,expected", [
    (2023, 2, 28, 59, (2023, 3, 1, 60)),
    (2024, 2, 28, 59, (2024, 2, 29, 60)),
    (2024, 2, 29, 60, (2024, 3, 1, 61)),
    (2100, 2, 28, 59, (2100, 2, 29, 60)),
    (2024, 4, 30, 121, (2024, 5, 1, 122)),
    (2024, 12, 31, 366, (2025, 1, 1, 1)),
    (4095, 12, 31, 365, (0, 1, 1, 1)),
])
def test_midnight_and_ctime(year, month, day, doy, expected):
    m = machine()
    for i, value in enumerate((59, 59, 23, day, 6, doy, month, year)):
        m.write_word(BASE + 0x20 + 4*i, value)
    m.write_word(BASE + 8, 1)
    advance(m, 1)
    y, mo, d, count = expected
    assert m.read_word(BASE + 0x14) == 0
    assert m.read_word(BASE + 0x18) == (y << 16 | mo << 8 | d)
    assert m.read_word(BASE + 0x1c) == count


def test_alarm_only_on_transition_and_independent_flags():
    m = machine()
    m.write_word(BASE + 0x24, 58)
    m.write_word(BASE + 0x20, 59)
    m.write_word(BASE + 0x64, 59)
    m.write_word(BASE + 16, 0xfd)
    m.write_word(BASE + 12, 2)
    m.write_word(BASE + 8, 1)
    advance(m, 1)
    assert m.read_word(BASE) == 3
    assert m.pending_irq & (1 << 17)
    m.write_word(BASE, 1)
    assert m.read_word(BASE) == 2
    m.write_word(BASE, 2)
    advance(m, 59)
    assert m.read_word(BASE) == 0
    advance(m, 1)
    assert m.read_word(BASE) == 1
    m.write_word(BASE, 3)
    m.write_word(BASE + 16, 255)
    m.write_word(BASE + 12, 0)
    advance(m, 3600)
    assert m.read_word(BASE) == 0


def test_register_masks_and_auxiliary_flag():
    m = machine()
    assert m.read_word(BASE + 0x5c) == 16
    m.write_word(BASE + 0x58, 0xffffffff)
    assert m.read_word(BASE + 0x58) == 16
    assert m.pending_irq & (1 << 17)
    m.write_word(BASE + 0x5c, 16)
    assert m.read_word(BASE + 0x5c) == 0
    m.write_word(BASE + 0x20, 0xffffffff)
    assert m.read_word(BASE + 0x20) == 63
    m.write_word(BASE + 0x14, 0)
    assert m.read_word(BASE + 0x14) & 63 == 63
    m.write_word(BASE + 0x54, 0x12345678)
    m.write_word(BASE + 0x54, 0xab00, 0xff00)
    assert m.read_word(BASE + 0x54) == 0x1234ab78


def test_realtime_divider_pause_and_access_gate():
    now = 0
    m = Machine(IDLE, realtime=True, clock_ns=lambda: now)
    m.resume_clock()
    m.write_word(BASE + 8, 1)
    now += 900000000
    m.write_word(BASE + 8, 3)
    now += 2000000000
    m.write_word(BASE + 8, 1)
    now += 999999999
    assert m.read_word(BASE + 0x20) == 0
    m.pause_clock()
    now += 5000000000
    m.resume_clock()
    now += 1
    assert m.read_word(BASE + 0x20) == 1
    power = m.read_word(m.SC + 0xc4)
    m.write_word(m.SC + 0xc4, power & ~(1 << 9))
    m.write_word(BASE + 0x20, 45)
    now += 1000000000
    assert m.read_word(BASE + 0x20) == 0
    m.write_word(m.SC + 0xc4, power)
    assert m.read_word(BASE + 0x20) == 2


def test_calibration_forward_and_backward():
    m = machine()
    m.write_word(BASE + 0x40, 2)
    m.write_word(BASE + 8, 1)
    advance(m, 2)
    assert m.read_word(BASE + 0x20) == 3
    m.write_word(BASE + 0x40, (1 << 17) | 2)
    advance(m, 3)
    assert m.read_word(BASE + 0x20) == 5
    m.write_word(BASE + 8, 17)
    advance(m, 3)
    assert m.read_word(BASE + 0x20) == 8


def test_firmware_polling_midnight():
    m = machine("""
    int main(void) {
        LPC_SC->PCONP |= 1u << 9;
        LPC_RTC->CCR = 2;
        LPC_RTC->YEAR = 2024;
        LPC_RTC->MONTH = 12;
        LPC_RTC->DOM = 31;
        LPC_RTC->DOY = 366;
        LPC_RTC->DOW = 2;
        LPC_RTC->HOUR = 23;
        LPC_RTC->MIN = 59;
        LPC_RTC->SEC = 59;
        LPC_RTC->CCR = 1;
        while (LPC_RTC->SEC == 59) {}
        LPC_RTC->GPREG0 = LPC_RTC->CTIME0;
        LPC_RTC->GPREG1 = LPC_RTC->CTIME1;
        LPC_RTC->GPREG2 = LPC_RTC->CTIME2;
        for (;;) {}
    }
    """)
    m.run(2000)
    advance(m, 1)
    m.run(1000)
    assert m.read_word(BASE + 0x44) == 3 << 24
    assert m.read_word(BASE + 0x48) == (2025 << 16 | 0x101)
    assert m.read_word(BASE + 0x4c) == 1


def test_firmware_alarm_isr():
    m = machine("""
    void RTC_IRQHandler(void) {
        unsigned flags = LPC_RTC->ILR;
        LPC_RTC->GPREG3 |= flags;
        LPC_RTC->GPREG4++;
        LPC_RTC->ILR = flags;
    }
    int main(void) {
        LPC_RTC->SEC = 58;
        LPC_RTC->MIN = 4;
        LPC_RTC->CIIR = 2;
        LPC_RTC->ALSEC = 0;
        LPC_RTC->ALMIN = 5;
        LPC_RTC->AMR = 0xfc;
        NVIC_EnableIRQ(RTC_IRQn);
        LPC_RTC->CCR = 1;
        for (;;) {}
    }
    """)
    m.run(2000)
    advance(m, 2)
    for _ in range(3):
        m.run(1000)
    assert m.irq_count == 1
    assert m.read_word(BASE) == 0
    assert m.read_word(BASE + 0x50) == 3
    assert m.read_word(BASE + 0x54) == 1


@pytest.mark.parametrize("board", ["als", "om11043"])
def test_firmware_backup_across_system_reset_and_reload(board):
    rt = Runtime(start_worker=False, board_model=board)
    try:
        rt.compile("""
        #include "LPC17xx.h"
        int main(void) {
            if (LPC_RTC->GPREG0 != 0xdeadbeef) {
                LPC_RTC->GPREG0 = 0xdeadbeef;
                LPC_RTC->SEC = 33;
                LPC_RTC->CCR = 1;
                NVIC_SystemReset();
            }
            LPC_RTC->GPREG1 = LPC_RTC->SEC;
            for (;;) {}
        }
        """)
        rt.control("run")
        original = rt.machine
        rt._run_slice()
        assert rt.machine is not original
        rt._run_slice()
        assert rt.machine.read_word(BASE + 0x48) == 33
        advance(rt.machine, 2)
        rt.control("reset")
        assert rt.machine.read_word(BASE + 0x20) == 35
        rt.load(IDLE)
        assert rt.machine.read_word(BASE + 0x44) == 0xdeadbeef
        assert rt.machine.read_word(BASE + 0x20) == 35
    finally:
        rt.close()
