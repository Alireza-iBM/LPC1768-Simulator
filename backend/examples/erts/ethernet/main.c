#include "LPC17xx.h"
#include "lwip/init.h"
#include "lwip/netif.h"
#include "lwip/timeouts.h"
#include "netif/ethernet.h"
#include "ethernetif.h"

static struct netif network;
static volatile uint32_t milliseconds;

void SysTick_Handler(void)
{
    ++milliseconds;
}

u32_t sys_now(void)
{
    return milliseconds;
}

int main(void)
{
    ip4_addr_t ip, mask, gateway;
    SysTick_Config(SystemCoreClock / 1000);
    IP4_ADDR(&ip, 192, 168, 1, 100);
    IP4_ADDR(&mask, 255, 255, 255, 0);
    IP4_ADDR(&gateway, 192, 168, 1, 1);

    lwip_init();
    if (!netif_add(&network, &ip, &mask, &gateway, NULL, ethernetif_init, ethernet_input))
        for (;;) {}
    netif_set_default(&network);
    netif_set_link_up(&network);
    netif_set_up(&network);
    for (;;) {
        ethernetif_input(&network);
        sys_check_timeouts();
    }
}
