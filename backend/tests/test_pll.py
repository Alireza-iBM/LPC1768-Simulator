from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

SC = Machine.SC


def feed(m, base):
    m.write_word(base + 12, 0xAA)
    m.write_word(base + 12, 0x55)


@pytest.mark.parametrize("base,config,shift", [(SC + 0x80, 0x50063, 24), (SC + 0xA0, 0x23, 8)])
def test_feed_sequence_and_readonly_status(base, config, shift):
    m = Machine(Path("examples/idle.hex").read_text())
    m.write_word(SC + 0x1A0, 0x20)
    m.write_word(base + 4, config)
    m.write_word(base, 1)
    m.write_word(base + 8, 0xFFFFFFFF)
    for wrong in (0x55, 0xAA, 0, 0x55):
        m.write_word(base + 12, wrong)
    assert m.read_word(base + 8) == 0
    m.write_word(base + 12, 0xAA)
    m.read_word(SC + 0xC4)
    m.write_word(base + 12, 0x55)
    assert m.read_word(base + 8) == 0
    m.write_word(base + 12, 0xAA)
    m.write_word(SC + 0x104, 3)
    m.write_word(base + 12, 0x55)
    assert m.read_word(base + 8) == 0
    m.write_word(base + 12, 0xAA)
    m.read_word(0xE000ED00)
    m.write_word(base + 12, 0x55)
    assert m.read_word(base + 8) == config | (5 << shift)
    m.write_word(base, 3)
    feed(m, base)
    assert m.read_word(base + 8) == config | (7 << shift)


def test_system_clock_uses_committed_settings():
    image = Compiler().compile("""
    #include <LPC17xx.h>
    int main(void) {
        LPC_SC->PLL0CON = 1;
        LPC_SC->PLL0CFG = 0;
        SystemCoreClockUpdate();
        *(volatile unsigned *)0x10007000 = SystemCoreClock;
        for (;;) {}
    }
    """)
    m = Machine(image.hex)
    assert m.core_clock_hz() == 4000000
    m.run(5000)
    assert m.read_word(SC + 0x88) == 0x07050063
    assert m.read_word(SC) & 0xF000 == 0x4000
    assert m.core_clock_hz() == 100000000
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == 100000000
    feed(m, SC + 0x80)
    assert m.core_clock_hz() == 3000000


def test_pconp_reset_and_gated_register_access():
    m = Machine(Path("examples/idle.hex").read_text(), board_model="om11043")
    power = SC + 0xC4
    default = m.read_word(power)
    assert default == 0x042887DE
    direction = 0x2009C020
    m.write_word(direction, 2)
    m.write_word(m.UART1 + 12, 3)
    m.write_word(power, default & ~((1 << 15) | (1 << 4)))
    for address in (direction, direction + 24, m.PIN, m.UART1 + 12):
        m.write_word(address, 0xFFFFFFFF)
        assert m.read_word(address) == 0
    m.write_word(power, default)
    assert m.read_word(direction) == 2
    assert m.read_word(direction + 24) == 0
    assert m.read_word(m.PIN) == 0
    assert m.read_word(m.UART1 + 12) == 3
