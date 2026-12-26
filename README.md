# Iran VPS Bench · 1.0.0

**[English](#english) · [راهنمای فارسی](#persian)**

<a id="english"></a>

## English

Compare Linux VPS plans under the same workload. One Bash script produces a private TXT report with hardware observations, performance samples, UTC timestamps, tool checks and missing measurements. The network targets include Iranian sites and common deployment services.

### First run

Download into a trusted, writable directory on an idle VPS. Review the script before granting root access. Existing installations can skip the download.

```bash
curl -fL https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-bench/main/iran-vps-bench.sh -o iran-vps-bench.sh
bash iran-vps-bench.sh --version
less iran-vps-bench.sh
sudo bash iran-vps-bench.sh --label server-a
```

If you are already root, omit `sudo`. You can also run as an ordinary user. The installer will try sudo for missing packages, while some hardware information may require running the whole script as root. No installation flag is necessary.

The report is saved in the current directory with mode `0600`. In an interactive terminal, answer **y** to display the report with `cat`. Enter or **n** keeps it private. Without a terminal the script saves the report without prompting.

### Examples

```bash
# Install and check dependencies without a full workload
sudo bash iran-vps-bench.sh --check

# Short run without package changes
bash iran-vps-bench.sh --quick --no-install --label trial

# No external traffic or installation
bash iran-vps-bench.sh --offline --disk /var/tmp --label local

# Six rounds, four hours between the end of one and the start of the next
sudo bash iran-vps-bench.sh --label server-a --repeat 6 14400 --no-cat

# Optional HTTPS homepage and authorized iperf3 peer
bash iran-vps-bench.sh --site example.org --peer 192.0.2.10 --cat
```

Replace the example hosts with your own. For peer tests, run `iperf3 -s` on a second machine and restrict TCP 5201 to the client IP. Stop the listener after testing. Keep the same peer for every provider. Peer mode attempts both directions with four streams and can transfer **several GiB**. It does not configure the peer or firewall.

| Option | Behavior |
|---|---|
| `--label NAME` | ASCII letters, digits, hyphens or underscores, up to 48 characters |
| `--quick` | Shorter CPU and disk tests, smaller samples, no route tracing |
| `--check` | Dependency probes including a tiny write, local checks and a DNS query when online |
| `--no-install` / `--install` | Disable or enable automatic installation |
| `--offline` | Disable network probes and installation, incompatible with site and peer |
| `--disk DIR` | Existing writable directory for local workload files |
| `--site HOST` | Public HTTPS homepage, GET only, no path or credentials |
| `--peer HOST` | Authorized iperf3 server, DNS name or IPv4 |
| `--repeat N SEC` | 1–48 rounds, pause in seconds after each except the last |
| `--cat` / `--no-cat` | Override the final question |
| `--help` / `--version` | Usage or version |

### Compatibility and diagnostics

Start with Linux, Bash 4.4+, standard shell utilities, awk, grep, mktemp and /proc. Minimal images such as Alpine may require Bash first. Full measurements also require Python 3.6+ with SQLite, ctypes and SSL. The installer detects **apt-get, dnf, yum, zypper, pacman, apk or xbps-install**. It uses configured repositories only. Package names and availability vary. No third-party repositories are added. Installed packages persist and distribution package scripts may configure services. Use `--no-install` on managed hosts. PHP is tested only if already present. iperf3 is requested only for peer mode.

Missing packages are requested together and retried individually on failure. The script probes the actual executables after installation. Examples include a CPU and memory smoke test, a small fio job, Python imports and SQLite, loopback ping and mtr, HTTPS capability and a CA check. Restricted containers, immutable distributions and unavailable packages can produce partial reports. Review `PASS`, `WARN`, `SKIP` and `FALLBACK`. Exit codes are 0 for completion without flagged warnings, 1 for partial results, 2 for invalid input or setup errors and 130 for interruption. A warning can simply mean that IPv6 was unavailable.

### Reading the report

- **CPU and RAM** — Compare sysbench single-thread and parallel runs (up to 32 workers), steal time, cgroup counters, memory copy and compression. A Python integer loop can substitute for missing sysbench. Guest DMI may hide DDR generation, ECC and actual clock speeds.
- **Storage** — fio uses private files, direct I/O, sequential 1 MiB and random 4 KiB tests, including a 70/30 mixed workload. Check throughput, IOPS, completion latency percentiles, engine and queue depth together. Allow more than 2 GiB free for a full run. Each job ends at the file size or runtime limit. A buffered write with fsync is a separate fallback. Physical NVMe cannot be inferred from a virtual disk label.
- **Application** — SQLite WAL commits and cached reads are synthetic. Optional PHP JSON throughput does not predict actual Laravel or MySQL response times.
- **Network** — Check public egress IP and approximate ASN, DNS, IPv4 loss, route samples and cumulative HTTPS timings. HTTP redirects and authentication challenges need context. ICMP filtering can look like packet loss. A registry response does not prove that an image pull works.
- **Traffic and privacy** — Cloudflare uses one HTTPS stream with 144 MiB of planned payload per full round or 8 MiB in quick mode, plus probes, downloads and optional peer traffic. It measures a specific route. Iranian site timings do not measure domestic bandwidth. IP and metadata services include ipify, icanhazip, ipinfo and ipwho.is. Online endpoints see the source IP. The report itself is never uploaded. Remove IPs and route information before sharing publicly.
- Compare the same version, options, guest load, filesystem and time windows. Avoid running on a busy production machine. Compare repeated samples and separate fallback results from native results.

---

<a id="persian"></a>

## راهنمای فارسی

این اسکریپت برای مقایسه‌ی سرورهای مجازی لینوکسی با شرایط یکسان نوشته شده است. هر اجرا یک گزارش متنی شامل مشخصات قابل مشاهده، نتایج آزمون‌ها، زمان UTC و علت اجرا نشدن هر بخش ایجاد می‌کند. متن اسکریپت و پیام‌های ترمینال انگلیسی هستند.

### شروع کار

در یک پوشه‌ی مطمئن و قابل نوشتن روی سرور کم‌بار، فایل را دریافت و پیش از اجرای آن با دسترسی ریشه بررسی کنید.

```bash
curl -fL https://raw.githubusercontent.com/mohammadhejazirad/iran-vps-bench/main/iran-vps-bench.sh -o iran-vps-bench.sh
bash iran-vps-bench.sh --version
less iran-vps-bench.sh
sudo bash iran-vps-bench.sh --label server-a
```

اگر با کاربر ریشه وارد شده‌اید، دستور آخر را بدون `sudo` اجرا کنید. نصب خودکار به‌صورت پیش‌فرض فعال است. اگر دسترسی نصب وجود نداشته باشد، بخش‌های قابل اجرا ادامه پیدا می‌کنند. برای هر سرور یک نام انگلیسی متفاوت انتخاب کنید.

گزارش با دسترسی `0600` در پوشه‌ی جاری ذخیره می‌شود. در پایان اجرای تعاملی با پاسخ `y` محتوای فایل با `cat` نمایش داده می‌شود. پاسخ `n` یا زدن Enter فقط فایل را نگه می‌دارد. اجرای غیرتعاملی منتظر پاسخ نمی‌ماند.

### فرمان‌های پرکاربرد

```bash
sudo bash iran-vps-bench.sh --check
bash iran-vps-bench.sh --quick --no-install --label trial
bash iran-vps-bench.sh --offline --disk /var/tmp
sudo bash iran-vps-bench.sh --label server-a --repeat 6 14400 --no-cat
bash iran-vps-bench.sh --site example.org --peer 192.0.2.10 --cat
```

| گزینه | کاربرد |
|---|---|
| `--check` | نصب و بررسی ابزارها با آزمون‌های کوچک، شامل نوشتن فایل موقت و در حالت آنلاین بررسی DNS |
| `--quick` | اجرای کوتاه با نمونه‌های کوچک‌تر و بدون بررسی مسیرهای دور |
| `--no-install` | جلوگیری از نصب بسته‌ها |
| `--offline` | غیرفعال کردن نصب و تمام تست‌های اینترنتی |
| `--disk DIR` | انتخاب پوشه‌ی موجود برای فایل‌های موقت آزمون |
| `--label NAME` | نام سرور با حروف انگلیسی، عدد، خط تیره یا زیرخط، حداکثر ۴۸ نویسه |
| `--site HOST` | بررسی صفحه‌ی اصلی دامنه‌ی خودتان با HTTPS، بدون مسیر و اطلاعات ورود |
| `--peer HOST` | بررسی رفت و برگشت پهنای باند با سرور دوم مجاز |
| `--repeat N SEC` | ۱ تا ۴۸ دور با فاصله‌ی مشخص به ثانیه از پایان هر دور تا شروع دور بعد |
| `--cat` و `--no-cat` | نمایش یا عدم نمایش گزارش بدون پرسش |
| `--help` و `--version` | راهنما و شماره نسخه |

برای بررسی سرعت داخل ایران، یک سرور دوم ثابت داخل ایران انتخاب کنید. روی سرور دوم `iperf3 -s` را اجرا کنید. دسترسی پورت TCP شماره ۵۲۰۱ را فقط برای IP سرور آزمایش‌شونده مجاز کنید و در پایان سرویس آزمایشی را ببندید. آدرس‌های نمونه را با مقصدهای خودتان جایگزین کنید. آزمون چهار اتصال موازی در هر جهت دارد و می‌تواند چندین گیگابایت ترافیک مصرف کند.

### سازگاری و محدودیت‌ها

- وجود لینوکس، Bash نسخه‌ی ۴٫۴ به بالا و ابزارهای پایه‌ی خط فرمان لازم است. بعضی نسخه‌های حداقلی مانند Alpine ابتدا به نصب Bash نیاز دارند. برای تمام آزمون‌ها Python 3.6 یا بالاتر به همراه SQLite، ctypes و SSL لازم است.
- نصب خودکار برای مدیران بسته‌ی `apt-get`، `dnf`، `yum`، `zypper`، `pacman`، `apk` و `xbps-install` طراحی شده است. پوشش به نسخه و مخازن فعال سیستم بستگی دارد. مخزن جدید اضافه نمی‌شود. بسته‌ها پس از اجرا نصب می‌مانند و نصب آن‌ها ممکن است سرویس‌های سیستمی را پیکربندی کند. PHP فقط در صورت وجود بررسی می‌شود.
- اگر نصب گروهی شکست بخورد، نصب جداگانه امتحان می‌شود. سپس ابزارها بررسی می‌شوند. در گزارش، `PASS` به معنی موفقیت بررسی ابزار، `WARN` هشدار، `SKIP` بخش اجرا نشده و `FALLBACK` روش جایگزین است. کد خروج ۰ پایان بدون هشدار ثبت‌شده، ۱ گزارش همراه هشدار یا پوشش ناقص، ۲ مشکل ورودی یا آماده‌سازی و ۱۳۰ توقف اجراست.
- آزمون کامل دیسک به بیش از ۲ گیگابایت فضای آزاد نیاز دارد. مقادیر حافظه، تعداد هسته‌ها و نوع دیسک اطلاعات قابل مشاهده از ماشین مجازی هستند. تشخیص نسل واقعی DDR و نوع دیسک فیزیکی همیشه ممکن نیست. نتیجه‌ی جایگزین پایتون را جدا از نتایج sysbench و fio مقایسه کنید.
- آزمون تراکنش SQLite و پردازش JSON در PHP برای مقایسه‌ی اولیه است. سرعت واقعی فروشگاه، MySQL و لاراول به کد و داده‌های پروژه نیز بستگی دارد.
- هر دور کامل حدود ۱۴۴ مگابایت دودویی و حالت سریع ۸ مگابایت دودویی داده‌ی آزمون سرعت Cloudflare دارد. دریافت بسته‌ها، درخواست‌های جانبی و ترافیک سرور دوم جدا هستند. پینگ سایت‌های ایرانی معیار سرعت انتقال داده داخل کشور نیست.
- گزارش خودکار جایی بارگذاری نمی‌شود. مقصدهای آنلاین IP سرور را می‌بینند. سرویس‌های استعلام IP و شبکه شامل ipify، icanhazip، ipinfo و ipwho.is هستند. قبل از انتشار عمومی، اطلاعات IP و مسیرها را حذف کنید.
- برای مقایسه‌ی معتبر، نسخه، گزینه‌ها، مسیر دیسک، میزان بار و ساعت آزمایش را تا حد امکان یکسان نگه دارید. اجرای کامل می‌تواند به‌طور موقت سرعت سایت فعال را کاهش دهد.
