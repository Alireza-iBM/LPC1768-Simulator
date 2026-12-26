/* SPDX-License-Identifier: MIT */
#ifndef LPC_LAB_SYSTEM_H
#define LPC_LAB_SYSTEM_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
extern uint32_t SystemCoreClock;
void SystemInit(void);
void SystemCoreClockUpdate(void);
#ifdef __cplusplus
}
#endif
#endif
