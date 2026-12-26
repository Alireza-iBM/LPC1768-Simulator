#include "LPC17xx.h"
#define I2C0_ENABLE (1UL << 6)
#define I2C0_START (1UL << 5)
#define I2C0_STOP (1UL << 4)
#define I2C0_SI (1UL << 3)
#define I2C0_ACK (1UL << 2)
void I2C0_Init(void)
{
    LPC_SC->PCONP |= (1UL << 7);
    LPC_SC->PCLKSEL0 &= ~(3UL << 14);
    LPC_PINCON->PINSEL1 &= ~((3UL << 22) | (3UL << 24));
    LPC_PINCON->PINSEL1 |= ((1UL << 22) | (1UL << 24));
    LPC_I2C0->I2SCLH = 125;
    LPC_I2C0->I2SCLL = 125;
    LPC_I2C0->I2CONCLR = I2C0_START |
    I2C0_SI |
    I2C0_ACK;
    LPC_I2C0->I2CONSET = I2C0_ENABLE;
}

static int I2C0_WaitForSI(void)
{
    uint32_t timeout = 1000000;
    while ((LPC_I2C0->I2CONSET & I2C0_SI) == 0)
    {
        if (--timeout == 0)
        {
            return 0;
        }

    }

    return 1;
}

static int I2C0_Start(void)
{
    uint32_t status;
    LPC_I2C0->I2CONSET = I2C0_START;
    LPC_I2C0->I2CONCLR = I2C0_SI;
    if (!I2C0_WaitForSI())
    {
        return 0;
    }

    status = LPC_I2C0->I2STAT;
    if ((status != 0x08) && (status != 0x10))
    {
        return 0;
    }

    LPC_I2C0->I2CONCLR = I2C0_START;
    return 1;
}

static void I2C0_Stop(void)
{
    LPC_I2C0->I2CONSET = I2C0_STOP;
    LPC_I2C0->I2CONCLR = I2C0_SI;
}

static int I2C0_SendByte(uint8_t data, uint8_t expectedStatus)
{
    LPC_I2C0->I2DAT = data;
    LPC_I2C0->I2CONCLR = I2C0_SI;
    if (!I2C0_WaitForSI())
    {
        return 0;
    }

    if (LPC_I2C0->I2STAT != expectedStatus)
    {
        return 0;
    }

    return 1;
}

int I2C0_WriteRegister(uint8_t slaveAddress,
uint8_t registerAddress,
uint8_t value)
{
    if (!I2C0_Start())
    {
        I2C0_Stop();
        return 0;
    }

    if (!I2C0_SendByte((slaveAddress << 1), 0x18))
    {
        I2C0_Stop();
        return 0;
    }

    if (!I2C0_SendByte(registerAddress, 0x28))
    {
        I2C0_Stop();
        return 0;
    }

    if (!I2C0_SendByte(value, 0x28))
    {
        I2C0_Stop();
        return 0;
    }

    I2C0_Stop();
    return 1;
}

int main(void)
{
    volatile int result;
    SystemCoreClockUpdate();
    I2C0_Init();
    result = I2C0_WriteRegister(0x50, 0x10, 0x5A);
    while (1)
    {
        if (result)
        {
        }

        else
        {
        }

    }

}
