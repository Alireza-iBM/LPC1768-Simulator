/* SPDX-License-Identifier: MIT
 * Public entry point for the simulator's portable Cortex-M3 compilers.
 * Device declarations are independent of peripheral model availability.
 */
#ifndef LPC_LAB_LPC17XX_H
#define LPC_LAB_LPC17XX_H
#include <stddef.h>
#include "cmsis/LPC17xx.h"
#ifndef __irq
#define __irq
#endif
#ifndef __packed
#define __packed __attribute__((__packed__))
#endif
#ifndef __weak
#define __weak __attribute__((weak))
#endif
#endif
