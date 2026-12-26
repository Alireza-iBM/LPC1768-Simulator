#pragma once
/* Request a simulated UART1 ESP8266 when this translation unit is linked. */
__asm__(".weak __lpc_sim_esp8266\n.set __lpc_sim_esp8266, 1");
