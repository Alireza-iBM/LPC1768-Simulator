#include "LPC17xx.h"

#define LED (1UL << 18)

void EINT0_IRQHandler(void)
{
    LPC_SC->EXTINT = 1;
    LPC_GPIO1->FIOSET = LED;
    LPC_TIM0->TCR = 2;
    LPC_TIM0->IR = 1;
    LPC_TIM0->TCR = 1;
}

void TIMER0_IRQHandler(void)
{
    LPC_TIM0->IR = 1;
    LPC_GPIO1->FIOCLR = LED;
}

int main(void)
{
    LPC_GPIO1->FIODIR |= LED;
    LPC_GPIO1->FIOCLR = LED;
    LPC_SC->PCONP |= 1U << 1;
    LPC_SC->PCLKSEL0 = (LPC_SC->PCLKSEL0 & ~(3U << 2)) | (1U << 2);
    LPC_TIM0->PR = SystemCoreClock / 1000 - 1;
    LPC_TIM0->MR0 = 5700;
    LPC_TIM0->MCR = 5; /* Interrupt and stop on match. */
    LPC_PINCON->PINSEL4 = (LPC_PINCON->PINSEL4 & ~(3U << 20)) | (1U << 20);
    LPC_SC->EXTMODE |= 1;
    LPC_SC->EXTPOLAR &= ~1U;
    LPC_SC->EXTINT = 1;
    NVIC_EnableIRQ(EINT0_IRQn);
    NVIC_EnableIRQ(TIMER0_IRQn);
    for (;;) {}
}
