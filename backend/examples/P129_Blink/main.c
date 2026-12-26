#include "LPC17xx.h"
int main(void){
 LPC_SC->PCONP |= 1 << 1;
 LPC_SC->PCLKSEL0 |= 1 << 2;
 LPC_TIM0->MR0 = 1 << 23;
 LPC_TIM0->MCR |= 1 << 0;
 LPC_TIM0->MCR |= 1 << 1;
 LPC_TIM0->TCR |= 1 << 1;
 LPC_TIM0->TCR &= ~(1 << 1);
 NVIC_EnableIRQ(TIMER0_IRQn);
 LPC_TIM0->TCR |= 1 << 0;
 LPC_SC->PCONP |= 1 << 15;
 LPC_GPIO1->FIODIR |= 1 << 29;
 while(1){}
 return 0;
}
void TIMER0_IRQHandler(void){
 if ((LPC_TIM0->IR & 0x01)==0x01){
 LPC_TIM0->IR |= 1 << 0;
 LPC_GPIO1->FIOPIN ^= 1 << 29;
 }
}
