<div align="center" dir="rtl">

# شبیه‌ساز LPC1768

**کد C بنویسید، مدار ببندید و نتیجه را روی برد ببینید.**

[English](README.md) · [فارسی](README.fa.md) · [کد تمرین‌ها](backend/examples/erts) · [راهنمای ساخت نصب‌کننده](WINDOWS_INSTALLER_FA.md)

[![CI](https://github.com/Alireza-iBM/LPC1768-Simulator/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Alireza-iBM/LPC1768-Simulator/actions/workflows/ci.yml)
![Board](https://img.shields.io/badge/mbed-LPC1768-1266A4)
![Core](https://img.shields.io/badge/ARM-Cortex--M3-53488A)

<img src="docs/screenshots/led_ratio.png" alt="تمرین چشمک‌زن با دو چراغ روی برد و دو چراغ روی بردبورد" width="100%">

</div>

<div dir="rtl">

با این برنامه می‌توانید روی مدل مجازی برد **mbed NXP LPC1768 مدل OM11043** تمرین کنید. کد را بنویسید و اجرا کنید، مقدار ثبات‌ها و حافظه را ببینید و مسیر یک سیگنال را از پایهٔ میکروکنترلر تا چراغ روی بردبورد دنبال کنید. برای شروع به برد فیزیکی نیاز ندارید.

## اولین تجربه با دو چراغ چشمک‌زن

۱. صفحهٔ **شبیه‌ساز** را باز کنید و از فهرست میان‌افزار، تمرین **نسبت فرکانس LEDها ۵:۷** را انتخاب کنید.

۲. روی **بارگذاری مدار تمرین و اجرا** بزنید. سپس در صفحهٔ **سخت‌افزار**، زبانهٔ **برد** را باز کنید.

۳. به دو چراغ نگاه کنید. چراغ اول هر ۷۰۰ میلی‌ثانیه و چراغ دوم هر ۵۰۰ میلی‌ثانیه تغییر وضعیت می‌دهد. در ۳٫۵ ثانیه، اولی پنج بار و دومی هفت بار تغییر وضعیت می‌دهد.

۴. سیم چراغ اول را با دکمهٔ **قطع اتصال** جدا کنید. چراغ آبی روی برد همچنان چشمک می‌زند، اما چراغ زرد روی بردبورد خاموش می‌ماند. سیم را دوباره وصل کنید تا هر دو با هم چشمک بزنند.

با انتخاب **لغو تمرین** به وضعیت پیش از اجرای تمرین برمی‌گردید. اگر می‌خواهید سرعت چشمک‌زدن را تغییر دهید، در [کد وقفهٔ تایمر](backend/examples/erts/led_ratio/main.c) دنبال دو شمارنده‌ای بگردید که به ۷ و ۵ می‌رسند.

### چرا بعضی پایه‌ها روی نوار بنفش قرار دارند؟

شماره‌ای که کنار هر پین روی برد می‌بینید، جای آن پین را روی سوکت برد مشخص می‌کند. در کد C، پایه را با شمارهٔ پورت و بیت آن می‌شناسیم. مثلاً **پین ۹ برد** به `P0.0` وصل است. پایهٔ `P1.9` در مدار اترنت کاربرد دارد.

نوار بنفش **Virtual GPIO** به شما امکان می‌دهد سیگنال‌هایی را هم بررسی کنید که روی سوکت‌های برد فیزیکی در دسترس نیستند. برای نمونه، `P1.18` و `P1.20` به چراغ‌های داخلی برد وصل‌اند. اتصال این دو به چراغ‌های روی بردبورد در این تمرین مجازی است. [جدول اتصال پایه‌ها](app/assets/hardware/mbed_lpc1768/board_mapping.json)

## راه‌اندازی در ویندوز

ابتدا Git، پایتون ۳٫۱۲ نسخهٔ ۶۴ بیتی و Flutter را نصب کنید. نسخهٔ Dart همراه Flutter باید ۳٫۱۳٫۵ یا نسخه‌ای جدیدتر از شاخهٔ ۳ باشد. در نصب‌کنندهٔ Visual Studio گزینهٔ **Desktop development with C++** را انتخاب کنید. با اجرای `flutter doctor` از آماده بودن ابزارهای ویندوز مطمئن شوید.

دستورهای زیر را به‌ترتیب در PowerShell اجرا کنید.

</div>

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

<div dir="rtl">

از این به بعد برای اجرای برنامه کافی است فایل **Launch-LPC1768.cmd** را باز کنید. برنامه سرویس شبیه‌سازی را روی همین کامپیوتر راه می‌اندازد. کامپایلر Zig هم همراه بسته‌های پایتون نصب می‌شود.

برای اجرای برنامه در لینوکس، ابتدا Flutter دسکتاپ، پایتون ۳٫۱۲ و ابزار ساخت محیط مجازی را نصب کنید. سپس در پوشهٔ اصلی پروژه این دستورها را اجرا کنید.

</div>

```bash
python3.12 -m venv backend/.venv
backend/.venv/bin/python -m pip install -r backend/requirements.txt
export LPC_PYTHON="$PWD/backend/.venv/bin/python"
cd app
flutter pub get
flutter run -d linux
```

<div dir="rtl">

## در هر تمرین چه چیزی را بررسی کنیم؟

هر تمرین را از صفحهٔ **شبیه‌ساز** اجرا کنید و برای دیدن نتیجه، زبانهٔ مربوط به آن را در **سخت‌افزار** باز کنید.

| تمرین | زبانه | نتیجه‌ای که باید ببینید |
|---|---|---|
| [دو چراغ چشمک‌زن](backend/examples/erts/led_ratio) | برد | هر چراغ زرد هم‌زمان با چراغ آبی متناظر روی برد تغییر وضعیت می‌دهد. |
| [کلید و تایمر](backend/examples/erts/button_led) | برد | کلید S1 را از ۱ به ۰ ببرید. چراغ اول روشن می‌شود و ۵٫۷ ثانیه بعد خاموش می‌شود. برای تکرار، ابتدا کلید را به ۱ برگردانید. |
| [ارتباط سریال](backend/examples/erts/uart0) | سریال | در UART0 عبارت `OK7` را بفرستید و **خواندن خروجی میان‌افزار** را بزنید. پیام آغاز به کار و همان متن ارسالی را می‌بینید. |
| [وای‌فای](backend/examples/erts/wifi) | سریال | تغذیه و زمین ماژول ESP-01S را بررسی کنید. در UART3 با نرخ اسمی ۲۵۵ هزار باد، متن ارسالی برمی‌گردد. |
| [بلوتوث](backend/examples/erts/bluetooth) | سریال | در UART3 با نرخ اسمی ۳ هزار باد، یک متن کوتاه بفرستید و پاسخ را بخوانید. |
| [حافظهٔ I²C](backend/examples/erts/i2c0) | گذرگاه‌ها، I2C | حافظهٔ `0x50` دریافت پیام را با ACK تأیید می‌کند. مقدار `0x5A` در نشانی `0x10` نوشته می‌شود. |
| [ارتباط SPI](backend/examples/erts/spi) | گذرگاه‌ها، SPI | مقدار `0x5A` که در ثبات نوشته شده، روی خط MISO برمی‌گردد. |
| [شبکهٔ CAN](backend/examples/erts/can1) | گذرگاه‌ها، CAN | فریم ارسالی با شناسهٔ `0x123` را پیدا کنید. یک فریم با شناسهٔ `0x321` بفرستید و دریافتش را بررسی کنید. |
| [اترنت](backend/examples/erts/ethernet) | گذرگاه‌ها، همه | **ارسال پینگ** را بزنید. میان‌افزار با استفاده از lwIP از نشانی `192.168.1.100` پاسخ می‌دهد. |

| سیم‌کشی ماژول وای‌فای | خواندن ثبات از طریق SPI |
|:---:|:---:|
| [![اتصال ماژول](docs/screenshots/wifi.png)](docs/screenshots/wifi.png) | [![تبادل داده](docs/screenshots/spi_events.png)](docs/screenshots/spi_events.png) |

## برنامه چطور کار می‌کند؟

[رابط دسکتاپ](app/lib) با Flutter ساخته شده و ویرایشگر، برد و ابزارهای اشکال‌زدایی را در اختیار شما می‌گذارد. [بخش شبیه‌سازی](backend/simulator) با پایتون و Unicorn دستورهای پردازنده را اجرا می‌کند و وضعیت قطعات را از طریق یک سرویس محلی Flask به رابط کاربری می‌فرستد.

زمان‌بندی قطعات شبیه‌سازی می‌شود، اما طول تأخیرهای نرم‌افزاری ممکن است با سرعت کامپیوتر تغییر کند. ارتباط با ماژول‌های سریال و شبکه مجازی است. این مدل برای بررسی کیفیت سیگنال آنالوگ، رفتار امواج رادیویی یا اندازه‌گیری دقیق تک‌تک چرخه‌های پردازنده طراحی نشده است.

کد [نسخهٔ پیشین مبتنی بر FastAPI و QEMU](apps/desktop_backend) و [قرارداد ارتباطی آن](protocol) نیز در مخزن حفظ شده است. نسخهٔ فعلی از پوشه‌های `app/` و `backend/` اجرا می‌شود. فایل `index.html` فقط پیش‌نمایش رابط کاربری است.

## اجرای آزمون‌ها

پس از راه‌اندازی ویندوز، از پوشهٔ اصلی پروژه شروع کنید. آخرین دستور، برنامهٔ دسکتاپ را باز می‌کند، هر ۹ تمرین را اجرا می‌کند و تصاویر را در پوشهٔ `app/build/ui_audit/` ذخیره می‌کند.

</div>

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

<div dir="rtl">

## مشارکت و مجوزها

[اعضای تیم](app/lib/app/team_members.dart) · [راهنمای مشارکت](CONTRIBUTING.md) · [راهنمای بخش شبیه‌سازی](backend/README.md)

موتور شبیه‌سازی بر پایهٔ [پروژهٔ LPC1768_simulator](https://github.com/h4rshupadhyay/LPC1768_simulator) توسعه یافته است. نسخهٔ مبنا در پوشهٔ اصلی خود مجوزی نداشت. پیش از بازتوزیع، شرایط استفاده را بررسی کنید. [ابزارهای کامپایل](backend/toolchain/LICENSE)، [CMSIS](backend/toolchain/cmsis/LICENSE.txt)، [lwIP](backend/examples/erts/ethernet/COPYING) و [نمونه‌های آموزشی](backend/fixtures/curricular/LICENSE) هرکدام شرایط استفادهٔ خود را دارند.

</div>
