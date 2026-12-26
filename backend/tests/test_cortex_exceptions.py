import struct

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

MAILBOX = 0x10007000


def run_firmware(source, *, fast=False):
    m = Machine(Compiler().compile('#include <LPC17xx.h>\n' + source).hex, realtime=fast)
    for _ in range(12):
        m.run(5000, fast=fast, timeout_us=0)
    return m, struct.unpack('<16I', m.uc.mem_read(MAILBOX, 64))


@pytest.mark.parametrize('fast', [False, True])
def test_svc_stacks_on_psp_and_runs_on_msp(fast):
    m, log = run_firmware("""
    #define LOG ((volatile unsigned *)0x10007000)
    __attribute__((used)) void inspect_svc(unsigned exc_return) {
        unsigned *frame = (unsigned *)__get_PSP();
        LOG[0] = exc_return;
        LOG[1] = __get_IPSR();
        LOG[2] = __get_MSP();
        LOG[3] = __get_PSP();
        LOG[4] = (*(const unsigned short *)(frame[6] - 2)) & 0xFF;
        LOG[5] = frame[7];
        LOG[6] = SCB->SHCSR;
        frame[0] = 123;
    }
    __attribute__((naked)) void SVC_Handler(void) {
        __asm volatile ("mov r0, lr; b inspect_svc");
    }
    __attribute__((naked)) int main(void) {
        __asm volatile (
            "ldr r0, =0x10006004; msr psp, r0;"
            "movs r0, #3; msr control, r0; isb;"
            "svc #42;"
            "ldr r1, =0x10007000; str r0, [r1, #28];"
            "mov r0, sp; str r0, [r1, #32];"
            "mrs r0, control; str r0, [r1, #36];"
            "1: b 1b"
        );
    }
    """, fast=fast)
    assert log[0:2] == (0xFFFFFFFD, 11)
    assert 0x10006004 < log[2] <= m.initial_sp
    assert log[3:5] == (0x10005FE0, 42)
    assert log[5] & (1 << 9)
    assert log[6] & (1 << 7)
    assert log[7:10] == (123, 0x10006004, 3)
    assert m.active_irq is None


def test_svc_can_return_to_a_different_psp_frame():
    m, log = run_firmware("""
    #define LOG ((volatile unsigned *)0x10007000)
    static unsigned stack[64] __attribute__((aligned(8)));
    __attribute__((naked)) static void task(unsigned arg) {
        __asm volatile (
            "ldr r1, =0x10007000; str r0, [r1];"
            "mrs r0, control; str r0, [r1, #4]; 1: b 1b"
        );
    }
    __attribute__((used)) unsigned *make_frame(void) {
        unsigned *frame = stack + 56;
        frame[0] = 77;
        frame[6] = (unsigned)task & ~1u;
        frame[7] = 1u << 24;
        LOG[2] = (unsigned)(stack + 64);
        return frame;
    }
    __attribute__((naked)) void SVC_Handler(void) {
        __asm volatile (
            "push {r3, lr}; bl make_frame; pop {r3, lr};"
            "msr psp, r0; ldr lr, =0xFFFFFFFD; bx lr"
        );
    }
    int main(void) {
        __asm volatile ("svc #0");
        LOG[0] = 999;
        while (1) {}
    }
    """)
    from unicorn.arm_const import UC_ARM_REG_PSP
    assert log[:2] == (77, 2)
    assert m.uc.reg_read(UC_ARM_REG_PSP) == log[2]
    assert m.active_irq is None


