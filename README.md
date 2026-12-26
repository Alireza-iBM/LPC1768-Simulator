<div align="center">

# LPC1768 Simulator

**Write C. Wire the board. Watch the firmware run.**

[English](README.md) · [فارسی](README.fa.md) · [Windows setup](#run-on-windows) · [Exercises](#nine-firmware-exercises) · [Tests](#verification)

[![CI](https://github.com/Alireza-iBM/LPC1768-Simulator/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Alireza-iBM/LPC1768-Simulator/actions/workflows/ci.yml)
![Board](https://img.shields.io/badge/mbed-LPC1768-1266A4)
![Core](https://img.shields.io/badge/ARM-Cortex--M3-53488A)
![Labs](https://img.shields.io/badge/firmware_labs-9-147D69)

<img src="docs/screenshots/led_ratio.png" alt="The LED ratio exercise with LED1 high, LED2 low and the two virtual GPIO jumpers" width="100%">

</div>

LPC1768 Simulator is a desktop lab for the **mbed NXP LPC1768 (OM11043)**. Compile a C project, run its Cortex-M3 instructions and trace a signal from a GPIO register to an LED. The same workspace lets you inspect memory, send serial data and follow bus transactions.

<p dir="rtl"><a href="README.fa.md">راهنمای فارسی</a> شامل نصب برنامه، اجرای هر ۹ تمرین و توضیح تفاوت پایه‌های برد و میکروکنترلر است.</p>

## Try the two LEDs

1. Open **Simulator**. In the firmware menu, select **LED frequency ratio 5:7**.
2. Choose **Load exercise circuit and run**. Open **Hardware → Board**.
3. Watch LED1 change every 700 ms and LED2 every 500 ms. In 3.5 seconds they change state five and seven times respectively.
4. Disconnect the LED1 jumper. The blue indicator still follows the MCU output while the external lamp loses its signal. Reconnect it to compare the two again.

Use **Cancel exercise** in Simulator to return to the previous session. To change the timing, open [the timer interrupt handler](backend/examples/erts/led_ratio/main.c) and look for the counters that reach 7 and 5.

> **Reading the board** · DIP 9 is wired to `P0.0`. The MCU signal `P1.9` goes to the Ethernet interface. The purple **Virtual GPIO** strip exposes signals that the board does not bring out to its headers, including the onboard LED signals `P1.18` and `P1.20`. These connections are simulation aids. See the [board mapping](app/assets/hardware/mbed_lpc1768/board_mapping.json).

## Run on Windows

Install **Git**, **Python 3.12 x64**, **Flutter with Dart 3.13.5 or a compatible 3.x release**, and the **Desktop development with C++** workload in Visual Studio. Check the Windows toolchain with `flutter doctor`. Run the following in PowerShell.

```powershell
git clone https://github.com/Alireza-iBM/LPC1768-Simulator.git
cd LPC1768-Simulator
py -3.12 -m venv backend\.venv
.\backend\.venv\Scripts\python.exe -m pip install -r backend\requirements.txt
cd app
flutter pub get
flutter build windows --release
cd ..
.\Launch-LPC1768.cmd
```

On subsequent launches, just open **Launch-LPC1768.cmd**. The launcher selects the local Python environment. Flutter starts the simulation service on loopback. The Python dependencies include the Zig compiler used by the examples.

<details>
<summary><strong>Run from source on Linux</strong></summary>

With Flutter desktop for Linux, Python 3.12 and venv support installed, run these commands from the repository root.

```bash
python3.12 -m venv backend/.venv
backend/.venv/bin/python -m pip install -r backend/requirements.txt
export LPC_PYTHON="$PWD/backend/.venv/bin/python"
cd app
flutter pub get
flutter run -d linux
```

</details>

## Nine firmware exercises

Each exercise has its own [C sources](backend/examples/erts). Select the exercise in **Simulator**, then use the indicated tab in **Hardware**.

| Exercise | Tab | What to check |
|---|---|---|
| [LED ratio](backend/examples/erts/led_ratio) | Board | Compare the blue onboard indicators with the amber external lamps. |
| [Button and timer](backend/examples/erts/button_led) | Board | Switch S1 from 1 to 0. LED1 turns off after 5.7 seconds. Return S1 to 1 before repeating. |
| [UART0](backend/examples/erts/uart0) | Serial | Send `OK7` on UART0 and click **Read firmware TX** to see the greeting and echo. |
| [Wi-Fi](backend/examples/erts/wifi) | Serial | Check the ESP-01S power rails and UART3 echo at a target of 255,000 baud. |
| [Bluetooth](backend/examples/erts/bluetooth) | Serial | Send printable text on UART3 at a target of 3,000 baud. |
| [I²C0](backend/examples/erts/i2c0) | Buses → I2C | Find the ACK from EEPROM `0x50` and the write of `0x5A` to `0x10`. |
| [SPI](backend/examples/erts/spi) | Buses → SPI | Read back `0x5A` on MISO in register mode. |
| [CAN1](backend/examples/erts/can1) | Buses → CAN | Find TX `0x123`, send a peer frame and check RX `0x321`. |
| [Ethernet](backend/examples/erts/ethernet) | Buses → All | Click **Send ping** and wait for the lwIP reply from `192.168.1.100`. |

| UART3 wiring | SPI register readback |
|:---:|:---:|
| [![ESP-01S wiring](docs/screenshots/wifi.png)](docs/screenshots/wifi.png) | [![SPI events](docs/screenshots/spi_events.png)](docs/screenshots/spi_events.png) |

## Inside the simulator

The [Flutter desktop app](app/lib) runs the editor, hardware view and debugger. The [Python backend](backend/simulator) executes firmware with Unicorn and publishes device state through a local Flask API. The [board data](backend/board) and [toolchain](backend/toolchain) define the simulated target.

Peripheral timing is modeled. Software delays can vary with host speed. Serial modules and network peers are virtual. The simulator does not model analog signal integrity, RF behavior or cycle-exact execution.

The earlier [FastAPI and QEMU integration](apps/desktop_backend) and [shared protocol](protocol) remain available for contributors. The OM11043 desktop launcher uses `app/` and `backend/`. The root `index.html` is a static preview.

## Verification

Run from the repository root after Windows setup. The final command launches the desktop UI, runs all nine exercises and saves screenshots under `app/build/ui_audit/`.

```powershell
$env:LPC_PYTHON = (Resolve-Path .\backend\.venv\Scripts\python.exe).Path
$env:LPC_BACKEND_DIR = (Resolve-Path .\backend).Path
cd backend
& $env:LPC_PYTHON -m pytest -q -ra
cd ..\app
flutter analyze --no-fatal-infos
$env:LPC_SMOKE_TEST = '1'
flutter test
flutter test -d windows integration_test/firmware_windows_test.dart
```

## Credits and licensing

[Project team](app/lib/app/team_members.dart) · [Contributing](CONTRIBUTING.md) · [Backend notes](backend/README.md) · [Windows packaging guide in Persian](WINDOWS_INSTALLER_FA.md)

The engine builds on [h4rshupadhyay/LPC1768_simulator](https://github.com/h4rshupadhyay/LPC1768_simulator). The upstream project did not include a root license. Check redistribution terms separately. The [toolchain](backend/toolchain/LICENSE), [CMSIS](backend/toolchain/cmsis/LICENSE.txt), [lwIP](backend/examples/erts/ethernet/COPYING) and [course fixtures](backend/fixtures/curricular/LICENSE) carry their own notices.
