#include "LPC17xx.h"

/* Exercise 1: the onboard LED1 and LED2 toggle every seven and five
 * Timer0 interrupts respectively, giving a frequency ratio of 5:7. */
#define LED1 (1UL << 18)
#define LED2 (1UL << 20)
static unsigned first, second;

void TIMER0_IRQHandler(void)
{
    LPC_TIM0->IR = 1;
    unsigned toggle = 0;
    if (++first == 7) {
        first = 0;
        toggle |= LED1;
    }
    if (++second == 5) {
        second = 0;
        toggle |= LED2;
    }
    if (toggle)
        LPC_GPIO1->FIOPIN ^= toggle;
}

int main(void)
{
    LPC_GPIO1->FIODIR |= LED1 | LED2;
    LPC_GPIO1->FIOCLR = LED1 | LED2;
    LPC_SC->PCONP |= 1U << 1;
    LPC_SC->PCLKSEL0 = (LPC_SC->PCLKSEL0 & ~(3U << 2)) | (1U << 2);
    LPC_TIM0->MR0 = SystemCoreClock / 10 - 1;
    LPC_TIM0->MCR = 3;
    LPC_TIM0->IR = 1;
    NVIC_EnableIRQ(TIMER0_IRQn);
    LPC_TIM0->TCR = 1;
    for (;;) {}
}