@pytest.mark.parametrize('enabled', [False, True])
def test_undefined_instruction_uses_usagefault_or_escalates(enabled):
    setup = 'SCB->SHCSR = SCB_SHCSR_USGFAULTENA_Msk;' if enabled else ''
    _, log = run_firmware("""
    #define LOG ((volatile unsigned *)0x10007000)
    __attribute__((used)) void recover(unsigned *frame) {
        LOG[0] = __get_IPSR();
        LOG[1] = SCB->CFSR;
        LOG[2] = SCB->HFSR;
        SCB->CFSR = LOG[1];
        SCB->HFSR = LOG[2];
        frame[6] += 2;
    }
    __attribute__((naked)) void HardFault_Handler(void) {
        __asm volatile ("mrs r0, msp; b recover");
    }
    __attribute__((naked)) void UsageFault_Handler(void) {
        __asm volatile ("mrs r0, msp; b recover");
    }
    int main(void) {
    """ + setup + """
        __asm volatile ("udf #0");
        LOG[3] = SCB->CFSR;
        LOG[4] = SCB->HFSR;
        LOG[5] = 1;
        while (1) {}
    }
    """)
    assert log[:6] == (6 if enabled else 3, 1 << 16, 0 if enabled else 1 << 30, 0, 0, 1)


def test_precise_busfault_records_address_and_returns():
    _, log = run_firmware("""
    #define LOG ((volatile unsigned *)0x10007000)
    __attribute__((used)) void recover(unsigned *frame) {
        LOG[0] = __get_IPSR();
        LOG[1] = SCB->CFSR;
        LOG[2] = SCB->BFAR;
        frame[6] += 2;
    }
    __attribute__((naked)) void BusFault_Handler(void) {
        __asm volatile ("mrs r0, msp; b recover");
    }
    int main(void) {
        SCB->SHCSR = SCB_SHCSR_BUSFAULTENA_Msk;
        __asm volatile ("ldr r0, =0x60000000; ldr r0, [r0]" ::: "r0");
        LOG[3] = 1;
        while (1) {}
    }
    """)
    assert log[:4] == (5, (1 << 9) | (1 << 15), 0x60000000, 1)


def test_masked_pendsv_stays_pending_in_unprivileged_thread_and_nmi_runs():
    source = """
    #include <LPC17xx.h>
    #define LOG ((volatile unsigned *)0x10007000)
    void PendSV_Handler(void) { LOG[0] = LOG[0] * 10 + 2; }
    void NMI_Handler(void) {
        LOG[0] = LOG[0] * 10 + 1;
        __set_BASEPRI(0);
    }
    int main(void) {
        NVIC_SetPriority(PendSV_IRQn, 8);
        __set_BASEPRI(8 << 3);
        SCB->ICSR = SCB_ICSR_PENDSVSET_Msk;
        __set_CONTROL(1);
        __ISB();
        LOG[1] = __get_CONTROL();
        while (1) {}
    }
    """
    m = Machine(Compiler().compile(source).hex)
    m.run(5000)
    assert m.read_word(0xE000ED04) & (1 << 28)
    assert struct.unpack('<2I', m.uc.mem_read(MAILBOX, 8)) == (0, 1)
    m.write_word(0xE000ED04, 1 << 31)
    for _ in range(4):
        m.run(5000)
    assert struct.unpack('<2I', m.uc.mem_read(MAILBOX, 8)) == (12, 1)
    assert m.active_irq is None


def test_icsr_pending_view_respects_basepri_and_ignores_primask():
    from pathlib import Path
    from unicorn.arm_const import UC_ARM_REG_BASEPRI, UC_ARM_REG_PRIMASK

    m = Machine(Path("examples/idle.hex").read_text())
    m.write_word(0xE000ED08, 0xD0001180)
    assert m.read_word(0xE000ED08) == 0x10001100
    m.write_word(0xE000E400, 0x4000)
    m.write_word(0xE000E100, 2)
    m.write_word(0xE000EF00, 1)
    m.uc.reg_write(UC_ARM_REG_PRIMASK, 1)
    pending = m.read_word(0xE000ED04)
    assert (pending >> 12) & 0x3F == 17
    assert pending & (1 << 22)
    assert m._next_irq() is None
    m.uc.reg_write(UC_ARM_REG_BASEPRI, 0x40)
    assert m.read_word(0xE000ED04) & (0x3F << 12) == 0
