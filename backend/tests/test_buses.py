from pathlib import Path
import pytest
from simulator.runtime import Runtime
from simulator.server import create_app
from simulator.buses import ROUTES

WIRES=[["P28","I2C.SDA"],["P27","I2C.SCL"],["P7","SPI.CLK"],["P6","SPI.SO"],["P5","SPI.SI"],["P8","SPI.CS"],["P9","CAN.TX"],["P10","CAN.RX"]]


@pytest.fixture
def rt():
    r=Runtime(start_worker=False,board_model='om11043')
    for i,name in enumerate(['I2C','SPI','CAN']):
        r.machine.board.patch(dict(op='place',part=name,slot=i))
    for a,b in WIRES:
        r.machine.board.patch(dict(op='add',a=a,b=b))
    yield r
    r.close()


def test_protocol_firmware(rt):
    rt.compile((Path(__file__).parents[2]/'protocols.c').read_text())
    m=rt.machine
    m.run(100000)
    assert m.buses.eeprom[18]==0x5a and m.buses.ram[32]==0xa5
    assert [l['output'] for l in rt.snapshot()['leds']]==[1,1,1,0]
    client=create_app(rt).test_client()
    frame=dict(op='canRx',channel='CAN1',id=0x321,bytes=[1,2,3,4])
    assert client.post('/api/lab',json=frame).status_code==200
    m.run(20000)
    assert m.buses.last['CAN1']['id']==0x322
    assert m.buses.last['CAN1']['data']==[254,253,252,251]
    assert rt.snapshot()['leds'][3]['output']==1
    for changes in [dict(id=2048),dict(bytes=[1]*9),dict(bytes=[True]),dict(channel='bad')]:
        assert client.post('/api/lab',json={**frame,**changes}).status_code==400


