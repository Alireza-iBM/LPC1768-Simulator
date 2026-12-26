#include "LPC17xx.h"
typedef struct
{
    uint32_t id;
    uint8_t length;
    uint8_t data[8];
} CAN_Message;
void CAN1_Init(void)
{
    LPC_SC->PCONP |= (1UL << 13);
    LPC_SC->PCONP |= (1UL << 15);
    LPC_SC->PCLKSEL0 &= ~(3UL << 26);
    LPC_PINCON->PINSEL0 = (LPC_PINCON->PINSEL0 & ~0xFU) | 0x5U;
    LPC_CAN1->MOD = 1;
    LPC_CAN1->BTR = (4UL << 0) |
    (0UL << 14) |
    (6UL << 16) |
    (1UL << 20);
    LPC_CAN1->IER = 0;
    LPC_CANAF->AFMR = 2UL;
    LPC_CAN1->MOD = 0;
}

int CAN1_Send(uint32_t id,
const uint8_t *data,
uint8_t length)
{
    uint32_t wordA = 0;
    uint32_t wordB = 0;
    uint32_t timeout = 1000000;
    uint8_t i;
    if (length > 8)
    {
        return 0;
    }

    while ((LPC_CAN1->SR & (1UL << 2)) == 0)
    {
        if (--timeout == 0)
        {
            return 0;
        }

    }

    for (i = 0; (i < length) && (i < 4); i++)
    {
        wordA |= ((uint32_t)data[i]) << (8 * i);
    }

    for (i = 4; i < length; i++)
    {
        wordB |= ((uint32_t)data[i]) << (8 * (i - 4));
    }

    LPC_CAN1->TFI1 = ((uint32_t)length << 16);
    LPC_CAN1->TID1 = id & 0x7FF;
    LPC_CAN1->TDA1 = wordA;
    LPC_CAN1->TDB1 = wordB;
    LPC_CAN1->CMR = (1UL << 0) | (1UL << 5);
    return 1;
}

int CAN1_Receive(CAN_Message *message)
{
    uint32_t frameStatus;
    uint32_t dataA;
    uint32_t dataB;
    uint8_t i;
    if ((LPC_CAN1->GSR & 1UL) == 0)
    {
        return 0;
    }

    frameStatus = LPC_CAN1->RFS;
    dataA = LPC_CAN1->RDA;
    dataB = LPC_CAN1->RDB;
    message->length = (frameStatus >> 16) & 0x0F;
    if (message->length > 8)
    {
        message->length = 8;
    }

    message->id = LPC_CAN1->RID;
    if ((frameStatus & (1UL << 31)) == 0)
    {
        message->id &= 0x7FF;
    }

    else
    {
        message->id &= 0x1FFFFFFF;
    }

    for (i = 0; (i < message->length) && (i < 4); i++)
    {
        message->data[i] = (dataA >> (8 * i)) & 0xFF;
    }

    for (i = 4; i < message->length; i++)
    {
        message->data[i] =
        (dataB >> (8 * (i - 4))) & 0xFF;
    }

    LPC_CAN1->CMR = (1UL << 2);
    return 1;
}

volatile CAN_Message last_received;

int main(void)
{
    uint8_t transmitData[8] =
    {
        0x11, 0x22, 0x33, 0x44,
        0x55, 0x66, 0x77, 0x88
    };
    CAN_Message receivedMessage;
    SystemCoreClockUpdate();
    CAN1_Init();
    CAN1_Send(0x123, transmitData, 8);
    while (1)
    {
        if (CAN1_Receive(&receivedMessage))
        {
            last_received = receivedMessage;
        }

    }

}
