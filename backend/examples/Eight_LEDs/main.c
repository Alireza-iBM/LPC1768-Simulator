#include "LPC17xx.h"

// LED 1 through LED 8 are active high on P2.0 through P2.7.
static void set_led(unsigned index, unsigned on) {
    unsigned mask = 1u << index;
    if (on) LPC_GPIO2->FIOSET = mask;
    else LPC_GPIO2->FIOCLR = mask;
}

void TIMER0_IRQHandler(void) {
    static unsigned current = 0;
    LPC_TIM0->IR = 1;
    set_led(current, 0);
    current = (current + 1) % 8;
    set_led(current, 1);
}

int main(void) {
    LPC_SC->PCONP |= (1u << 15) | (1u << 1);
    LPC_GPIO2->FIODIR |= 0xFFu;
    LPC_GPIO2->FIOCLR = 0xFFu;
    set_led(0, 1);
    LPC_SC->PCLKSEL0 = (LPC_SC->PCLKSEL0 & ~(3u << 2)) | (1u << 2);
    LPC_TIM0->TCR = 2;
    LPC_TIM0->MR0 = 24000000u;
    LPC_TIM0->MCR = 3;
    NVIC_EnableIRQ(TIMER0_IRQn);
    LPC_TIM0->TCR = 1;
    while (1) {}
}
