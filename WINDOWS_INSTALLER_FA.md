# بسته‌بندی نصب‌کنندهٔ آفلاین LPC1768 برای Windows x64

کاربر فقط نصب‌کننده و در صورت نیاز Microsoft Visual C++ Redistributable x64 را دریافت می‌کند. Flutter، Visual Studio، Python، pip و Zig روی سیستم ساخت یا داخل بسته قرار می‌گیرند. از پوشهٔ توسعهٔ `.venv` برای توزیع استفاده نکنید، چون محیط مجازی ممکن است به مسیر مفسر روی سیستم سازنده وابسته باشد.

## آماده‌سازی پوشهٔ نصب

روی سیستم ساخت، Flutter برای Windows، ابزار C++ در Visual Studio و CPython x64 کامل برای آماده‌سازی wheelها را داشته باشید. معماری و نسخهٔ major/minor پایتون سیستم ساخت باید با نسخهٔ Embeddable Python داخل بسته یکسان باشد. برای نمونه، مراحل زیر از CPython 3.14 x64 استفاده می‌کنند.

از ریشهٔ سورس در PowerShell اجرا کنید.

```powershell
Push-Location app
flutter pub get
flutter build windows --release
if ($LASTEXITCODE -ne 0) { Pop-Location; throw 'Flutter build failed.' }
Pop-Location

$stage = Join-Path (Get-Location).Path ('lpc1768-package-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item 'app\build\windows\x64\runner\Release\*' $stage -Recurse

$backendDir = New-Item -ItemType Directory -Path (Join-Path $stage 'backend')
foreach ($folder in 'simulator', 'board', 'examples', 'toolchain') {
    robocopy "backend\$folder" (Join-Path $backendDir.FullName $folder) /E /XD __pycache__ /XF *.pyc
    if ($LASTEXITCODE -ge 8) { throw "Copy failed for backend/$folder" }
}
```

فایل Windows embeddable package (64-bit) را از صفحهٔ انتشار Python بگیرید، SHA-256 آن را با مقدار همان صفحه مقایسه کنید و مسیر فایل را در دستور زیر قرار دهید. مسیرهای `._pth` نسبت به پوشهٔ خود پایتون هستند.

```powershell
$pythonZip = 'C:\Downloads\python-3.14.11-embed-amd64.zip'
$pythonDir = Join-Path $stage 'python'
Expand-Archive -LiteralPath $pythonZip -DestinationPath $pythonDir

@('python314.zip', '.', '..\backend', 'site-packages') |
    Set-Content -LiteralPath (Join-Path $pythonDir 'python314._pth') -Encoding ascii

$runtimeReq = New-TemporaryFile
try {
    Get-Content 'backend\requirements.txt' |
        Where-Object { $_ -notmatch '^pytest==' } |
        Set-Content -LiteralPath $runtimeReq.FullName -Encoding ascii
    py -3.14 -m pip install --only-binary=:all: --target (Join-Path $pythonDir 'site-packages') -r $runtimeReq.FullName
    if ($LASTEXITCODE -ne 0) { throw 'Installing runtime wheels failed.' }
} finally {
    Remove-Item -LiteralPath $runtimeReq.FullName
}

& (Join-Path $pythonDir 'python.exe') -c "import unicorn, flask, elftools, intelhex, ziglang; print('OK')"
if ($LASTEXITCODE -ne 0) { throw 'Embedded Python dependency check failed.' }
```

`ziglang` کامپایلر Zig را همراه دارد. `pytest` وابستگی توسعه است. فایل‌های مجوز Python و wheelها و وابستگی‌های همراه Zig را در بسته حفظ کنید. برای بازسازی همان نسخهٔ انتشار، wheelهای وابستگی‌های مستقیم و انتقالی را همراه نسخه و هش در آرشیو ساخت نگه دارید.

ساختار نهایی بسته به این شکل است.

```text
lpc1768-package/
  flutter_application_embeddedsystems.exe
  flutter_windows.dll
  url_launcher_windows_plugin.dll
  data/
    flutter_assets/assets/help/UM10360.pdf
    flutter_assets/assets/help/lpc17xx_help.json
    ...
  backend/
    simulator/
    board/
    examples/
    toolchain/
  python/
    python.exe
    python314._pth
    python314.zip
    site-packages/
```

برنامه از مسیر فایل اجرایی، `backend` و `python\python.exe` همراه را پیدا می‌کند. میان‌بر نصب باید مستقیماً به فایل EXE اشاره کند. برنامه تنظیمات کاربر را در `%LOCALAPPDATA%\LPC1768` ذخیره می‌کند.

## ساخت Setup

پوشهٔ آماده‌شده را با Inno Setup در مسیر نصب کپی کنید و میان‌بر Start Menu را برای EXE بسازید. آخرین Visual C++ Redistributable v14 x64 سازگار با ابزار ساخت را از Microsoft بگیرید و به‌عنوان پیش‌نیاز آفلاین در Setup قرار دهید. اگر نسخهٔ نصب‌شده کافی است، از اجرای دوباره بگذرید. هنگام نیاز اجرا را با دسترسی مدیر و گزینه‌های `/install /quiet /norestart` انجام دهید و کد خروج و درخواست راه‌اندازی مجدد را در نصب مدیریت کنید.

قبل از انتشار، روی ویندوز x64 تمیز و بدون Python، Flutter، Zig یا Visual Studio از طریق میان‌بر نصب اجرا کنید. بالا آمدن backend، ساخت و اجرای یک تمرین C، باز شدن PDF به‌صورت آفلاین و عملکرد حذف نصب را بررسی کنید.

## نتیجهٔ آزمون بستهٔ پوشه‌ای

نسخهٔ Release از یک پوشهٔ کاری جدا، بدون Python و Zig در PATH و بدون متغیرهای LPC_PYTHON و LPC_BACKEND_DIR اجرا شد. برنامه از CPython خصوصی ۳٫۱۳ موجود روی سیستم ساخت برای آزمون استفاده کرد، تمرین LED را با Zig همراه ساخت و اجرا کرد و هش PDF بسته با سورس یکسان بود. اعتبارسنجی Setup و نصب روی ماشین تمیز مرحلهٔ انتشار است.

## منابع رسمی

- [توزیع اپ Flutter روی ویندوز](https://docs.flutter.dev/platform-integration/windows/building#distributing-windows-apps)
- [بستهٔ Embeddable Python](https://docs.python.org/3.14/using/windows.html#the-embeddable-package)
- [فایل و هش انتشار Python 3.14.11](https://www.python.org/downloads/release/python-31411/#files)
- [آخرین Visual C++ Redistributable پشتیبانی‌شده](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)
- [راهنمای Inno Setup](https://jrsoftware.org/ishelp/)

