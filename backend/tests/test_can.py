"""UM10360 chapter 16, message-level CAN tests on the virtual board."""
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

CAN1 = 0x40044000
CAN2 = 0x40048000
AF = 0x4003c000
RAM = 0x40038000
CENTRAL = 0x40040000


def machine(source=None):
    image = Compiler().compile('#include "LPC17xx.h"\n' + source).hex if source else Path("examples/idle.hex").read_text()
    return Machine(image, board_model="om11043")


def connect(m, pads=("P9", "P10", "P30", "P29")):
    m.board.patch(dict(op="place", part="CAN", slot=0))
    for pad, socket in zip(pads, ("TX", "RX", "TX", "RX")):
        m.board.patch(dict(op="add", a=pad, b="CAN." + socket))


def enable(m):
    m.write_word(m.SC + 0xc4, m.read_word(m.SC + 0xc4) | (3 << 13))
    m.write_word(m.PIN, 5 | (10 << 8))


@pytest.mark.parametrize("base,bit", [(CAN1, 13), (CAN2, 14)])
def test_reset_power_and_restricted_writes(base, bit):
    m = machine()
    enable(m)
    assert m.read_word(AF) == 1
    assert m.read_word(CENTRAL) == 0x30300
    assert [m.read_word(base + o) for o in (0, 8, 20, 24, 28)] == [1, 0x3c, 0x1c0000, 96, 0x3c3c3c]
    m.write_word(base + 20, 0x1c0003)
    m.write_word(base + 24, 40)
    m.write_word(base, 0)
    m.write_word(base + 20, 7)
    m.write_word(base + 24, 10)
    m.write_word(base, 6)
    assert m.read_word(base) == 0
    assert m.read_word(base + 20) == 0x1c0003
    assert m.read_word(base + 24) == 40
    power = m.read_word(m.SC + 0xc4)
    m.write_word(m.SC + 0xc4, power & ~(1 << bit))
    assert m.read_word(base + 20) == 0
    m.write_word(base, 1)
    m.write_word(m.SC + 0xc4, power)
    assert m.read_word(base) == 0


@pytest.mark.parametrize("port", ["CAN1", "CAN2"])
def test_self_reception_firmware(port):
    m = machine("""
    int main(void) {
        LPC_SC->PCONP |= 3u << 13;
        LPC_CANAF->AFMR = 2;
        LPC_PORT->MOD = 4;
        LPC_PORT->TFI2 = (1u << 31) | (8u << 16);
        LPC_PORT->TID2 = 0x1234567;
        LPC_PORT->TDA2 = 0x44332211;
        LPC_PORT->TDB2 = 0x88776655;
        LPC_PORT->CMR = 0x50;
        while (!(LPC_PORT->GSR & 1)) {}
        volatile unsigned *out = (volatile unsigned *)0x10007000;
        out[0] = LPC_PORT->RID;
        out[1] = LPC_PORT->RDA;
        out[2] = LPC_PORT->RDB;
        LPC_PORT->CMR = 4;
        for (;;) {}
    }
    """.replace("LPC_PORT", "LPC_" + port))
    m.run(5000)
    assert m.uc.mem_read(0x10007000, 12) == bytes.fromhex("67452301 11223344 55667788")
    assert m.read_word(CENTRAL + 4) == 0


def test_can1_to_can2_filtered_interrupt_firmware():
    m = machine("""
    void CAN_IRQHandler(void) {
        if (LPC_CAN2->ICR & 1) {
            volatile unsigned *out = (volatile unsigned *)0x10007000;
            out[0] = LPC_CAN2->RID;
            out[1] = LPC_CAN2->RDA;
            out[2] = LPC_CAN2->RFS;
            LPC_CAN2->CMR = 4;
        }
    }
    int main(void) {
        LPC_SC->PCONP |= 3u << 13;
        LPC_PINCON->PINSEL0 = 0xa05;
        LPC_CANAF->AFMR = 1;
        LPC_CANAF_RAM->mask[0] = 0x21232124;
        LPC_CANAF->SFF_sa = 0;
        LPC_CANAF->SFF_GRP_sa = LPC_CANAF->EFF_sa = 4;
        LPC_CANAF->EFF_GRP_sa = LPC_CANAF->ENDofTable = 4;
        LPC_CANAF->AFMR = 0;
        LPC_CAN1->MOD = LPC_CAN2->MOD = 0;
        LPC_CAN2->IER = 1;
        NVIC_EnableIRQ(CAN_IRQn);
        LPC_CAN1->TFI3 = 4u << 16;
        LPC_CAN1->TID3 = 0x444;
        LPC_CAN1->CMR = 0x81;
        LPC_CAN1->TID3 = 0x124;
        LPC_CAN1->TDA3 = 0x12345678;
        LPC_CAN1->CMR = 0x81;
        for (;;) {}
    }
    """)
    connect(m)
    for _ in range(6):
        m.run(3000)
    assert m.irq_count == 1
    assert m.uc.mem_read(0x10007000, 12) == bytes.fromhex("24010000 78563412 01000400")
    assert m.read_word(CENTRAL + 4) == 0


