"""ADC triggers and DAC behavior through LPC1768 MMIO and virtual wires."""
from pathlib import Path

import pytest

from simulator.compiler import Compiler
from simulator.engine import Machine

ADC, DAC = 0x40034000, 0x4008C000
DONE, PDN, BURST = 1 << 31, 1 << 21, 1 << 16


class Clock:
    ns = 0

    def __call__(self):
        return self.ns


@pytest.fixture
def bench():
    clock = Clock()
    m = Machine(Path("examples/idle.hex").read_text(), board_model="om11043",
                realtime=True, clock_ns=clock)
    m.write_word(m.SC + 0xC4, m.read_word(m.SC + 0xC4) | (1 << 12))
    m.resume_clock()
    return m, clock


def mux(m, port, pin, func):
    address = m.PIN + 8 * port + (4 if pin >= 16 else 0)
    shift = 2 * (pin % 16)
    m.write_word(address, func << shift, 3 << shift)


def patch(m, a, b):
    m.board.patch({"op": "add", "a": a, "b": b})
    m.observe()


@pytest.mark.parametrize("channel,port,pin,func", [
    (0, 0, 23, 1), (1, 0, 24, 1), (2, 0, 25, 1), (3, 0, 26, 1),
    (4, 1, 30, 3), (5, 1, 31, 3), (6, 0, 3, 2), (7, 0, 2, 2),
])
def test_all_adc_channels_sample_virtual_voltage(bench, channel, port, pin, func):
    m, clock = bench
    m.board.patch({"op": "place", "part": "POT", "position": [20, 20]})
    patch(m, "POT.OUT", f"P{port}.{pin}")
    mux(m, port, pin, func)
    m.write_word(ADC, (1 << channel) | PDN | (1 << 24))
    clock.ns += 65_000
    assert m.read_word(ADC + 0x10 + 4 * channel) == DONE | (2048 << 4)


@pytest.mark.parametrize("burst,time_ns", [(False, 65_000), (True, 64_000)])
def test_adc_exact_conversion_clock_counts(bench, burst, time_ns):
    m, clock = bench
    m.write_word(ADC, 1 | PDN | (BURST if burst else 1 << 24))
    clock.ns = time_ns - 1
    assert not m.read_word(ADC + 4) & DONE
    clock.ns += 1
    assert m.read_word(ADC + 4) & DONE


def test_adc_overclock_has_bounded_simulation_time(bench):
    m, clock = bench
    # 4 MHz IRC times 10: 40 MHz core with PCLK_ADC=CCLK and CLKDIV=0.
    m.write_word(m.SC + 0x84, 4)
    m.write_word(m.SC + 0x80, 3)
    m.write_word(m.SC + 0x8C, 0xAA)
    m.write_word(m.SC + 0x8C, 0x55)
    m.write_word(m.SC + 0x1A8, 1 << 24)
    assert m.core_clock_hz() == 40_000_000
    m.write_word(ADC, 1 | PDN | (1 << 24))
    clock.ns = 4999
    assert not m.read_word(ADC + 4) & DONE
    clock.ns += 1
    assert m.read_word(ADC + 4) & DONE
    assert not (m.read_word(ADC) & 0xFF00)  # CLKDIV not rewritten


@pytest.mark.parametrize("source,pad,falling", [(2, (2, 10), False), (3, (1, 27), True)])
def test_adc_pin_trigger_polarity(bench, source, pad, falling):
    m, clock = bench
    if falling:
        m.board.patch({"op": "switch", "id": "S1"})
    patch(m, "S1", f"P{pad[0]}.{pad[1]}")
    value = 1 | PDN | (source << 24) | (int(falling) << 27)
    m.write_word(ADC, value)
    clock.ns += 100_000
    assert not m.read_word(ADC + 4) & DONE
    mux(m, *pad, 1 if source == 2 else 3)
    for n in range(3):  # qualifying edge, reverse edge, qualifying while busy
        m.board.patch({"op": "switch", "id": "S1"})
        m.observe()
        if n < 2:
            clock.ns += 10_000
    clock.ns = 164_999
    assert not m.read_word(ADC + 4) & DONE
    clock.ns += 1
    assert m.read_word(ADC + 4) & DONE
    clock.ns += 100_000
    assert not m.read_word(ADC + 4) & DONE  # no queued trigger while busy


