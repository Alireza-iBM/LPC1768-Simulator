#include "LPC17xx.h"
#define SPI_CS_PIN (1UL << 16)
void SPI0_SelectSlave(void)
{
    LPC_GPIO0->FIOCLR = SPI_CS_PIN;
}

void SPI0_DeselectSlave(void)
{
    LPC_GPIO0->FIOSET = SPI_CS_PIN;
}

void SPI0_Init(void)
{
    LPC_SC->PCONP |= (1UL << 8);
    LPC_SC->PCLKSEL0 &= ~(3UL << 16);
    LPC_PINCON->PINSEL0 &= ~((3UL << 30));
    LPC_PINCON->PINSEL0 |= ((3UL << 30));
    LPC_PINCON->PINSEL1 &= ~((3UL << 2) |
    (3UL << 4));
    LPC_PINCON->PINSEL1 |= ((3UL << 2) |
    (3UL << 4));
    LPC_PINCON->PINSEL1 &= ~(3UL << 0);
    LPC_GPIO0->FIODIR |= SPI_CS_PIN;
    SPI0_DeselectSlave();
    LPC_SPI->SPCR = (1UL << 5);
    LPC_SPI->SPCCR = 10;
}

uint8_t SPI0_Transfer(uint8_t data)
{
    volatile uint32_t dummy;
    dummy = LPC_SPI->SPSR;
    dummy = LPC_SPI->SPDR;
    (void)dummy;
    LPC_SPI->SPDR = data;
    while ((LPC_SPI->SPSR & (1UL << 7)) == 0)
    {
    }

    return (uint8_t)LPC_SPI->SPDR;
}

void SPI0_WriteRegister(uint8_t registerAddress, uint8_t value)
{
    SPI0_SelectSlave();
    SPI0_Transfer(registerAddress);
    SPI0_Transfer(value);
    SPI0_DeselectSlave();
}

uint8_t SPI0_ReadRegister(uint8_t registerAddress)
{ uint8_t result;
SPI0_SelectSlave();
SPI0_Transfer(registerAddress | 0x80);
result = SPI0_Transfer(0xFF);
SPI0_DeselectSlave();
return result;
}

int main(void)
{
    volatile uint8_t receivedData;
    SystemCoreClockUpdate();
    SPI0_Init();
    SPI0_WriteRegister(0x10, 0x5A);
    receivedData = SPI0_ReadRegister(0x10);
    while (1)
    {
    }

}