def test_filter_sections_disable_and_rtr():
    m = machine()
    enable(m)
    connect(m)
    m.write_word(CAN1, 0)
    m.write_word(CAN2, 0)
    m.buses.receive("CAN1", 0x123, [])
    assert m.read_word(CENTRAL + 4) == 0
    for i, word in enumerate((0x01232123, 0x030003ff, 0x20123456, 0x10000, 0x1ffff)):
        m.write_word(RAM + 4 * i, word)
    for offset, value in zip((4, 8, 12, 16, 20), (0, 4, 8, 12, 20)):
        m.write_word(AF + offset, value)
    m.write_word(AF, 0)
    m.write_word(AF + 20, 0)
    assert m.read_word(AF + 20) == 20
    for base, ident, ext, index in [(CAN1, 0x123, False, 0), (CAN2, 0x123, False, 1),
                                     (CAN1, 0x3ff, False, 2), (CAN2, 0x123456, True, 3),
                                     (CAN1, 0x10000, True, 4)]:
        m.buses.receive("CAN1" if base == CAN1 else "CAN2", ident, [1, 2], ext, True)
        assert m.read_word(base + 32) == (ext << 31 | 0x40020000 | index)
        assert m.read_word(base + 36) == ident
        assert m.read_word(base + 40) == 0
        m.write_word(base + 4, 4)
    m.write_word(RAM, 0x10000000)
    assert m.read_word(RAM) == 0x11232123
    m.buses.receive("CAN1", 0x123, [])
    m.buses.receive("CAN2", 0x300, [])
    assert m.read_word(CENTRAL + 4) == 0


def test_double_buffer_and_interrupt_clear():
    m = machine()
    enable(m)
    connect(m)
    m.write_word(AF, 2)
    m.write_word(CAN1, 0)
    m.write_word(CAN1 + 16, 9)
    for ident in (10, 11, 12):
        m.buses.receive("CAN1", ident, [])
    assert m.read_word(CENTRAL + 4) == 0x10100
    assert m.read_word(CAN1 + 12) == 9
    assert m.read_word(CAN1 + 12) == 1
    assert m.read_word(CAN1 + 36) == 10
    m.write_word(CAN1 + 4, 12)
    assert m.read_word(CAN1 + 36) == 11
    assert m.read_word(CAN1 + 12) == 1
    m.write_word(CAN1 + 4, 4)
    assert m.read_word(CAN1 + 12) == 0


def test_local_priority_and_alternate_pin_routes():
    m = machine()
    enable(m)
    m.write_word(m.PIN, 0)
    m.write_word(m.PIN + 4, 15 << 10)
    m.write_word(m.PIN + 16, 5 << 14)
    connect(m, ("P0.21", "P0.22", "P2.7", "P2.8"))
    m.write_word(AF, 2)
    m.write_word(CAN1, 0)
    m.write_word(CAN2, 0)
    m.write_word(CAN2 + 16, 0x602)
    for slot, ident in enumerate((3, 1, 2)):
        m.write_word(CAN2 + 48 + 16 * slot, 3 - slot)
        m.write_word(CAN2 + 52 + 16 * slot, ident)
    for mode, ident, irq in ((0, 1, 512), (8, 2, 1024)):
        m.write_word(CAN2, mode)
        m.write_word(CAN2 + 4, 0xe1)
        assert m.read_word(CAN2 + 12) == irq
        assert m.read_word(CAN2 + 12) == 0
        assert m.read_word(CAN1 + 36) == ident
        m.write_word(CAN1 + 4, 4)


def test_no_ack_warning_bus_off_and_recovery():
    m = machine()
    enable(m)
    m.write_word(CAN1, 0)
    m.write_word(CAN1 + 16, 0x84)
    m.write_word(CAN1 + 4, 0x23)
    assert m.read_word(CAN1 + 8) >> 24 == 8
    assert m.read_word(CAN1 + 12) == 0xd90080
    for _ in range(31):
        m.write_word(CAN1 + 4, 0x23)
    assert m.read_word(CAN1 + 8) >> 24 == 128
    assert m.read_word(CENTRAL + 8) == 1
    # UM10360 section 16.7.3: software can force bus-off through TXERR.
    m.write_word(CAN1, 1)
    m.write_word(CAN1 + 8, 255 << 24)
    m.write_word(CAN1, 0)
    assert m.read_word(CAN1) & 1
    assert m.read_word(CAN1 + 8) >> 24 == 127
    assert m.read_word(CENTRAL + 8) == 0x101
    m.write_word(CAN1, 0)
    assert m.read_word(CAN1 + 8) == 12