@pytest.mark.parametrize("source,base,channel", [
    (4, 0x40004000, 1), (5, 0x40004000, 3),
    (6, 0x40008000, 0), (7, 0x40008000, 1),
])
def test_adc_internal_mat_trigger_without_routing_output(bench, source, base, channel):
    m, clock = bench
    m.write_word(base + 0x18 + channel * 4, 3)
    m.write_word(base + 0x3C, 3 << (4 + 2 * channel))
    m.write_word(base + 4, 1)
    m.write_word(ADC, 1 | PDN | (source << 24))
    clock.ns = 4000
    assert not m.read_word(ADC + 4) & DONE
    clock.ns += 64_999
    assert not m.read_word(ADC + 4) & DONE
    clock.ns += 1
    assert m.read_word(ADC + 4) & DONE


def test_dac_pad_mux_value_bias_and_virtual_meter(bench):
    m, clock = bench
    m.write_word(DAC, 1023 << 6)
    assert m.read_word(DAC) == 0
    m.board.patch({"op": "place", "part": "DMM", "position": [20, 20]})
    patch(m, "P18", "DMM.V")
    patch(m, "G", "DMM.COM")
    mux(m, 0, 26, 2)
    m.write_word(DAC, 0xFFFFFFFF)
    assert m.read_word(DAC) == 0x1FFC0
    clock.ns = 2499
    assert m.read_word(DAC) and m.dac.voltage() == 0
    clock.ns += 1
    assert m.read_word(DAC) and m.dac.voltage() == pytest.approx(3.3 * 1023 / 1024)
    assert m.snapshot()["lab"]["tools"]["voltage"] == pytest.approx(3.3 * 1023 / 1024)
    mux(m, 0, 26, 0)
    assert m.snapshot()["lab"]["tools"]["voltage"] is None


def test_dac_counter_double_buffer_and_dma_flag(bench):
    m, clock = bench
    mux(m, 0, 26, 2)
    m.write_word(DAC + 8, 10)
    m.write_word(DAC + 4, 14)
    m.write_word(DAC, 512 << 6)
    assert m.read_word(DAC) == 0
    clock.ns = 9999
    assert m.read_word(DAC) == 0
    assert not m.dac.dma_request
    clock.ns = 10_000
    assert m.read_word(DAC) == 512 << 6
    assert m.read_word(DAC + 4) == 15
    assert m.dac.dma_request
    clock.ns = 11_000
    m.read_word(DAC)
    assert m.dac.voltage() == 1.65
    m.write_word(DAC, 256 << 6)
    assert not m.dac.dma_request
    assert m.read_word(DAC) == 512 << 6
    clock.ns = 20_000
    assert m.read_word(DAC) == 256 << 6
    m.write_word(DAC + 4, 6)
    assert m.read_word(DAC + 4) == 7
    assert not m.dac.dma_request


def test_compiled_dac_adc_loopback_on_virtual_board():
    source = """
    #include <LPC17xx.h>
    #define LOG (*(volatile unsigned *)0x10007000)
    int main(void) {
        LPC_SC->PCONP |= 1u << 12;
        LPC_PINCON->PINSEL1 = 2u << 20 | 1u << 14;
        LPC_DAC->DACR = 512u << 6;
        for (volatile int n=0; n<50; n++) {}
        LPC_ADC->ADCR = 1u | (1u << 8) | (1u << 21) | (1u << 24);
        while (!(LPC_ADC->ADSTAT & 1)) {}
        LOG = LPC_ADC->ADDR0;
        while (1) {}
    }
    """
    m = Machine(Compiler().compile(source).hex, board_model="om11043")
    patch(m, "P18", "P15")
    for _ in range(4):
        m.run(5000)
    assert int.from_bytes(m.uc.mem_read(0x10007000, 4), "little") == DONE | (2048 << 4)


def test_conversion_completes_when_mat_edge_and_adc_fit_in_same_clock_slice(bench):
    m, clock = bench
    base = 0x40004000
    m.write_word(base + 0x1C, 3)
    m.write_word(base + 0x3C, 3 << 6)
    m.write_word(base + 4, 1)
    m.write_word(ADC, 1 | PDN | (4 << 24))
    clock.ns = 69_000  # fourth PCLK produces the edge, 65 ADC clocks complete it
    assert m.read_word(ADC + 4) & DONE
