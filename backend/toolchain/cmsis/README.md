# Cortex-M3 header provenance

* ARM CMSIS-Core 5.9.0 package, Core/Include (core_cm3.h, cmsis_compiler.h,
  cmsis_version.h, cmsis_gcc.h, mpu_armv7.h), Apache-2.0, see LICENSE.txt.
  https://github.com/ARM-software/CMSIS_5/tree/5.9.0/CMSIS/Core/Include
* ARM LPC17xx.h V1.09 from Mbed OS. See the distribution notice in the file.
  https://github.com/ARMmbed/mbed-os/blob/master/targets/TARGET_NXP/TARGET_LPC176X/device/LPC17xx.h
  Local changes include HardFault_IRQn, MEMMAP and __CM3_REV for the simulated CPUID.
* The portable toolchain uses the GNU-compatible CMSIS compiler interface.
  The Keil backend continues using the user's installed device pack.

## Layout checks

tests/test_cmsis.py compiles 526 base-address and field-offset assertions using
tests/fixtures/lpc1768_offsets.csv. Reference values were cross-checked against
Keil LPC1700_DFP 2.7.2 LPC176x5x.svd and supplemented for aliases and arrays.
Use UM10360 rev 4.1 table 217 for USBRxPLen (0x5000C220, not the SVD's
0x5000C0DC) and table 494 for INXCMP (0x400BC024). Layout checks do not
establish hardware behavior or access permissions.
