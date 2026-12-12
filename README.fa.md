<p align="center"><img src="https://raw.githubusercontent.com/kavianpcx/LANORA/release/0.2.x/apps/desktop/src-tauri/icons/icon.png" alt="نشان برنامهٔ LANORA" width="128"></p>
<p align="center"><a href="README.md">English</a> · <a href="README.fa.md">فارسی</a></p>

# LANORA

![تصویر واقعی لانورا هنگام اجرای نخست در لینوکس](docs/screenshots/linux-first-launch.png)

*تصویر واقعی از تست اجرای دسکتاپ لینوکس در یکی از نسخه‌های آلفای قبلی است. ظاهر نسخهٔ فعلی ویندوز ممکن است متفاوت باشد.*

**به شبکهٔ بازی دوستان وصل شو، آی‌پی مجازی میزبان را بفرست و بازی کن.**

LANORA برنامه‌ای متن‌باز و خودمیزبان برای بازی‌هایی است که از LAN پشتیبانی می‌کنند. یک نفر سرور را روی VPS لینوکس اجرا می‌کند. بازیکنان برنامهٔ دسکتاپ را نصب و نشانی سرور را وارد می‌کنند. برنامه فقط وقتی رمز بازیکن را می‌پرسد که آن سرور رمز بخواهد. حساب کاربری یا سرویس میزبانی‌شدهٔ LANORA وجود ندارد.

> **نسخهٔ فعلی: <code dir="ltr">0.3.0-alpha.4</code> (پیش‌انتشار آزمایشی).** این به‌روزرسانی مشکل خواندن IP مجازی از EasyTier را در برنامهٔ دسکتاپ رفع می‌کند. نصاب منتشرشده روی ویندوز آزمایشی IP مجازی گرفت و همان IP روی آداپتور ویندوز تأیید شد. نصب بستهٔ Debian و تست فرمان‌های VPS و API هم پاس شد. برای این اصلاح لازم نیست سرور فعلی را دوباره راه‌اندازی یا نصب کنید. فایل‌ها checksum و امضای به‌روزرسانی Tauri دارند. اگر `v0.2.0-alpha.8` یا قدیمی‌تر دارید، نصاب جدید را دستی دانلود کنید. بازی بین دو ویندوز روی اینترنت عمومی و کشف خودکار LAN در بازی‌های مشخص هنوز تأیید نشده است.
>
> **هشدار دسترسی:** در سرور بدون رمز، هر کسی که بتواند به سرور دسترسی پیدا کند می‌تواند درخواست عضویت بدهد. تغییر سیاست رمز، نشست‌های API را باطل و هویت شبکه را عوض می‌کند؛ اما نمی‌تواند کلاینت تغییریافته‌ای را که هنوز از شبکهٔ قدیمی EasyTier استفاده می‌کند مجبور به قطع کند. پس از تغییر سیاست از همه بخواهید کامل قطع شوند و دوباره وصل شوند.

