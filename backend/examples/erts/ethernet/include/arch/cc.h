#ifndef LPC1768_LWIP_CC_H
#define LPC1768_LWIP_CC_H

#define LWIP_PLATFORM_DIAG(message) do {} while (0)
#define LWIP_PLATFORM_ASSERT(message) do { __builtin_trap(); } while (0)

#endif
