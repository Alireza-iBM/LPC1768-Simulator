#include "LPC17xx.h"
#include "lwip/etharp.h"
#include "ethernetif.h"

enum { RING_SIZE = 3, FRAME_SIZE = 1536 };
#define FRAME_LAST     (1UL << 30)
#define FRAME_ERROR    (1UL << 31)
#define ETH_PCENET     (1UL << 30)

struct descriptor {
    uint32_t packet;
    uint32_t control;
};

static struct descriptor rx[RING_SIZE], tx[RING_SIZE];
static volatile uint32_t rx_status[RING_SIZE][2] __attribute__((aligned(8)));
static volatile uint32_t tx_status[RING_SIZE];
static uint8_t rx_buffer[RING_SIZE][FRAME_SIZE] __attribute__((aligned(4)));
static uint8_t tx_buffer[RING_SIZE][FRAME_SIZE] __attribute__((aligned(4)));

static err_t send_frame(struct netif *network, struct pbuf *packet)
{
    (void)network;
    uint32_t index = LPC_EMAC->TxProduceIndex;
    uint32_t next = (index + 1) % RING_SIZE;

    if (next == LPC_EMAC->TxConsumeIndex)
        return ERR_MEM;
    if (packet->tot_len > FRAME_SIZE)
        return ERR_BUF;

    u16_t size = pbuf_copy_partial(packet, tx_buffer[index], packet->tot_len, 0);
    tx[index].control = (size - 1) | FRAME_LAST;
    __DMB();
    LPC_EMAC->TxProduceIndex = next;
    return ERR_OK;
}

void ethernetif_input(struct netif *network)
{
    uint32_t index = LPC_EMAC->RxConsumeIndex;
    if (index == LPC_EMAC->RxProduceIndex)
        return;

    uint32_t status = rx_status[index][0];
    unsigned size = (status & 0x7FF) + 1;
    struct pbuf *packet = NULL;
    if ((status & (FRAME_LAST | FRAME_ERROR)) == FRAME_LAST && size >= 18 && size <= FRAME_SIZE) {
        size -= 4; /* The DMA buffer includes the Ethernet FCS. */
        packet = pbuf_alloc(PBUF_RAW, size, PBUF_POOL);
        if (packet && pbuf_take(packet, rx_buffer[index], size) != ERR_OK) {
            pbuf_free(packet);
            packet = NULL;
        }
    }
    LPC_EMAC->RxConsumeIndex = (index + 1) % RING_SIZE;
    if (packet && network->input(packet, network) != ERR_OK)
        pbuf_free(packet);
}

err_t ethernetif_init(struct netif *network)
{
    static const uint8_t address[6] = {2, 0, 0, 0, 0, 0x68};
    LPC_SC->PCONP |= ETH_PCENET;
    LPC_PINCON->PINSEL2 = (LPC_PINCON->PINSEL2 & ~0xF03FC30F) | 0x50150105;
    LPC_PINCON->PINSEL3 = (LPC_PINCON->PINSEL3 & ~0xF) | 0x5;
    LPC_EMAC->MAC1 = 0xCF00;
    LPC_EMAC->Command = 0x38;
    LPC_EMAC->MAC1 = 0;
    LPC_EMAC->MAC2 = 0x31; /* Full duplex, append FCS and pad short frames. */
    LPC_EMAC->MAXF = FRAME_SIZE;
    LPC_EMAC->SUPP = 1U << 8;
    LPC_EMAC->Command = 0x600; /* RMII and full duplex. */

    LPC_EMAC->MADR = (1U << 8) | 1; /* Virtual PHY address, basic status. */
    LPC_EMAC->MCMD = 1;
    while (LPC_EMAC->MIND & 1) {}
    uint32_t phy_status = LPC_EMAC->MRDD;
    LPC_EMAC->MCMD = 0;
    if (!(phy_status & 4))
        return ERR_IF;

    for (unsigned i = 0; i < RING_SIZE; ++i) {
        rx[i].packet = (uint32_t)rx_buffer[i];
        rx[i].control = FRAME_SIZE - 1;
        tx[i].packet = (uint32_t)tx_buffer[i];
    }
    LPC_EMAC->RxDescriptor = (uint32_t)rx;
    LPC_EMAC->RxStatus = (uint32_t)rx_status;
    LPC_EMAC->RxDescriptorNumber = RING_SIZE - 1;
    LPC_EMAC->RxConsumeIndex = 0;
    LPC_EMAC->TxDescriptor = (uint32_t)tx;
    LPC_EMAC->TxStatus = (uint32_t)tx_status;
    LPC_EMAC->TxDescriptorNumber = RING_SIZE - 1;
    LPC_EMAC->TxProduceIndex = 0;
    LPC_EMAC->SA0 = (address[0] << 8) | address[1];
    LPC_EMAC->SA1 = (address[2] << 8) | address[3];
    LPC_EMAC->SA2 = (address[4] << 8) | address[5];
    LPC_EMAC->RxFilterCtrl = (1U << 5) | (1U << 1);
    LPC_EMAC->Command |= 3;
    LPC_EMAC->MAC1 = 1;

    network->name[0] = 'e';
    network->name[1] = 'n';
    network->hwaddr_len = sizeof(address);
    for (unsigned i = 0; i < sizeof(address); ++i)
        network->hwaddr[i] = address[i];
    network->mtu = 1500;
    network->flags = NETIF_FLAG_BROADCAST | NETIF_FLAG_ETHARP | NETIF_FLAG_ETHERNET;
    network->output = etharp_output;
    network->linkoutput = send_frame;
    return ERR_OK;
}