[![CI](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/ci.yml) [![ساخت برنامه](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml/badge.svg?branch=release/0.2.x)](https://github.com/kavianpcx/LANORA/actions/workflows/windows.yml) [![مجوز MIT](https://img.shields.io/badge/license-MIT-4355DB)](LICENSE) [![آخرین آلفا](https://img.shields.io/github/v/release/kavianpcx/LANORA?include_prereleases&label=alpha)](https://github.com/kavianpcx/LANORA/releases)

> **سورس انتشار:** برای راه‌اندازی سرور سازگار با نسخهٔ منتشرشده از [`release/0.2.x`](https://github.com/kavianpcx/LANORA/tree/release/0.2.x) استفاده کنید. شاخهٔ پیش‌فرض `main` مسیر جداگانهٔ توسعه است و مسیرهای API شبکهٔ مشترک نسخهٔ منتشرشده را ندارد.

## راه‌اندازی سرور LANORA

هر دو دستور را روی VPS لینوکسی با همان حساب کاربری اجرا کنید. Git، OpenSSL، curl، Docker Engine و افزونه‌های Compose و Buildx لازم‌اند. مطمئن شوید همین کاربر اجازهٔ اجرای Docker را دارد. [پیش‌نیازهای VPS](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SELF_HOSTING.md#1-prepare-the-vps)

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

از هر پوشه‌ای اجرا کنید؛ مقصد پیش‌فرض `$HOME/LANORA` است. فقط نسخهٔ همان مخزن روی شاخهٔ درست و بدون تغییر محلی به‌روزرسانی می‌شود. پوشهٔ دیگر یا تغییرات محلی بازنویسی نمی‌شوند. اگر LANORA را جای دیگری نصب کرده‌اید، پیش از هر دو مرحله با `export LANORA_DIR=/absolute/path/to/your/LANORA` همان مسیر کامل را تعیین کنید. پوشه یا داده‌ها را جابه‌جا نکنید و نسخهٔ دوم نسازید. [راهنمای نصب موجود](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SELF_HOSTING.md#updating-an-existing-installation)

**۲. اجرای سرور**

```bash
LANORA_SHOW_PLAYER_PASSWORD=1 bash "${LANORA_DIR:-$HOME/LANORA}/scripts/setup-server.sh"
```

IP عمومی یا دامنه را بدون `https://` وارد کنید. در نصب تازه **yes** را بزنید تا رمز دلخواهتان را انتخاب کنید (حداقل ۱۲ نویسه). بار اول رمز دیده می‌شود تا بتوانید کپی‌اش کنید؛ تأیید رمز پنهان است. از ترمینال خصوصی و بدون ضبط صفحه استفاده کنید، یا `LANORA_SHOW_PLAYER_PASSWORD=1` را حذف کنید تا هر دو ورودی پنهان باشند. با **no**، هر کسی که به سرور دسترسی شبکه‌ای دارد می‌تواند بدون رمز وصل شود. Enter به‌تنهایی چیزی را انتخاب نمی‌کند. راه‌اندازی دوبارهٔ نصب موجود، تنظیم دسترسی و داده‌ها را حفظ می‌کند.

- **HTTPS پیش‌فرض:** پورت‌های TCP ۸۰ و ۴۴۳ روی VPS باید آزاد و از اینترنت قابل‌دسترسی باشند. اگر `TCP 80 or 443 is already in use` دیدید، نصب‌کننده هیچ‌کدام از سرویس‌های دیگر را تغییر نداده است.
- **HTTPS با پورت دلخواه:** [یک پورت آزاد انتخاب کنید](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SELF_HOSTING.md#custom-https-port). این حالت به Compose نسخهٔ ۲٫۲۴٫۴ یا جدیدتر و گواهی معتبر برای همان IP یا دامنه نیاز دارد. گزینه‌های راهنما را به همان مسیر دستور مرحلهٔ ۲ اضافه کنید. ۸۴۴۳ فقط مثال است؛ پورت‌های ۸۰ و ۴۴۳ در این حالت لازم نیستند.
- **بازی از اینترنت:** رلهٔ EasyTier همچنان به TCP و UDP پورت ۱۱۰۱۰ نیاز دارد. بعد از راه‌اندازی، نشانی کامل **Player address** یا **Players connect to** را همراه پورت (اگر دارد) کپی کنید و در برنامه وارد کنید. بالا آمدن محلی سرور به‌تنهایی باز بودن فایروال، درستی TLS یا دسترسی به رله از اینترنت را تأیید نمی‌کند.

**اگر خطا دیدید:** خطای Docker، Compose یا Buildx یا نداشتن مجوز را برای همان حساب VPS رفع کنید. اگر بعد از `LANORA containers started` خطای `HTTPS was not verified` دیده شد، گواهی، پورت و گزارش Caddy را بررسی کنید؛ ممکن است کانتینرها از قبل بالا آمده باشند. فایل `.env` و والیوم‌های Docker را حذف نکنید.

[راهنمای راه‌اندازی و رفع خطا](https://github.com/kavianpcx/LANORA/blob/release/0.2.x/docs/SELF_HOSTING.md)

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
