#include "LPC17xx.h"
#define UART0_PCLK 25000000UL
#define UART0_BAUD 9600UL
void UART0_Init(void)
{
    uint32_t divisor;
    LPC_SC->PCONP |= (1UL << 3);
    LPC_SC->PCLKSEL0 &= ~(3UL << 6);
    LPC_PINCON->PINSEL0 &= ~((3UL << 4) | (3UL << 6));
    LPC_PINCON->PINSEL0 |= ((1UL << 4) | (1UL << 6));
    LPC_UART0->LCR = (3UL << 0) | (1UL << 7);
    divisor = UART0_PCLK / (16UL * UART0_BAUD);
    LPC_UART0->DLL = divisor & 0xFF;
    LPC_UART0->DLM = (divisor >> 8) & 0xFF;
    LPC_UART0->FDR = (1UL << 4);
    LPC_UART0->LCR = 3UL;
    LPC_UART0->FCR = (1UL << 0) |
    (1UL << 1) |
    (1UL << 2);
}

void UART0_SendChar(char data)
{
    while ((LPC_UART0->LSR & (1UL << 5)) == 0)
    {
    }

    LPC_UART0->THR = data;
}

char UART0_ReceiveChar(void)
{
    while ((LPC_UART0->LSR & (1UL << 0)) == 0)
    {
    }

    return (char)LPC_UART0->RBR;
}

void UART0_SendString(const char *text)
{
    while (*text != '\0')
    {
        UART0_SendChar(*text++);
    }

}

int main(void)
{
    char received;
    SystemCoreClockUpdate();
    UART0_Init();
    UART0_SendString("LPC1768 UART0 is ready.\r\n");
    UART0_SendString("Enter a character: ");
    while (1)
    {
        received = UART0_ReceiveChar();
        UART0_SendChar(received);
    }

}
