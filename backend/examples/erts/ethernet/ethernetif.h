#ifndef LPC1768_ETHERNETIF_H
#define LPC1768_ETHERNETIF_H

#include "lwip/netif.h"

err_t ethernetif_init(struct netif *network);
void ethernetif_input(struct netif *network);

#endif
