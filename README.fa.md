<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="نشان برنامهٔ LANORA" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

**به شبکهٔ بازی دوستان وصل شو، آی‌پی مجازی میزبان را بفرست و بازی کن.**

LANORA برنامه‌ای متن‌باز و خودمیزبان برای بازی‌هایی است که از LAN پشتیبانی می‌کنند. یک نفر سرور را روی VPS لینوکس اجرا می‌کند. بازیکنان برنامهٔ دسکتاپ را نصب و نشانی سرور را وارد می‌کنند. برنامه فقط وقتی رمز بازیکن را می‌پرسد که آن سرور رمز بخواهد. حساب کاربری یا سرویس میزبانی‌شدهٔ LANORA وجود ندارد.

> **نسخهٔ فعلی: <code dir="ltr">0.3.0-alpha.4</code> (پیش‌انتشار آزمایشی).** این به‌روزرسانی مشکل خواندن IP مجازی از EasyTier را در برنامهٔ دسکتاپ رفع می‌کند. نصاب منتشرشده روی ویندوز آزمایشی IP مجازی گرفت و همان IP روی آداپتور ویندوز تأیید شد. نصب بستهٔ Debian و تست فرمان‌های VPS و API هم پاس شد. برای این اصلاح لازم نیست سرور فعلی را دوباره راه‌اندازی یا نصب کنید. فایل‌ها checksum و امضای به‌روزرسانی Tauri دارند. اگر `v0.2.0-alpha.8` یا قدیمی‌تر دارید، نصاب جدید را دستی دانلود کنید. بازی بین دو ویندوز روی اینترنت عمومی و کشف خودکار LAN در بازی‌های مشخص هنوز تأیید نشده است.
>
> **هشدار دسترسی:** در سرور بدون رمز، هر کسی که بتواند به سرور دسترسی پیدا کند می‌تواند درخواست عضویت بدهد. تغییر سیاست رمز، نشست‌های API را باطل و هویت شبکه را عوض می‌کند؛ اما نمی‌تواند کلاینت تغییریافته‌ای را که هنوز از شبکهٔ قدیمی EasyTier استفاده می‌کند مجبور به قطع کند. پس از تغییر سیاست از همه بخواهید کامل قطع شوند و دوباره وصل شوند.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![ساخت برنامه](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![مجوز MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![آخرین آلفا](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

> **سورس انتشار:** برای راه‌اندازی سرور سازگار با نسخهٔ منتشرشده از [`release/0.2.x`](https://github.com/kavianpcx/LANORA/tree/release/0.2.x) استفاده کنید. شاخهٔ پیش‌فرض `main` مسیر جداگانهٔ توسعه است و مسیرهای API شبکهٔ مشترک نسخهٔ منتشرشده را ندارد.

## راه‌اندازی سرور LANORA

روی VPS لینوکسی با [پیش‌نیازهای نصب‌شده](docs/SELF_HOSTING.md#1-prepare-your-vps)، این دو دستور را به‌ترتیب بزنید:

**۱. دانلود (فقط بار اول)**

```bash
git clone --branch release/0.2.x --depth 1 https://github.com/kavianpcx/LANORA.git
```

**۲. اجرای سرور**

```bash
bash LANORA/scripts/setup-server.sh
```

۱. **نشانی سرور:** برای تأیید IP عمومی پیشنهادی **Enter** بزنید یا IP عمومی VPS یا دامنه‌ای را که به آن وصل است وارد کنید. اینجا `https://` ننویسید.
۲. **دسترسی بازیکن‌ها:** در پاسخ به `Require a password for players? [Y/n]`، **Enter** بزنید و رمز دلخواهتان را دو بار وارد کنید. برای حالت بدون رمز `n` بزنید. حالت بدون رمز فقط برای سروری مناسب است که دسترسی به آن محدود به افراد مورداعتماد است.
۳. **داخل برنامه:** نشانی کامل **Player address** را از خروجی کپی کنید، مثلاً `https://203.0.113.10`. آن را در LANORA وارد کنید و **اتصال به سرور** یا **اتصال به شبکه** را بزنید. فقط اگر برنامه رمز خواست، آن را وارد کنید. به نشانی شمارهٔ پورت اضافه نکنید.

[↻ به‌روزرسانی سرور](docs/SELF_HOSTING.md#5-update-an-existing-server) · [رفع خطا و تغییر رمز](docs/SELF_HOSTING.md)

## تصویر نرم‌افزار

![تصویر واقعی لانورا هنگام اجرای نخست در لینوکس](docs/screenshots/linux-first-launch.png)

*تصویر واقعی از تست اجرای دسکتاپ لینوکس در یکی از نسخه‌های آلفای قبلی است. ظاهر نسخهٔ فعلی ویندوز ممکن است متفاوت باشد.*

## دانلود LANORA

- **ویندوز ۱۰/۱۱، x64:** [دانلود نصب‌کننده](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sig)
- **لینوکس x64، با glibc نسخهٔ ۲٫۳۹ یا بالاتر:** [دانلود بستهٔ .deb](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sig)
- [یادداشت انتشار و همهٔ فایل‌ها](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.4) · [مانیفست زندهٔ به‌روزرسانی](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json)

پیش از نصب، فایل دانلودشده را با فایل SHA-256 کناری آن بررسی کنید.

## اتصال به‌عنوان بازیکن

۱. LANORA را نصب و باز کنید. یک نام نمایشی انتخاب کنید؛ ثبت‌نام لازم نیست.
۲. نشانی HTTPS را از صاحب سرور بگیرید و در برنامه وارد کنید.
۳. **Connect** را بزنید. فقط اگر برنامه رمز خواست، آن را وارد کنید.
۴. وقتی LANORA آی‌پی مجازی شما را نشان داد، آن را برای دوست میزبان بازی بفرستید.
۵. بقیهٔ بازیکنان آی‌پی مجازی میزبان را در بخش Direct IP یا Join by address بازی وارد کنند. نشانی VPS فقط برای اتصال LANORA است.

اگر API روی همین رایانه اجرا می‌شود، برای آزمایش محلی از `http://localhost:8080` یا `http://127.0.0.1:8080` استفاده کنید؛ پورت رابط Tauri/Vite یعنی 1420 پورت API نیست. `localhost` به VPS اشاره نمی‌کند. سرور عمومی باید HTTPS داشته باشد.

کشف خودکار LAN در بازی‌ها متفاوت است. بعضی بازی‌ها به Direct IP نیاز دارند و ممکن است از Broadcast یا Multicast کار نکنند.

## LANORA چطور کار می‌کند؟

API خودمیزبان Go اعلام می‌کند که سرور برای بازیکنان رمز می‌خواهد یا نه و درخواست عضویت را بررسی می‌کند. پس از مجوز واقعی، برای هر دستگاه نشست بازیکن می‌سازد. حالت بدون رمز، رمز بازیکن را حذف می‌کند اما نشست را همچنان می‌سازد؛ مسیرهای مدیر و اعتبارنامه‌های داخلی رلهٔ EasyTier جداگانه محافظت می‌شوند. EasyTier ترافیک بازی را از شبکهٔ مجازی عبور می‌دهد. LANORA دروازهٔ پیش‌فرض اینترنت یا پراکسی سراسری را تغییر نمی‌دهد و API مسیر ترافیک بازی نیست.

## چه چیزهایی آزمایش شده‌اند؟

تست‌های Go API و race، تست‌های رابط و Rust، بررسی استقرار Docker، ساخت/نصب/اجرای نصب‌کنندهٔ ویندوز و ساخت/نصب/اجرای بستهٔ لینوکس در گردش انتشار موفق شدند. در تست ایزولهٔ Linux، دو کلاینت EasyTier ترافیک TCP و UDP را از رله ردوبدل کردند.

این تست‌ها **دو رایانه روی اینترنت‌های جدا، ترافیک بازی در ویندوز، رله روی VPS بیرونی، P2P مستقیم یا بازی مشخصی** را تأیید نمی‌کنند. پیش از استفادهٔ عمومی، [محدودیت‌های تست شبکه](docs/ROADMAP.md) را بخوانید.

## راهنماها

- [شروع سریع](docs/GETTING_STARTED.md)
- [راهنمای کامل VPS، پرسش‌ها و به‌روزرسانی](docs/SELF_HOSTING.md)
- [نصب برنامهٔ دسکتاپ](docs/INSTALLATION.md)
- [نحوهٔ کار شبکه](docs/NETWORKING.md)
- [نکات امنیتی](docs/SECURITY.md)
- [تنظیمات](docs/CONFIGURATION.md)
- [عیب‌یابی](docs/TROUBLESHOOTING.md)
- [ساخت از سورس](docs/BUILDING.md)

## ساختار پروژه

| مسیر | کاربرد |
|---|---|
| apps/desktop | برنامهٔ دسکتاپ Tauri 2، React، TypeScript و Rust |
| services/api | API با Go و ذخیره‌سازی SQLite |
| docker-compose.yml و deploy/docker | API، پراکسی HTTPS و رلهٔ EasyTier برای میزبانی شخصی |
| docs | راهنماهای نصب، شبکه، امنیت و انتشار |

کد LANORA مجوز MIT دارد. EasyTier مجوز جداگانه دارد؛ [اعلان مجوزهای شخص ثالث](THIRD_PARTY_LICENSES.md) را ببینید.
