<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="LANORA desktop app icon" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

**به شبکهٔ بازی وصل شو، آی‌پی مجازی میزبان را کپی کن و بازی کن.**

LANORA برنامه‌ای متن‌باز و خودمیزبان برای بازی‌های دارای قابلیت LAN است. یک نفر سرور را روی VPS لینوکس اجرا می‌کند. بازیکنان برنامه را نصب می‌کنند، نشانی سرور را وارد می‌کنند و فقط اگر صاحب سرور لازم بداند رمز می‌زنند. حساب کاربری یا وب‌سایت لازم نیست.

> **وضعیت: آلفای آزمایشی.** نسخهٔ `v0.3.0-alpha.3` با بسته‌های امضاشدهٔ ویندوز و لینوکس منتشر شده است. ارتقا از `v0.3.0-alpha.2` با همین بسته‌ها در Windows و Ubuntu 24.04 روی محیط‌های آزمایشی موفق بود؛ نسخهٔ جدید پس از نصب باز شد و پروفایل باقی ماند. بازی از دو رایانهٔ ویندوز در شبکهٔ عمومی، P2P مستقیم و کشف خودکار بازی‌ها هنوز تأیید نشده‌اند.
>
> **محدودیت امنیتی:** تغییر سیاست رمز، نشست‌های API را باطل و هویت شبکهٔ فعلی را عوض می‌کند؛ اما نمی‌تواند کلاینت تغییریافته‌ای را که به شبکهٔ قدیمی EasyTier وصل است مجبور به قطع کند. پس از تغییر سیاست از همهٔ بازیکنان بخواهید کامل قطع شوند و دوباره وصل شوند.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![ساخت برنامه](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![مجوز MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![آخرین آلفا](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

## نمای نرم‌افزار

![تصویر واقعی از پنجرهٔ لانورا هنگام اجرای نخست در لینوکس](docs/screenshots/linux-first-launch.png)

*تصویر واقعی ثبت‌شده در تست اجرای دسکتاپ لینوکس است. ظاهر ویندوز و بعضی جزئیات نسخه‌های آلفای جدیدتر ممکن است متفاوت باشد.*

## راه‌اندازی سادهٔ سرور

روی VPS لینوکسی این دو دستور را به‌ترتیب کپی کنید:

**۱. دانلود LANORA:**

```bash
git clone --branch release/0.2.x --depth 1 https://github.com/kavianpcx/LANORA.git
```

**۲. اجرای راه‌اندازی:**

```bash
bash LANORA/scripts/setup-server.sh
```

اسکریپت در صورت امکان IPv4 مورد استفادهٔ لینوکس برای اتصال خروجی را نشان می‌دهد. این فقط یک راهنما برای DNS است. در صورت NAT، اگر IP خصوصی است، نمایش داده نمی‌شود یا با پنل میزبان فرق دارد، برای DNS از IP عمومی پنل میزبان استفاده کنید. در پرسش اسکریپت **نام دامنه** را وارد کنید، نه IP. راه‌اندازی پشتیبانی‌شده برای HTTPS معتبر به نام دامنه نیاز دارد و برای IP تنها گواهی معتبر تنظیم نمی‌کند.

**قبل از اجرا:** دامنهٔ خودتان (مثلاً `games.example.com`) را به IP عمومی VPS وصل کنید. [Docker Engine و افزونهٔ Compose](https://docs.docker.com/engine/install/)، Git، OpenSSL و curl را نصب کنید. با کاربری اجرا کنید که بتواند `docker info` بزند؛ اگر با کاربر root وارد شده‌اید، `sudo` لازم نیست. در فایروال VPS و پنل میزبان، ورودی **80/TCP**، **443/TCP** و **11010 روی TCP و UDP** را باز کنید. **443/UDP** فقط برای HTTP/3 اختیاری است؛ پورت داخلی **8080** را عمومی نکنید.

اگر Lanowatch یا سرویس دیگری روی همین IP از پورت‌های **80 و 443** استفاده می‌کند، Caddy دوم را اجرا نکنید. نصب پیش‌فرض هر دو نمی‌تواند هم‌زمان این پورت‌ها را بگیرد. از VPS جداگانه استفاده کنید یا از مدیر سرور بخواهید یک پراکسی مشترک برای هر دو تنظیم کند.

۱. وقتی دامنه پرسیده شد، فقط نام دامنه مثل `games.example.com` را وارد کنید؛ بدون `https://` و بدون مسیر.

۲. گزینهٔ پیش‌فرض **بله** را برای رمز بازیکنان نگه دارید. یک رمز قوی (ترجیحاً ۱۶ کاراکتر یا بیشتر) را دو بار وارد کنید؛ در ترمینال نمایش داده نمی‌شود. رمز را خصوصی بفرستید، نه محتوای فایل `.env`.

۳. از یک اینترنت دیگر، نشانی چاپ‌شده را با این دستور امتحان کنید. به‌جای دامنهٔ نمونه، دامنهٔ خودتان را بگذارید:

```bash
curl -fsS https://games.example.com/api/v1/health
```

۴. وقتی HTTPS جواب داد، **`https://games.example.com`** را با دامنهٔ خودتان و بدون `/api/v1/health` در برنامهٔ LANORA وارد کنید، **Connect** را بزنید و وقتی پرسید رمز بازیکن را وارد کنید.

اگر HTTPS جواب نداد، در پوشهٔ LANORA روی VPS این دو دستور را بزنید:

```bash
bash scripts/server.sh status
bash scripts/server.sh doctor
```

این دو دستور وضعیت محلی را بررسی می‌کنند. حتی پاسخ HTTPS از بیرون هم کارکرد رله را ثابت نمی‌کند؛ برای آن، دو بازیکن از اینترنت‌های متفاوت وصل شوند و ورود به بازی با **IP مجازی میزبان** را امتحان کنند. اگر LANORA قبلاً نصب شده، به‌جای کلون دوباره همان پوشه را باز کنید. برای تغییر رمز، به‌روزرسانی و رفع خطا [راهنمای VPS](docs/SELF_HOSTING.md) را ببینید.

## دانلود و اتصال بازیکنان

پیوندهای زیر به نسخهٔ آزمایشی `v0.3.0-alpha.3` اشاره می‌کنند. هر دو بسته امضا شده‌اند و checksum و امضاهای جداگانه در انتشار قرار دارند. مانیفست زندهٔ به‌روزرسانی برنامه در [اینجا](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json) منتشر شده است.

- **ویندوز ۱۰/۱۱، x64:** [دانلود نصب‌کننده](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_x64-setup.exe.sig)
- **لینوکس x64 (.deb):** [دانلود بستهٔ .deb](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.3/LANORA_0.3.0-alpha.3_amd64.deb.sig)
- [یادداشت انتشار و همهٔ فایل‌ها](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.3)

بستهٔ لینوکس amd64 روی Ubuntu 24.04 آزموده شده و به glibc 2.39 یا جدیدتر نیاز دارد.

۱. برنامه را نصب و باز کنید. نام نمایشی انتخاب کنید؛ ثبت‌نام لازم نیست.
۲. نشانی سرور را وارد کنید و **Connect** را بزنید. فقط اگر سرور رمز بخواهد، LANORA آن را می‌پرسد.
۳. وقتی برنامه IP مجازی را نشان داد، آن را برای دوستی که میزبان بازی است بفرستید.
۴. بقیهٔ بازیکنان IP مجازی میزبان را در گزینهٔ Direct IP بازی وارد کنند. IP سرور VPS برای اتصال به LANORA است، نه برای ورود به بازی.

کشف خودکار LAN برای همهٔ بازی‌ها تضمین نمی‌شود. بازی‌هایی که به Broadcast یا Multicast نیاز دارند ممکن است به اتصال با Direct IP احتیاج داشته باشند.

پنل تنظیمات آواتار، زبان و ظاهر را کنار هم نگه می‌دارد. نام نمایشی را می‌توانید از منوی پروفایل در نوار عنوان تغییر دهید. برای ارتقا از `v0.3.0-alpha.2`، منوی نسخه را باز کنید و **بررسی به‌روزرسانی** را بزنید؛ دانلود و نصب به تأیید شما نیاز دارد. نسخهٔ `v0.2.0-alpha.8` به‌روزرسانی‌گر ندارد و باید بستهٔ جدید را دستی نصب کنید.

## چه چیزهایی آزمایش شده‌اند؟

گردش انتشار تست‌های مجوزدهی API و race، رابط و Rust، استقرار Docker، ساخت/نصب/اجرای برنامهٔ ویندوز و ساخت/نصب/اجرای بستهٔ لینوکس را اجرا می‌کند. تست API همگام‌سازی آواتار، دو عضویت مستقل، تغییر پروفایل، اعتبارسنجی و ماندگاری پس از اتصال دوباره را پوشش می‌دهد؛ این تست، آزمایش دو رایانهٔ مستقل نیست. در تست ایزولهٔ Linux، دو کلاینت به شبکهٔ مشترک می‌پیوندند، IPهای EasyTier متفاوت می‌گیرند، ترافیک واقعی TCP و UDP را از رله ردوبدل می‌کنند و default route سیستمشان تغییر نمی‌کند.

این آزمایش **اتصال دو اینترنت جداگانه، عبور ترافیک بازی از تونل ویندوز، P2P/NAT traversal، رله روی VPS بیرونی یا سازگاری با بازی مشخصی** را تأیید نمی‌کند. جزئیات در [محدودیت‌های تست شبکه](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/ROADMAP.md) است.

## LANORA چطور کار می‌کند؟

API خودمیزبان Go مشخص می‌کند که سرور برای بازیکنان رمز می‌خواهد یا نه، سپس دسترسی و عضویت هر بازیکن را مدیریت می‌کند. رمزها با PBKDF2-SHA256 به‌صورت Hash ذخیره می‌شوند. سرور بدون رمز هم نشست معتبر بازیکن می‌سازد، اما هر کسی که به آن دسترسی داشته باشد می‌تواند درخواست عضویت بدهد. نام و آواتار انتخاب‌شده با درخواست مجاز همان بازیکن به دیگر اعضا همگام می‌شود. تأخیر سرور از زمان رفت‌وبرگشت درخواست واقعی API محاسبه می‌شود؛ تأخیر همتا و مسیر Direct/Relay جداگانه از وضعیت EasyTier می‌آیند. RTT سرور به معنی پینگ بازی نیست. احراز هویت مدیر و اعتبارنامه‌های داخلی رلهٔ EasyTier جداگانه محافظت می‌شوند. EasyTier ترافیک بازی را از شبکهٔ مجازی جداگانه عبور می‌دهد؛ LANORA دروازهٔ پیش‌فرض اینترنت یا پراکسی سراسری سیستم را تغییر نمی‌دهد. وضعیت همتا فقط با شواهد تازهٔ موتور شبکه نمایش داده می‌شود.

## ساختار پروژه

| مسیر | کاربرد |
|---|---|
| `apps/desktop` | برنامهٔ دسکتاپ Tauri 2، React، TypeScript و Rust |
| `services/api` | API با Go و ذخیره‌سازی SQLite |
| `docker-compose.yml` و `deploy/docker` | API، پراکسی TLS و رلهٔ EasyTier برای میزبانی شخصی |
| `docs` | [شروع سریع](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/GETTING_STARTED.md)، [شبکه](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/NETWORKING.md)، [امنیت](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SECURITY.md) و [عیب‌یابی](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/TROUBLESHOOTING.md) |

برای ساخت از سورس، [راهنمای Build](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/BUILDING.md) را ببینید. مشارکت‌ها خوش‌آمدند؛ از [راهنمای مشارکت](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/CONTRIBUTING.md) شروع کنید. کد LANORA مجوز MIT دارد و EasyTier مجوز جداگانه دارد؛ [اعلان مجوزهای شخص ثالث](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/THIRD_PARTY_LICENSES.md) را ببینید.
