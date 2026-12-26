/* SPDX-License-Identifier: MIT */
#include "LPC17xx.h"
uint32_t SystemCoreClock = 100000000u;

static void feed_pll0(void) {
  LPC_SC->PLL0FEED = 0xAA;
  LPC_SC->PLL0FEED = 0x55;
}

/* UM10360 section 4.5.13. 12 MHz main oscillator, FCCO 400 MHz. */
void SystemInit(void) {
  if (LPC_SC->PLL0STAT & (1u << 25)) {
    LPC_SC->PLL0CON = 1;
    feed_pll0();
  }
  LPC_SC->PLL0CON = 0;
  feed_pll0();
  LPC_SC->SCS = 0x20;
  while (!(LPC_SC->SCS & 0x40)) {}
  LPC_SC->CLKSRCSEL = 1;
  LPC_SC->PLL0CFG = 0x00050063;
  feed_pll0();
  LPC_SC->PLL0CON = 1;
  feed_pll0();
  LPC_SC->CCLKCFG = 3;
  LPC_SC->FLASHCFG = (LPC_SC->FLASHCFG & ~0xF000u) | 0x4000u;
  while (!(LPC_SC->PLL0STAT & (1u << 26))) {}
  LPC_SC->PLL0CON = 3;
  feed_pll0();
  LPC_SC->PCLKSEL0 = 0;
  LPC_SC->PCLKSEL1 = 0;
  SystemCoreClockUpdate();
}
void SystemCoreClockUpdate(void) {
  unsigned source = LPC_SC->CLKSRCSEL & 3u;
  uint32_t hz = source == 1 ? 12000000u : source == 2 ? 32768u : 4000000u;
  uint32_t divisor = (LPC_SC->CCLKCFG & 255u) + 1u;
  uint32_t cfg = LPC_SC->PLL0STAT;
  if (((cfg >> 24) & 3u) == 3u) {
    uint64_t numerator = (uint64_t)hz * 2u * ((cfg & 32767u) + 1u);
    SystemCoreClock = (uint32_t)(numerator / ((((cfg >> 16) & 255u) + 1u) * divisor));
    return;
  }
  SystemCoreClock = hz / divisor;
}
