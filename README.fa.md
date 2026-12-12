<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="LANORA desktop app icon" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

![تصویر واقعی از پنجرهٔ لانورا هنگام اجرای نخست در لینوکس](docs/screenshots/linux-first-launch.png)

*تصویر واقعی ثبت‌شده در تست اجرای دسکتاپ لینوکس است. ظاهر ویندوز و بعضی جزئیات نسخه‌های آلفای جدیدتر ممکن است متفاوت باشد.*

**به شبکهٔ بازی وصل شو، آی‌پی مجازی میزبان را کپی کن و بازی کن.**

LANORA برنامه‌ای متن‌باز و خودمیزبان برای بازی‌های دارای قابلیت LAN است. یک نفر سرور را روی VPS لینوکس اجرا می‌کند. بازیکنان برنامه را نصب می‌کنند، نشانی سرور را وارد می‌کنند و فقط اگر صاحب سرور لازم بداند رمز می‌زنند. حساب کاربری یا وب‌سایت لازم نیست.

> **نسخهٔ فعلی: <code dir="ltr">0.3.0-alpha.4</code> (پیش‌انتشار آزمایشی).** این به‌روزرسانی مشکل خواندن IP مجازی از EasyTier را در برنامهٔ دسکتاپ رفع می‌کند. نصاب منتشرشده روی ویندوز آزمایشی IP مجازی گرفت و همان IP روی آداپتور ویندوز تأیید شد. نصب بستهٔ Debian و تست فرمان‌های VPS و API هم پاس شد. برای این اصلاح لازم نیست سرور فعلی را دوباره راه‌اندازی یا نصب کنید. فایل‌ها checksum و امضای به‌روزرسانی Tauri دارند. اگر `v0.2.0-alpha.8` یا قدیمی‌تر دارید، نصاب جدید را دستی دانلود کنید. بازی بین دو ویندوز روی اینترنت عمومی و کشف خودکار LAN در بازی‌های مشخص هنوز تأیید نشده است.
>
> **محدودیت امنیتی:** تغییر سیاست رمز، نشست‌های API را باطل و هویت شبکهٔ فعلی را عوض می‌کند؛ اما نمی‌تواند کلاینت تغییریافته‌ای را که به شبکهٔ قدیمی EasyTier وصل است مجبور به قطع کند. پس از تغییر سیاست از همهٔ بازیکنان بخواهید کامل قطع شوند و دوباره وصل شوند.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![ساخت برنامه](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![مجوز MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![آخرین آلفا](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

## راه‌اندازی سرور LANORA

هر دو دستور را روی VPS لینوکسی با همان حساب کاربری اجرا کنید. Git، OpenSSL، curl، Docker Engine و افزونه‌های Compose و Buildx لازم‌اند. مطمئن شوید همین کاربر اجازهٔ اجرای Docker را دارد. [پیش‌نیازهای VPS](docs/SELF_HOSTING.md#1-prepare-the-vps)

**۱. دانلود یا به‌روزرسانی امن**

```bash
dir="${LANORA_DIR:-$HOME/LANORA}"; url=https://github.com/kavianpcx/LANORA.git
if [ ! -e "$dir" ] && [ ! -L "$dir" ]; then
  git clone --branch release/0.2.x --depth 1 "$url" "$dir"
elif [ ! -L "$dir" ] && [ -d "$dir/.git" ] &&
  [ "$(git -C "$dir" config --local --get remote.origin.url)" = "$url" ] &&
  [ "$(git -C "$dir" branch --show-current)" = release/0.2.x ] &&
  git -C "$dir" diff --quiet HEAD --; then
  git -C "$dir" fetch --no-tags "$url" refs/heads/release/0.2.x &&
  git -C "$dir" merge-base --is-ancestor HEAD FETCH_HEAD &&
  git -C "$dir" merge --ff-only FETCH_HEAD
else
  printf '%s\n' 'LANORA: existing folder left unchanged. Check its location, origin, branch and local edits.' >&2
  false
fi
```

از هر پوشه‌ای اجرا کنید؛ مقصد پیش‌فرض `$HOME/LANORA` است. فقط نسخهٔ همان مخزن روی شاخهٔ درست و بدون تغییر محلی به‌روزرسانی می‌شود. پوشهٔ دیگر یا تغییرات محلی بازنویسی نمی‌شوند. اگر LANORA را جای دیگری نصب کرده‌اید، پیش از هر دو مرحله با `export LANORA_DIR=/absolute/path/to/your/LANORA` همان مسیر کامل را تعیین کنید. پوشه یا داده‌ها را جابه‌جا نکنید و نسخهٔ دوم نسازید. [راهنمای نصب موجود](docs/SELF_HOSTING.md#updating-an-existing-installation)

**۲. اجرای سرور**

```bash
LANORA_SHOW_PLAYER_PASSWORD=1 bash "${LANORA_DIR:-$HOME/LANORA}/scripts/setup-server.sh"
```

IP عمومی یا دامنه را بدون `https://` وارد کنید. در نصب تازه **yes** را بزنید تا رمز دلخواهتان را انتخاب کنید (حداقل ۱۲ نویسه). بار اول رمز دیده می‌شود تا بتوانید کپی‌اش کنید؛ تأیید رمز پنهان است. از ترمینال خصوصی و بدون ضبط صفحه استفاده کنید، یا `LANORA_SHOW_PLAYER_PASSWORD=1` را حذف کنید تا هر دو ورودی پنهان باشند. با **no**، هر کسی که به سرور دسترسی شبکه‌ای دارد می‌تواند بدون رمز وصل شود. Enter به‌تنهایی چیزی را انتخاب نمی‌کند. راه‌اندازی دوبارهٔ نصب موجود، تنظیم دسترسی و داده‌ها را حفظ می‌کند.

- **HTTPS پیش‌فرض:** پورت‌های TCP ۸۰ و ۴۴۳ روی VPS باید آزاد و از اینترنت قابل‌دسترسی باشند. اگر `TCP 80 or 443 is already in use` دیدید، نصب‌کننده هیچ‌کدام از سرویس‌های دیگر را تغییر نداده است.
- **HTTPS با پورت دلخواه:** [یک پورت آزاد انتخاب کنید](docs/SELF_HOSTING.md#custom-https-port). این حالت به Compose نسخهٔ ۲٫۲۴٫۴ یا جدیدتر و گواهی معتبر برای همان IP یا دامنه نیاز دارد. گزینه‌های راهنما را به همان مسیر دستور مرحلهٔ ۲ اضافه کنید. ۸۴۴۳ فقط مثال است؛ پورت‌های ۸۰ و ۴۴۳ در این حالت لازم نیستند.
- **بازی از اینترنت:** رلهٔ EasyTier همچنان به TCP و UDP پورت ۱۱۰۱۰ نیاز دارد. بعد از راه‌اندازی، نشانی کامل **Player address** یا **Players connect to** را همراه پورت (اگر دارد) کپی کنید و در برنامه وارد کنید. بالا آمدن محلی سرور به‌تنهایی باز بودن فایروال، درستی TLS یا دسترسی به رله از اینترنت را تأیید نمی‌کند.

**اگر خطا دیدید:** خطای Docker، Compose یا Buildx یا نداشتن مجوز را برای همان حساب VPS رفع کنید. اگر بعد از `LANORA containers started` خطای `HTTPS was not verified` دیده شد، گواهی، پورت و گزارش Caddy را بررسی کنید؛ ممکن است کانتینرها از قبل بالا آمده باشند. فایل `.env` و والیوم‌های Docker را حذف نکنید.

[راهنمای راه‌اندازی و رفع خطا](docs/SELF_HOSTING.md)

## دانلود و اتصال بازیکنان

پیوندهای زیر به نسخهٔ آزمایشی `v0.3.0-alpha.4` اشاره می‌کنند. هر دو بسته امضا شده‌اند و checksum و امضاهای جداگانه در انتشار قرار دارند. مانیفست زندهٔ به‌روزرسانی برنامه در [اینجا](https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/updates/alpha/latest.json) منتشر شده است.

- **ویندوز ۱۰/۱۱، x64:** [دانلود نصب‌کننده](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_x64-setup.exe.sig)
- **لینوکس x64 (.deb):** [دانلود بستهٔ .deb](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb) · [SHA-256](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sha256) · [امضا](https://github.com/kavianpcx/LANORA/releases/download/v0.3.0-alpha.4/LANORA_0.3.0-alpha.4_amd64.deb.sig)
- [یادداشت انتشار و همهٔ فایل‌ها](https://github.com/kavianpcx/LANORA/releases/tag/v0.3.0-alpha.4)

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