def setup_bus(m,name):
    base,bit,fn,pins=ROUTES[name]
    m.regs[m.SC+0xc4]|=1<<bit
    for dip in pins:
        _,pin=m.board.pads['P'+str(dip)]
        addr=m.PIN+4*(pin//16)
        shift=(pin%16)*2
        m.regs[addr]=(m.regs.get(addr,0)&~(3<<shift))|(fn<<shift)
    return base


def advance_i2c(m, periods):
    # Reset defaults: four core clocks per PCLK, eight PCLK per SCL.
    m.ticks += periods * 32
    m._tick_timers_now()


@pytest.mark.parametrize('name',['I2C0','I2C1','I2C2'])
def test_i2c_nack_and_recovery(rt,name):
    m=rt.machine
    base=setup_bus(m,name)
    m.board.wires=[[f'P{d}',f'I2C.{s}'] for d,s in zip(ROUTES[name][3],['SDA','SCL'])]
    m.board.rebuild()
    for addr,status in [(0xa2,0x20),(0xa3,0x48),(0xa0,0x18)]:
        m.write_word(base,0x60)
        advance_i2c(m, 1)
        assert m.read_word(base+4)==8
        m.write_word(base+8,addr)
        m.write_word(base+24,0x28)
        advance_i2c(m, 9)
        assert m.read_word(base+4)==status
        m.write_word(base,16)
        m.write_word(base+24,8)
        advance_i2c(m, 1)
    m.board.patch({'op':'clear'})
    m.write_word(base,0x60)
    advance_i2c(m, 1)
    m.write_word(base+8,0xa0)
    m.write_word(base+24,0x28)
    advance_i2c(m, 9)
    assert m.read_word(base+4)==0x20


@pytest.mark.parametrize('name',['SSP0','SSP1','SPI'])
def test_spi_cs(rt,name):
    m=rt.machine
    base=setup_bus(m,name)
    m.board.wires=[[f'P{d}',f'SPI.{s}'] for d,s in zip(ROUTES[name][3],['CLK','SO','SI'])]
    m.board.wires.append(['P8','SPI.CS'])
    m.board.rebuild()
    m.write_word(base,32 if name=='SPI' else 7)
    if name!='SPI':
        m.write_word(base+4,2)
    m.write_word(0x2009c000,64)
    def xfer(data):
        m.write_word(base+8,data)
        m.ticks += 256  # Eight bits at the default SPI divider and PCLK = CCLK/4.
        assert m.read_word(base+(4 if name=='SPI' else 12)) & (128 if name=='SPI' else 4)
        return m.read_word(base+8)
    for b in (2,1,2,0xee):
        xfer(b)
    m.write_word(0x2009c018,64)
    assert xfer(0)==255
    m.write_word(0x2009c01c,64)
    for b in (3,1,2):
        xfer(b)
    assert xfer(0)==0xee


@pytest.mark.parametrize('name',['CAN1','CAN2'])
def test_can_ext_and_release(rt,name):
    m=rt.machine
    base=setup_bus(m,name)
    m.board.wires=[[f'P{d}',f'CAN.{s}'] for d,s in zip(ROUTES[name][3],['TX','RX'])]
    m.board.rebuild()
    m.write_word(0x4003c000,2)
    m.write_word(base,0)
    m.buses.receive(name,0x1fffffff,list(range(8)),True)
    assert m.read_word(base+32)==0x80080400  # BP indicates bypass mode.
    assert m.read_word(base+36)==0x1fffffff
    assert m.read_word(base+44)==0x07060504
    m.write_word(base+4,4)
    assert not m.read_word(base+8)&1


def test_multiple_eeprom(rt):
    m=rt.machine
    base=setup_bus(m,'I2C2')
    m.board.patch(dict(op='place',part='I2C#2',slot=3))
    for a,b in WIRES[:2]:
        m.board.patch(dict(op='add',a=a,b=b.replace('I2C','I2C#2')))
    for address,value in [(0xa0,11),(0xa2,22)]:
        m.write_word(base,0x60)
        advance_i2c(m, 1)
        for data in [address,12,value]:
            m.write_word(base+8,data)
            m.write_word(base+24,0x28)
            advance_i2c(m, 9)
        m.write_word(base,16)
        m.write_word(base+24,8)
        advance_i2c(m, 1)
    assert m.buses.memories['I2C'][12]==11
    assert m.buses.memories['I2C#2'][12]==22


def test_multiple_spi(rt):
    m=rt.machine
    base=setup_bus(m,'SSP1')
    m.board.patch(dict(op='place',part='SPI#2',slot=3))
    for a,b in WIRES[2:5]:
        m.board.patch(dict(op='add',a=a,b=b.replace('SPI','SPI#2')))
    m.board.patch(dict(op='add',a='P0.4',b='SPI#2.CS'))
    m.write_word(base,7)
    m.write_word(base+4,2)
    m.write_word(0x2009c000,80)
    for pin,value in [(64,11),(16,22)]:
        m.write_word(0x2009c018,80)
        m.write_word(0x2009c01c,pin)
        for data in (2,0,9,value):
            m.write_word(base+8,data)
            m.ticks += 64
            m.read_word(base+8)
    assert m.buses.memories['SPI'][9]==11
    assert m.buses.memories['SPI#2'][9]==22

@pytest.mark.parametrize("number,offset,shift", [(0, 0x1a8, 14), (1, 0x1ac, 6), (2, 0x1ac, 20)])
def test_i2c_clock_interrupt_and_power(rt, number, offset, shift):
    m = rt.machine
    name = f"I2C{number}"
    base = setup_bus(m, name)
    power = 1 << ROUTES[name][1]
    irq = 1 << (10 + number)
    assert [m.read_word(base + i) for i in (0, 4, 16, 20)] == [0, 0xf8, 4, 4]
    m.write_word(base + 4, 0)
    m.write_word(base + 16, 0xffff0006)
    m.write_word(base + 20, 7)
    m.write_word(base + 48, 0xffffffff)
    assert m.read_word(base + 48) == 0xfe
    m.write_word(m.SC + offset, 1 << shift)
    m.write_word(base, 0x60)
    m.ticks += 12
    assert m.read_word(base + 4) == 0xf8
    assert not m.pending_irq & irq
    m.write_word(m.SC + 0xc4, m.read_word(m.SC + 0xc4) & ~power)
    m.ticks += 1000
    m.write_word(base + 16, 9)
    assert m.read_word(base + 16) == 0
    m.write_word(m.SC + 0xc4, m.read_word(m.SC + 0xc4) | power)
    assert m.read_word(base + 16) == 6
    m.ticks += 1
    assert m.read_word(base + 4) == 8
    assert m.pending_irq & irq
    m.write_word(base + 24, 0x20)
    advance_i2c(m, 30)
    assert m.read_word(base + 4) == 8
    m.write_word(base + 24, 0x40)
    assert m.read_word(base + 4) == 0xf8


def test_i2c_wired_slave_clock_stretch_and_repeated_start(rt):
    m = rt.machine
    master = setup_bus(m, "I2C0")
    slave = setup_bus(m, "I2C1")
    m.board.wires = [["P0.27", "P9"], ["P0.28", "P10"]]
    m.board.rebuild()
    m.write_word(slave + 32, 0x62)
    m.write_word(slave + 52, 2)
    m.write_word(slave, 0x44)
    m.write_word(master, 0x60)
    advance_i2c(m, 1)

    def transfer(data):
        m.write_word(master + 8, data)
        m.write_word(master + 24, 0x28)
        advance_i2c(m, 9)

    def states():
        return m.read_word(master + 4), m.read_word(slave + 4)

    transfer(0x60)
    assert states() == (0x18, 0x60)
    transfer(0x5a)
    assert states() == (0xf8, 0x60)
    m.write_word(slave + 24, 8)
    advance_i2c(m, 9)
    assert states() == (0x28, 0x80)
    assert m.read_word(slave + 8) == 0x5a
    m.write_word(slave + 24, 8)
    m.write_word(master, 0x20)
    m.write_word(master + 24, 8)
    advance_i2c(m, 1)
    assert states() == (0x10, 0xa0)
    m.write_word(slave + 24, 8)
    transfer(0x61)
    assert states() == (0x40, 0xa8)
    m.write_word(slave + 8, 0xa5)
    m.write_word(slave + 24, 8)
    m.write_word(master + 24, 12)
    advance_i2c(m, 9)
    assert states() == (0x58, 0xc0)
    assert m.read_word(master + 8) == 0xa5


def test_i2c0_eeprom_interrupt_firmware(rt):
    rt.compile("""
    #include "LPC17xx.h"
    void I2C0_IRQHandler(void) {
        switch (LPC_I2C0->I2STAT) {
        case 0x08: LPC_I2C0->I2DAT = 0xa0; break;
        case 0x18: LPC_I2C0->I2DAT = 0x13; break;
        case 0x28:
            if (LPC_I2C0->I2DAT == 0x13) LPC_I2C0->I2DAT = 0x93;
            else LPC_I2C0->I2CONSET = 0x10;
            break;
        default: for (;;) {}
        }
        LPC_I2C0->I2CONCLR = 0x28;
    }
    int main(void) {
        LPC_SC->PCONP |= 1u << 7;
        LPC_PINCON->PINSEL1 = (1u << 22) | (1u << 24);
        NVIC_EnableIRQ(I2C0_IRQn);
        LPC_I2C0->I2CONSET = 0x60;
        for (;;) {}
    }
    """)
    m = rt.machine
    m.board.patch(dict(op="add", a="P0.27", b="I2C.SDA"))
    m.board.patch(dict(op="add", a="P0.28", b="I2C.SCL"))
    for _ in range(16):
        m.run(2000)
    assert m.error is None
    assert m.irq_count == 4
    assert m.buses.eeprom[0x13] == 0x93
    assert m.read_word(0x4001c004) == 0xf8


@pytest.mark.parametrize("winner,loser", [("I2C0", "I2C1"), ("I2C1", "I2C0")])
def test_i2c_address_arbitration(rt, winner, loser):
    m = rt.machine
    low = setup_bus(m, winner)
    high = setup_bus(m, loser)
    m.board.wires = [["P0.27", "P9"], ["P0.28", "P10"],
                     ["P9", "I2C.SDA"], ["P10", "I2C.SCL"]]
    m.board.rebuild()
    for base in (low, high):
        m.write_word(base, 0x60)
    advance_i2c(m, 1)
    for base, address in ((low, 0xa0), (high, 0xa2)):
        m.write_word(base + 8, address)
        m.write_word(base + 24, 0x28)
    advance_i2c(m, 9)
    assert m.read_word(low + 4) == 0x18
    assert m.read_word(high + 4) == 0x38
    assert m.read_word(high) & 8


def test_i2c1_alternate_pins_and_disconnection(rt):
    m = rt.machine
    base = setup_bus(m, "I2C1")
    m.write_word(m.PIN, 0)
    m.write_word(m.PIN + 4, (3 << 6) | (3 << 8))
    m.board.wires = [["P0.19", "I2C.SDA"], ["P0.20", "I2C.SCL"]]
    m.board.rebuild()
    m.write_word(base, 0x60)
    advance_i2c(m, 1)
    m.write_word(base + 8, 0xa0)
    m.write_word(base + 24, 0x28)
    advance_i2c(m, 9)
    assert m.read_word(base + 4) == 0x18
    m.board.patch({"op": "clear"})
    m.write_word(base + 8, 0x10)
    m.write_word(base + 24, 8)
    advance_i2c(m, 9)
    assert m.read_word(base + 4) == 0x30


@pytest.mark.parametrize("stretch", [False, True])
def test_i2c_monitor_samples_without_ack(rt, stretch):
    m = rt.machine
    master = setup_bus(m, "I2C0")
    monitor = setup_bus(m, "I2C1")
    m.board.wires = [["P0.27", "P9"], ["P0.28", "P10"],
                     ["P9", "I2C.SDA"], ["P10", "I2C.SCL"]]
    m.board.rebuild()
    m.write_word(monitor + 28, 7 if stretch else 5)
    m.write_word(monitor, 0x44)
    m.write_word(master, 0x60)
    advance_i2c(m, 1)
    m.write_word(master + 8, 0xa0)
    m.write_word(master + 24, 0x28)
    advance_i2c(m, 9)
    assert m.read_word(monitor + 44) == 0xa0
    m.write_word(master + 8, 0x13)
    m.write_word(master + 24, 8)
    advance_i2c(m, 9)
    if stretch:
        assert m.read_word(master + 4) == 0xf8
        m.write_word(monitor + 24, 8)
        advance_i2c(m, 9)
    assert m.read_word(monitor + 44) == 0x13
    assert m.read_word(master + 4) == 0x28
    m.write_word(monitor + 24, 8)
    m.write_word(master, 0x20)
    m.write_word(master + 24, 8)
    advance_i2c(m, 1)
    m.write_word(monitor + 24, 8)
    m.write_word(monitor + 12, 0x62)
    m.write_word(master + 8, 0x62)
    m.write_word(master + 24, 0x28)
    advance_i2c(m, 9)
    assert m.read_word(master + 4) == 0x20
    assert m.read_word(monitor + 44) == 0x62


def test_i2c_realtime_pause_and_fractional_clock():
    from simulator.engine import Machine

    now = 0
    machine = Machine(Path("examples/idle.hex").read_text(), realtime=True, clock_ns=lambda: now)
    base = 0x4001c000
    machine.resume_clock()
    machine.write_word(base, 0x60)
    now = 7999
    assert machine.read_word(base + 4) == 0xf8
    machine.pause_clock()
    now += 1000000
    machine.resume_clock()
    assert machine.read_word(base + 4) == 0xf8
    now += 1
    assert machine.read_word(base + 4) == 8


@pytest.mark.parametrize("name", ["SSP0", "SSP1"])
def test_ssp_fifo_and_timeout(rt, name):
    m = rt.machine
    base = setup_bus(m, name)
    assert m.read_word(base + 12) == 3
    assert m.read_word(base + 24) == 8
    m.write_word(base, 7)
    m.write_word(base + 16, 2)
    m.write_word(base + 20, 7)
    m.write_word(base + 4, 3)
    for value in range(9):  # Shift register plus eight queued frames.
        m.write_word(base + 8, value)
    assert m.read_word(base + 12) == 16
    m.ticks += 9 * 64
    assert m.read_word(base + 12) == 15
    assert m.read_word(base + 28) == 5
    m.write_word(base + 32, 1)
    assert m.read_word(base + 28) == 4
    assert [m.read_word(base + 8) for _ in range(7)] == list(range(7))
    m.ticks += 255
    assert m.read_word(base + 28) == 0
    m.ticks += 1
    assert m.read_word(base + 28) == 2
    m.write_word(base + 32, 2)
    assert m.read_word(base + 28) == 0
    assert m.read_word(base + 8) == 7


def test_spi_status_data_sequence_and_power(rt):
    m = rt.machine
    base = setup_bus(m, "SPI")
    m.write_word(base, 0xa0)
    m.write_word(base + 12, 8)
    m.write_word(base + 8, 0x5a)
    m.write_word(base + 8, 0x33)
    assert m.read_word(base + 4) == 0x40
    m.read_word(base + 8)
    assert m.read_word(base + 4) == 0
    m.write_word(base + 28, 1)
    m.ticks += 255
    assert m.read_word(base + 4) == 0
    power = m.SC + 0xc4
    m.write_word(power, m.read_word(power) & ~(1 << 8))
    m.ticks += 500
    assert m.read_word(base) == 0
    m.write_word(power, m.read_word(power) | (1 << 8))
    m.ticks += 1
    assert m.read_word(base + 8) == 255
    assert m.read_word(base + 4) == 128
    assert m.read_word(base + 4) == 128
    m.read_word(base + 8)
    assert m.read_word(base + 4) == 0
    assert m.read_word(base + 28) == 1
    m.write_word(base + 28, 1)
    assert m.read_word(base + 28) == 0


@pytest.mark.parametrize("number", [0, 1])
def test_ssp_loopback_irq_firmware(rt, number):
    rt.compile("""
    #include "LPC17xx.h"
    #define PORT LPC_SSPn
    void SSPn_IRQHandler(void) {
        if (PORT->MIS & 4) {
            unsigned sum = 0;
            while (PORT->SR & 4) sum += PORT->DR;
            *(volatile unsigned *)0x10007000 = sum;
        }
    }
    int main(void) {
        LPC_SC->PCONP |= (1u << 21) | (1u << 10);
        PORT->CR0 = 11;
        PORT->CPSR = 4;
        PORT->CR1 = 3;
        PORT->IMSC = 4;
        NVIC_EnableIRQ(SSPn_IRQn);
        for (unsigned i = 1; i <= 4; i++) {
            while (!(PORT->SR & 2)) {}
            PORT->DR = 0xf100 + i;
        }
        for (;;) {}
    }
    """.replace("SSPn", f"SSP{number}"))
    m = rt.machine
    for _ in range(6):
        m.run(3000)
    assert m.irq_count == 1
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == 0x40a


def test_spi_wired_loopback_firmware(rt):
    rt.compile("""
    #include "LPC17xx.h"
    void SPI_IRQHandler(void) {
        if (LPC_SPI->SPSR & 0x80)
            *(volatile unsigned *)0x10007000 = LPC_SPI->SPDR;
        LPC_SPI->SPINT = 1;
    }
    int main(void) {
        LPC_SC->PCONP |= 1u << 8;
        LPC_PINCON->PINSEL0 = 3u << 30;
        LPC_PINCON->PINSEL1 = (3u << 2) | (3u << 4);
        LPC_SPI->SPCCR = 8;
        LPC_SPI->SPCR = 0xa4;
        NVIC_EnableIRQ(SPI_IRQn);
        LPC_SPI->SPDR = 0x9a36;
        for (;;) {}
    }
    """)
    m = rt.machine
    m.board.patch(dict(op="add", a="P11", b="P12"))
    for _ in range(5):
        m.run(2000)
    assert m.irq_count == 1
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == 0x9a36


def test_ssp_wired_full_duplex_firmware(rt):
    rt.compile("""
    #include "LPC17xx.h"
    int main(void) {
        LPC_SC->PCONP |= (1u << 21) | (1u << 10);
        LPC_PINCON->PINSEL0 = (2u << 30) | (0xaau << 12);
        LPC_PINCON->PINSEL1 = (2u << 2) | (2u << 4);
        LPC_SSP1->CR0 = 7;
        LPC_SSP1->CR1 = 6;
        LPC_SSP1->DR = 0x73;
        LPC_SSP0->CR0 = 7;
        LPC_SSP0->CPSR = 16;
        LPC_SSP0->CR1 = 2;
        LPC_SSP0->DR = 0x25;
        while (!(LPC_SSP0->SR & 4) || !(LPC_SSP1->SR & 4)) {}
        *(volatile unsigned *)0x10007000 = (LPC_SSP0->DR << 8) | LPC_SSP1->DR;
        for (;;) {}
    }
    """)
    m = rt.machine
    m.board.wires = [["P13", "P7"], ["P12", "P6"], ["P11", "P5"], ["P8", "G"]]
    m.board.rebuild()
    m.run(10000)
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == 0x7325


@pytest.mark.parametrize("name, pins", [
    ("SSP0", ("P1.20", "P1.23", "P1.24")),
    ("SSP1", ("P1.31", "P6", "P5")),
])
def test_ssp_alternate_pins_and_prescaler(rt, name, pins):
    m = rt.machine
    base = setup_bus(m, name)
    if name == "SSP0":
        m.write_word(m.PIN, 0)
        m.write_word(m.PIN + 4, 0)
        m.write_word(m.PIN + 12, (3 << 8) | (3 << 14) | (3 << 16))
    else:
        m.write_word(m.PIN, (2 << 16) | (2 << 18))
        m.write_word(m.PIN + 12, 2 << 30)
    m.board.wires = [[pin, "SPI." + signal] for pin, signal in zip(pins, ("CLK", "SO", "SI"))]
    m.board.wires.append(["G", "SPI.CS"])
    m.board.rebuild()
    assert m.buses.pins(name) == "Connected"
    m.write_word(base, 0x107)
    m.write_word(base + 16, 4)
    m.write_word(base + 4, 2)
    m.write_word(base + 8, 2)
    m.ticks += 255
    assert m.read_word(base + 12) & 16
    m.ticks += 1
    assert m.read_word(base + 12) == 7
    assert m.buses.command == [2]
