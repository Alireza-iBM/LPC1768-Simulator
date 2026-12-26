"""Compile the independent LPC1768 register map and exercise CMSIS on Cortex-M3."""
import csv
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine


@pytest.mark.parametrize("backend", ["zig", "gcc", "clang"])
def test_device_register_layout(backend):
    compiler = Compiler(backend=backend)
    if not compiler.command:
        pytest.skip(f"{backend} unavailable")
    lines = ['#include "LPC17xx.h"', '#include "core_cm3.h"', '#include "system_LPC17xx.h"']
    with (Path(__file__).parent / "fixtures/lpc1768_offsets.csv").open() as f:
        for block, member, address in list(csv.reader(f))[1:]:
            expr = f"LPC_{block}_BASE"
            if member:
                expr += f" + offsetof(__typeof__(*LPC_{block}), {member})"
            lines.append(f'_Static_assert({expr} == {address}u, "{block}.{member}");')
    lines.extend([
        '_Static_assert(__NVIC_PRIO_BITS == 5, "priority width");',
        '_Static_assert(sizeof(LPC_GPIO1->FIOPIN) == 4, "GPIO word");',
        '_Static_assert(sizeof(LPC_UART0->RBR) == 1, "UART byte");',
        'int main(void) { for (;;) {} }',
    ])
    assert compiler.compile("\n".join(lines)).hex


def test_cmsis_priority_and_high_irq_from_firmware():
    firmware = Compiler().compile("""
    #include <core_cm3.h>
    #include <LPC17xx.h>
    int main(void) {
        SysTick_Config(100000);
        NVIC_SetPriority(CANActivity_IRQn, 19);
        NVIC_EnableIRQ(CANActivity_IRQn);
        if (NVIC_GetPriority(SysTick_IRQn) == 31 &&
            NVIC_GetPriority(CANActivity_IRQn) == 19)
            NVIC_SetPendingIRQ(USBActivity_IRQn);
        for (;;) {}
    }
    """)
    m = Machine(firmware.hex)
    m.run(5000)
    assert m.read_word(0xE000ED20) == 0xF8000000
    assert m.read_word(0xE000E104) == 4
    assert m.read_word(0xE000E204) == 2


def test_second_bank_preserves_first_and_masks_reserved_bits():
    m = Machine(Path("examples/idle.hex").read_text())
    for reg in (0xE000E100, 0xE000E200):
        m.write_word(reg, 8)
        m.write_word(reg + 4, 0xFFFFFFFF)
        assert m.read_word(reg + 4) == 7
        m.write_word(reg + 0x84, 5)
        assert m.read_word(reg + 0x84) == 2
        assert m.read_word(reg) == 8
    m.write_word(0xE000E420, 0xFFFFFFFF)
    assert m.read_word(0xE000E420) == 0x00F8F8F8


@pytest.mark.parametrize("priority,expected", [(0, 1), (0xF800, 2)])
def test_pending_irqs_use_priority_then_vector_number(priority, expected):
    m = Machine(Compiler().compile("int main(void) { for (;;) {} }").hex)
    m.enabled_irq = m.pending_irq = 6
    m.write_word(0xE000E400, priority)
    m._deliver_irq()
    assert m.active_irq == expected


def test_pendsv_priority_mask_and_nested_return():
    firmware = Compiler().compile("""
    #include <LPC17xx.h>
    #define LOG (*(volatile unsigned *)0x10007000)
    void TIMER0_IRQHandler(void) {
        LOG = LOG * 10 + 1;
        SCB->ICSR = SCB_ICSR_PENDSVSET_Msk;
        __ISB();
        LOG = LOG * 10 + 3;
    }
    void PendSV_Handler(void) {
        LOG = LOG * 10 + 2;
    }
    int main(void) {
        NVIC_SetPriority(TIMER0_IRQn, 12);
        NVIC_SetPriority(PendSV_IRQn, 4);
        NVIC_EnableIRQ(TIMER0_IRQn);
        __set_BASEPRI(8 << 3);
        NVIC_SetPendingIRQ(TIMER0_IRQn);
        for (;;) {}
    }
    """)
    from unicorn.arm_const import UC_ARM_REG_BASEPRI, UC_ARM_REG_SP
    m = Machine(firmware.hex)
    m.run(5000)
    assert m._next_irq() is None
    assert m.pending_irq & 2
    sp = m.uc.reg_read(UC_ARM_REG_SP)
    m.uc.reg_write(UC_ARM_REG_BASEPRI, 0)
    m.run(500)
    assert m.active_irq == 1
    assert m.read_word(0xE000ED04) & (1 << 28)
    m._deliver_irq()
    assert m.active_irq == -2
    assert m.read_word(0xE000E300) == 2
    assert m.read_word(0xE000ED04) & 0xFFF == 14
    m.run(500)
    assert m.active_irq == 1
    m.run(500)
    assert m.active_irq is None
    assert m.uc.reg_read(UC_ARM_REG_SP) == sp
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == 123


def test_aircr_key_and_subpriority():
    m = Machine(Path("examples/idle.hex").read_text())
    m.write_word(0xE000ED0C, 0x500)
    assert m.read_word(0xE000ED0C) == 0xFA050000
    m.write_word(0xE000ED0C, 0x05FA0500)
    assert m.read_word(0xE000ED0C) == 0xFA050500
    m.write_word(0xE000E400, 0x00404800)
    m.enabled_irq = m.pending_irq = 6
    assert m._next_irq() == 2
    m.active_irq = 1
    m.pending_irq = 4
    assert m._next_irq() is None
    m.write_word(0xE000ED04, 1 << 28)
    assert m._next_irq() == -2
    m.write_word(0xE000ED04, 1 << 27)
    assert m._next_irq() is None


@pytest.mark.parametrize("stepping", [False, True])
def test_cmsis_reset_returns_to_boot_with_sram_and_rsid(stepping):
    from simulator.runtime import Runtime
    firmware = Compiler().compile("""
    #include <LPC17xx.h>
    int main(void) {
        if (!(LPC_SC->RSID & 16)) {
            LPC_SC->RSID = 1;
            *(volatile unsigned *)0x10007000 = 123;
            NVIC_SystemReset();
        }
        for (;;) {}
    }
    """)
    rt = Runtime(start_worker=False)
    try:
        rt.load(firmware.hex)
        old = rt.machine
        old.write_word(0xE000ED0C, 4)
        assert not old.reset_requested
        if stepping:
            rt.debug({"action": "step", "count": 1000})
        else:
            rt.control("run")
            # A bounded live slice can expire mid-startup on a busy host.
            for _ in range(10):
                rt._run_slice()
                if rt.machine is not old:
                    break
        assert old.reset_requested
        assert rt.machine is not old
        assert rt.machine.read_word(Machine.SC + 0x180) == 16
        assert rt.machine.core_clock_hz() == 4000000
        assert int.from_bytes(rt.machine.uc.mem_read(0x10007000, 4), "little") == 123
        assert rt.status == ("paused" if stepping else "running")
        rt.machine.run(5000)
        assert not rt.machine.reset_requested
    finally:
        rt.close()
