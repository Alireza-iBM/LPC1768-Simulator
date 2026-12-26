#ifndef LPC1768_LWIP_OPTS_H
#define LPC1768_LWIP_OPTS_H

#define NO_SYS                  1
#define LWIP_IPV4               1
#define LWIP_IPV6               0
#define LWIP_ARP                1
#define LWIP_ICMP               1
#define LWIP_TCP                0
#define LWIP_UDP                0
#define LWIP_RAW                0
#define LWIP_SOCKET             0
#define LWIP_NETCONN            0
#define SYS_LIGHTWEIGHT_PROT    0
#define LWIP_STATS              0
#define IP_REASSEMBLY           0
#define IP_FRAG                 0
#define MEM_ALIGNMENT           4
#define MEM_SIZE                4096
#define PBUF_POOL_SIZE          4

#endif
