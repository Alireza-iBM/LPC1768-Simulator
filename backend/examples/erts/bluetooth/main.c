#include "LPC17xx.h"
void UART3_Init(void)
{
    LPC_SC->PCONP |= (1 << 25);
    LPC_SC->PCLKSEL1 &= ~(3 << 18);
    LPC_PINCON->PINSEL0 &= ~(0x0F);
    LPC_PINCON->PINSEL0 |= 0x0A;
    LPC_UART3->LCR = 0x83;
    LPC_UART3->DLL = 81;
    LPC_UART3->DLM = 1;
    LPC_UART3->FDR = 0xB6;
    LPC_UART3->LCR = 0x03;
    LPC_UART3->FCR = 0x07;
}

void UART3_Send(char data)
{
    while (!(LPC_UART3->LSR & 0x20));
    LPC_UART3->THR = data;
}

char UART3_Receive(void)
{
    while (!(LPC_UART3->LSR & 0x01));
    return LPC_UART3->RBR;
}

int main(void)
{
    char received_data;
    UART3_Init();
    while (1)
    {
        if (LPC_UART3->LSR & 0x01)
        {
            received_data = UART3_Receive();
            if (received_data >= 32 && received_data <= 126)
            {
                UART3_Send(received_data);
            }

        }

    }

}
