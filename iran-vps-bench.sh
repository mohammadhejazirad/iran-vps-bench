#!/usr/bin/env bash
# Iran VPS Bench. All benchmark files are private and disposable.
set -uo pipefail
export LC_ALL=C TZ=UTC
umask 077
VERSION=1.0.0
label=vps disk=$PWD online=1 quick=0 install=1 site='' peer='' rounds=1 gap=0 display=ask check=0
usage() {
cat <<'HELP'
Iran VPS Bench 1.0.0 | bash iran-vps-bench.sh [options]
  --label NAME       Report identifier (ASCII, no spaces)
  --quick            Smaller workloads, fewer requests
  --check            Dependency verification only, including tiny smoke tests
  --no-install       Do not install packages (default: automatic)
  --install          Compatibility flag, already enabled by default
  --offline          Disable both networking and package installation
  --disk DIRECTORY   Place temporary files here (default: current directory)
  --site HOST        GET the homepage of your HTTPS site
  --peer HOST        Authorized iperf3 peer on port 5201 (extra uncapped traffic)
  --repeat N SEC     1..48 rounds with a pause after each except the last
  --cat | --no-cat   Always / never print the report (default: ask on terminal)
  --version | --help
Use an idle machine. Packages persist. Speed payload per round: 144 MiB or 8 MiB
in quick mode. The local TXT report includes IP and route information.
HELP
}
fail() { echo "ERROR: $*" >&2; exit 2; }
((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0]==4 && BASH_VERSINFO[1]>=4))) || fail "Bash 4.4 or newer is required"
[[ $(uname -s) == Linux ]] || fail "Linux is required"
while (($#)); do
    case "$1" in
        --help|-h) usage; exit 0;;
        --version|-V) echo "$VERSION"; exit 0;;
        --check) check=1;;
        --quick) quick=1;;
        --offline) online=0;;
        --install) install=1;;
        --no-install) install=0;;
        --cat) display=yes;;
        --no-cat) display=no;;
        --label|--disk|--peer|--site)
            (($#>=2)) || fail "Missing value for $1"
            case $1 in
                --label) label=$2;; --disk) disk=$2;; --peer) peer=$2;; --site) site=$2;;
            esac
            shift;;
        --repeat) (($#>=3)) || fail "Need N SEC"; rounds=$2; gap=$3; shift 2;;
        *) fail "Unknown option: $1";;
    esac
    shift
done
[[ $label =~ ^[a-zA-Z0-9_-]{1,48}$ ]] || fail "Invalid label"
[[ $rounds =~ ^([1-9]|[1-3][0-9]|4[0-8])$ && $gap =~ ^(0|[1-9][0-9]{0,5})$ ]] || fail "Invalid repeat"
for host in "$site" "$peer"; do
    [[ -z $host || $host =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$ ]] || fail "Expected DNS name or IPv4"
done
if ((!online)); then
    install=0
    [[ -z $site$peer ]] || fail "Network targets conflict with --offline"
fi
unset CDPATH
disk=$(cd -- "$disk" && pwd -P) || fail "Invalid disk directory"
[[ $disk != *:* && $disk != *$'\n'* ]] || fail "Disk directory cannot contain a colon or newline"
work=$(mktemp -d "$disk/.vpsbench.XXXXXXXX") || fail "Cannot create private test directory"
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT TERM HUP
# mktemp suffixes are not portable. Create the report with exclusive creation.
report="$PWD/vps-$label-$(date -u +%Y%m%dT%H%M%SZ)-${work##*.}.txt"
set -C
exec 3>&1 4>&2 >"$report" 2>&1 || fail "Cannot open report"
set +C
progress() { printf '%s\n' "$*" >&3; }
section() { printf '\n### %s | %s\n' "$(date -u +%FT%TZ)" "$*"; progress "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
progress "Iran VPS Bench $VERSION | Report: $report"
echo "BENCH=$VERSION label=$label quick=$quick online=$online rounds=$rounds gap_sec=$gap check=$check"
echo "Private report. IPs, routes and target names may be present."
uname -srmo
if [[ -f /etc/os-release ]]; then grep -E '^(ID|PRETTY_NAME|VERSION_ID)=' /etc/os-release; fi
pm=none
for candidate in apt-get dnf yum zypper pacman apk xbps-install; do
    if have "$candidate"; then pm=$candidate; break; fi
done
section "Preflight | package manager: $pm"
tools=(timeout python3 sysbench fio mpstat vmstat free lsblk lscpu findmnt dmidecode ip)
if ((online)); then
    tools+=(curl ping mtr dig)
    [[ -n $peer ]] && tools+=(iperf3)
fi
package_for() {
    case "$pm:$1" in
        *:timeout) echo coreutils;;
        *:mpstat) echo sysstat;;
        apt-get:vmstat|apt-get:free|zypper:vmstat|zypper:free) echo procps;;
        *:vmstat|*:free) echo procps-ng;;
        *:lsblk|*:lscpu|*:findmnt) echo util-linux;;
        apt-get:ip|apk:ip|pacman:ip|zypper:ip|xbps-install:ip) echo iproute2;;
        *:ip) echo iproute;;
        apt-get:ping) echo iputils-ping;;
        *:ping) echo iputils;;
        apt-get:mtr) echo mtr-tiny;;
        apt-get:dig) echo dnsutils;;
        pacman:dig|xbps-install:dig) echo bind;;
        apk:dig) echo bind-tools;;
        dnf:dig|yum:dig|zypper:dig) echo bind-utils;;
        *:dig) echo bind-tools;;
        pacman:python3) echo python;;
        *) echo "$1";;
    esac
}
package_install() (
    umask 022
    case "$pm" in
        apt-get) "${elevate[@]}" env DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=1 -o DPkg::Lock::Timeout=30 -y --no-install-recommends --no-remove install "$@";;
        dnf|yum) "${elevate[@]}" "$pm" -y install "$@";;
        pacman) "${elevate[@]}" pacman -S --needed --noconfirm "$@";;
        apk) "${elevate[@]}" apk add --no-cache "$@";;
        zypper) "${elevate[@]}" zypper --non-interactive install --no-recommends "$@";;
        xbps-install) "${elevate[@]}" xbps-install -y "$@";;
    esac
)
missing=()
declare -A requested=()
for tool in "${tools[@]}"; do
    if ! have "$tool" || { [[ $tool == fio ]] && have timeout && [[ $(timeout 4 fio --version 2>/dev/null) != fio-* ]]; }; then
        pkg=$(package_for "$tool")
        if [[ -z ${requested[$pkg]:-} ]]; then missing+=("$pkg"); requested[$pkg]=1; fi
    fi
done
if [[ $pm == apk || $pm == xbps-install ]] && have python3 && ! python3 -I -c 'import sqlite3' 2>/dev/null; then
    if [[ $pm == apk ]]; then missing+=(py3-sqlite3); else missing+=(python3-sqlite); fi
fi
if ((online)) && [[ ! -s /etc/ssl/certs/ca-certificates.crt && ! -s /etc/pki/tls/certs/ca-bundle.crt && ! -s /etc/ssl/cert.pem && ! -s /etc/ssl/ca-bundle.pem ]]; then
    missing+=(ca-certificates)
fi
elevate=()
if ((install && ${#missing[@]})); then
    if [[ $pm == none ]]; then
        echo "WARN unsupported package manager. Using installed tools only."
        install=0
    elif ((EUID != 0)); then
        if have sudo && { sudo -n -v 2>/dev/null || { [[ -t 0 ]] && sudo -v >&4 2>&4; }; }; then
            elevate=(sudo -n)
        else
            echo "WARN root or sudo unavailable. Using installed tools only."
            install=0
        fi
    fi
    if ((install)); then
        progress "Installing missing packages: ${missing[*]}"
        echo "REQUESTED ${missing[*]}"
        # Do not copy repository credentials or package manager logs to the report.
        if [[ $pm == apt-get ]]; then
            (umask 022; "${elevate[@]}" apt-get -o Acquire::Retries=1 -o Acquire::http::Timeout=15 update) >"$work/update" 2>&1 || echo "WARN index refresh failed; trying cached indexes"
        fi
        if ! package_install "${missing[@]}" >"$work/install" 2>&1; then
            echo "WARN batch install failed; retrying individually"
            for pkg in "${missing[@]}"; do
                package_install "$pkg" >"$work/install" 2>&1 || echo "WARN package_failed=$pkg"
            done
        fi
        hash -r
        if [[ $pm == apk || $pm == xbps-install ]]; then
            if ! python3 -I -c 'import sqlite3' 2>/dev/null; then
                sqlpkg=py3-sqlite3
                [[ $pm == xbps-install ]] && sqlpkg=python3-sqlite
                package_install "$sqlpkg" >"$work/install" 2>&1 || echo "WARN package_failed=$sqlpkg"
            fi
        fi
    fi
fi
# Use a common timeout syntax across GNU and BusyBox implementations.
bounded() {
    local seconds=$1
    shift
    if have timeout; then timeout -k 4 "$seconds" "$@"; else return 125; fi
}
smoke() {
    case "$1" in
        timeout) timeout -k 1 3 true;;
        python3) bounded 8 python3 -I -c 'import sys,ctypes,sqlite3,json,statistics,subprocess,ipaddress,zlib; assert sys.version_info >= (3,6); print(sys.version); sqlite3.connect(":memory:").execute("select 1")';;
        sysbench) bounded 7 sysbench cpu --threads=1 --events=5 --time=1 run &&
                  bounded 7 sysbench memory --memory-total-size=2M --time=1 run;;
        fio) [[ $(bounded 5 fio --version) == fio-* ]] &&
             bounded 15 fio --name=probe --filename="$work/probe" --size=1M --rw=write --bs=4k --ioengine=sync --output-format=json;;
        mpstat) bounded 5 mpstat 1 1;;
        vmstat) bounded 5 vmstat 1 1;;
        free) bounded 5 free -h;;
        lsblk) bounded 5 lsblk -d;;
        lscpu) bounded 5 lscpu;;
        findmnt) bounded 5 findmnt -T "$work";;
        dmidecode) bounded 6 dmidecode -t 17;;
        ip) bounded 5 ip link show lo;;
        curl) bounded 5 curl -q --version | grep -qw https;;
        ping) bounded 5 ping -c 1 127.0.0.1;;
        mtr) bounded 8 mtr -n -r -c 1 127.0.0.1;;
        dig) bounded 6 dig +tries=1 +time=3 +short cloud.ir;;
        iperf3) bounded 6 iperf3 --version;;
    esac
}
declare -A ok=()
for tool in "${tools[@]}"; do
    ok[$tool]=0
    if ! have "$tool"; then
        echo "SKIP missing=$tool package=$(package_for "$tool")"
    elif smoke "$tool" >"$work/probe.log" 2>&1; then
        echo "PASS tool=$tool"
        ok[$tool]=1
    else
        echo "WARN selftest_failed=$tool rc=$?"
    fi
done
if ((online)) && [[ ${ok[python3]} == 1 ]]; then
    if bounded 5 python3 -I -c 'import ssl; assert ssl.create_default_context().get_ca_certs()'; then
        echo "PASS CA trust store loaded"
    else echo "WARN could not load CA roots"; fi
fi
rm -f -- "$work/probe" "$work/probe.log"
if ((online)) && [[ -n $peer ]]; then progress "Warning: peer tests generate additional uncapped traffic."; fi
run() {
    local rc=0
    if [[ ${ok[$1]:-1} == 0 ]]; then echo "SKIP unavailable=$1"; return 1; fi
    bounded 40 "$@" || rc=$?
    if ((rc)); then echo "WARN command=$1 exit=$rc"; return 1; fi
}
finish() {
    local answer='' status=0
    echo "END $(date -u +%FT%TZ)"
    exec 1>&3 2>&4
    if grep -Eq '^(SKIP|WARN)' "$report"; then
        echo "Partial coverage. Review warnings and skipped tests:"
        grep -E '^(SKIP|WARN)' "$report" | sort -u | head -25
        status=1
    fi
    echo "Saved: $report"
    if [[ $display == ask && -t 0 && -t 1 ]]; then
        read -r -p "Display the TXT report with cat now? [y/N] " answer || :
        [[ $answer =~ ^[Yy]([Ee][Ss])?$ ]] && display=yes
    fi
    if [[ $display == yes ]]; then cat "$report"; fi
    exit "$status"
}
if ((check)); then finish; fi
if [[ -z $peer && $online == 1 ]]; then echo "INFO no peer specified, no point-to-point throughput test"; fi
if [[ ${ok[timeout]} != 1 ]]; then echo "SKIP no working timeout; cannot safely run workloads"; finish; fi
for tool in python3 sysbench fio curl; do
    if [[ ${ok[$tool]:-0} == 1 ]]; then bounded 5 "$tool" --version | head -1; fi
done
if have php; then bounded 5 php -n -v | head -1; fi

section Inventory
if [[ ${ok[lscpu]} == 0 && -r /proc/cpuinfo ]]; then
    grep -Em1 '^(model name|Hardware|Processor)' /proc/cpuinfo
fi
if have systemd-detect-virt; then systemd-detect-virt || :; fi
run lscpu | grep -Ev 'Vulnerability|Flags:|Features:'
threads=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)
[[ $threads =~ ^[1-9][0-9]*$ ]] || threads=1
echo "usable_threads=$threads"
run free -h
for item in cpu.max memory.max memory.swap.max; do
 if [[ -r /sys/fs/cgroup/$item ]]; then echo "$item=$(cat /sys/fs/cgroup/$item)"; fi
done
echo "DMI is guest-reported only. Physical DDR generation, ECC and frequency generally UNKNOWN."
if [[ ${ok[dmidecode]} == 1 ]]; then
 bounded 6 dmidecode -t 17 | grep -E '^\s*(Size|Type|Speed|Configured Memory Speed|Data Width|Total Width):' | head -60 || echo "DMI unavailable"
else echo 'SKIP DMI: need root and dmidecode'; fi
run lsblk -d -o NAME,SIZE,ROTA,TYPE,MODEL,LOG-SEC,PHY-SEC | grep -v '^loop' | head -40
echo "Virtual disks do not prove physical SSD/NVMe type"
run findmnt -no FSTYPE,MAJ:MIN -T "$work"
df -Pk "$work" | awk 'END{print "disk_KiB total",$2,"used",$3,"available",$4,"usage",$5}'
df -Pi "$work" | awk 'END{print "inodes total",$2,"used",$3,"available",$4}'
run ip -brief link | awk '{print $1,$2}' | head -16
run ip -o link | awk '/mtu/{print $2,"mtu",$5}' | head -16
if ((quick)); then dur=2; mb=64; else dur=10; mb=1024; fi
((threads>32)) && threads=32
snapshot(){
 uptime
 grep -E '^(MemAvailable|SwapFree|Dirty|Cached|Committed_AS):' /proc/meminfo
 for f in /proc/pressure/{cpu,memory,io} /sys/fs/cgroup/cpu.stat; do
 if [[ -r $f ]]; then echo "$f"; cat "$f"; fi; done
 awk 'NR>2{print $1,"rx_bytes",$2,"rx_err",$4,"rx_drop",$5,"tx_bytes",$10,"tx_err",$12,"tx_drop",$13}' /proc/net/dev | head -15
}
for ((round=1;round<=rounds;round++)); do
 section "ROUND $round baseline"
 snapshot
 run vmstat 1 3
 section "CPU single and parallel (max 32) + steal"
 if [[ ${ok[sysbench]} == 1 ]]; then
 for t in 1 "$threads"; do
 echo "CPU threads=$t"
 mon=''
 if [[ ${ok[mpstat]} == 1 ]]; then
    timeout -k 4 30 mpstat 1 "$dur" >"$work/mp" 2>&1 & mon=$!
 fi
 run sysbench cpu --threads="$t" --cpu-max-prime=20000 --time="$dur" run
 if [[ -n $mon ]]; then
    wait "$mon" || echo "WARN mpstat failed"
    cat "$work/mp"
 fi
 done
 section "RAM sysbench 1MiB block (cache sensitive)"
 for op in read write; do
 run sysbench memory --threads=1 --time="$dur" --memory-block-size=1M --memory-total-size=100000G --memory-oper="$op" run
 done
 else echo "SKIP sysbench unavailable"; fi
 section "RAM copy, CPU fallback, compression and synthetic SQL"
 fs=$(findmnt -no FSTYPE -T "$work" 2>/dev/null || stat -f -c %T "$work" 2>/dev/null || echo unknown)
 if [[ ${ok[python3]} == 1 ]]; then
 bounded 90 python3 -I - "$work" "$quick" "${ok[sysbench]}" "$threads" "${ok[fio]}" "$fs" <<'PY'
import ctypes as c,time,sys,zlib,os,statistics,tempfile,shutil
clock=time.perf_counter
q=int(sys.argv[2])
def stats(k,a):
    a=sorted(a)
    print(k,'n',len(a),'median',round(statistics.median(a),4),'p95',round(a[int(.95*(len(a)-1))],4),'max',round(max(a),4))
# Integer-loop fallback is comparable only with the same Python workload.
if sys.argv[3]=='0':
    from concurrent.futures import ProcessPoolExecutor
    def job(seconds):
        start=clock(); n=0; v=1
        while clock()-start<seconds:
            for _ in range(5000): v=(v*1664525+1013904223)&0xffffffff
            n+=5000
        return n
    for count in sorted({1,min(8,int(sys.argv[4]))}):
        start=clock()
        with ProcessPoolExecutor(max_workers=count) as pool:
            total=sum(pool.map(job,[1 if q else 3]*count))
        print('FALLBACK Python integer workers',count,'iterations_s',round(total/(clock()-start)))
avail=int(next((x.split()[1] for x in open('/proc/meminfo') if x.startswith('MemAvailable:')),0))*1024
try: avail=min(avail,int(open('/sys/fs/cgroup/memory.max').read())-int(open('/sys/fs/cgroup/memory.current').read()))
except (ValueError,OSError):pass
n=(16 if q else 128)*1048576
if avail>4*n:
    a,b=c.create_string_buffer(n),c.create_string_buffer(n)
    speeds=[]
    for i in range(5 if q else 24):
        t=clock();c.memmove(a,b,n);speeds.append(n/1048576/(clock()-t))
    print('copy_size_MiB',n//1048576);stats('memcpy_MiB_s',speeds)
    del a,b
else: print('SKIP memcpy low available memory')
data=b'product:12345678'*65536
t=clock();i=0
while clock()-t<(0.3 if q else 3): zlib.compress(data,6);i+=1
print('zlib_MiB_s',round(i/(clock()-t),2))
import sqlite3
if shutil.disk_usage(sys.argv[1]).free<64*1048576:
    print('SKIP SQL: low disk space');sys.exit()
fd,p=tempfile.mkstemp(dir=sys.argv[1]);os.close(fd)
db=sqlite3.connect(p)
db.execute('pragma journal_mode=WAL');db.execute('pragma synchronous=FULL')
db.execute('create table products(id integer primary key, price integer, name text)')
db.executemany('insert into products values(?,?,?)',((i,i*11,'product'+str(i)) for i in range(10000)));db.commit()
t=clock()
for i in range(20000):db.execute('select * from products where id=?',((i*7919)%10000,)).fetchone()
print('SQLite',sqlite3.sqlite_version,'cached_selects_s',round(20000/(clock()-t)))
a=[]
for i in range(20 if q else 200):
    t=clock();db.execute('update products set price=price+1 where id=?',(i,));db.commit();a.append((clock()-t)*1000)
stats('SQLite_WAL_FULL_commit_ms',a)
db.close();os.remove(p)
if sys.argv[5]=='0' and sys.argv[6] not in ('tmpfs','ramfs','unknown') and shutil.disk_usage(sys.argv[1]).free>256*1048576:
    # File-backed and buffered. Do not compare this result with direct fio I/O.
    with tempfile.TemporaryFile(dir=sys.argv[1]) as f:
        block=os.urandom(1048576);size=8 if q else 64
        start=clock()
        for _ in range(size):f.write(block)
        f.flush();os.fsync(f.fileno())
        print('FALLBACK buffered_write_plus_fsync_MiB_s',round(size/(clock()-start),2))
PY
 rc=$?
 if ((rc)); then echo "WARN local_python_exit=$rc"; fi
 else echo "SKIP local Python tests"; fi
 if have php; then
 run php -n -r '$a=array_fill(0,100,["product"=>42,"price"=>1000]);$t=microtime(true);for($i=0;$i<20000;$i++){json_decode(json_encode($a),true);}echo "PHP_JSON_roundtrips_s=".round(20000/(microtime(true)-$t)).PHP_EOL;'
 fi
 section "Disk direct IO, temporary file size=${mb}MiB"
 avail_kib=$(df -Pk "$work" | awk 'END{print $4}')
 if [[ ${ok[fio]} != 1 ]]; then echo "SKIP disk: fio not usable"
 elif [[ ! $avail_kib =~ ^[0-9]+$ ]] || ((avail_kib < (mb+1024)*1024)); then echo "SKIP disk: insufficient or unknown free space"
 elif [[ $fs == tmpfs || $fs == ramfs || $fs == unknown ]]; then echo "SKIP disk: filesystem $fs"
 else
 engine=libaio
 if ! bounded 10 fio --name=direct --filename="$work/io" --size=1M --rw=write --direct=1 --ioengine=libaio >"$work/direct" 2>&1; then
    echo "WARN libaio unavailable, trying synchronous direct IO at depth 1"
    engine=sync
 fi
 echo "disk_engine=$engine filesystem=$fs"
 for test in write read randread randwrite randrw; do
 bs=4k; depth=1
 case $test in write|read) bs=1M; depth=8;; randrw) depth=16;; esac
 [[ $engine == sync ]] && depth=1
 echo "fio $test bs=$bs depth=$depth 70% reads for mixed"
 bounded 90 fio --name="$test" --filename="$work/io" --size="${mb}M" --direct=1 --ioengine="$engine" --rw="$test" --rwmixread=70 --bs="$bs" --iodepth="$depth" --numjobs=1 --runtime="$dur" --group_reporting --eta=never --percentile_list=50:95:99:99.9 --output-format=json >"$work/fio.json"
 rc=$?
 if [[ ${ok[python3]} == 1 ]]; then
 bounded 10 python3 -I - "$work/fio.json" <<'PY'
import sys,json
try:
    j=json.load(open(sys.argv[1]))['jobs'][0]
    if j['error']: raise ValueError(j['error'])
    if not j['read']['io_bytes'] and not j['write']['io_bytes']: raise ValueError('zero bytes')
    for op in ['read','write']:
        x=j[op]
        if x['io_bytes']:
            print(op,'MiB_s',round(x['bw']/1024,2),'IOPS',round(x['iops'],1),'runtime_ms',x['runtime'],'clat_us_mean',round(x['clat_ns']['mean']/1000,2),'clat_us_percentiles',{k:round(v/1000,2) for k,v in x['clat_ns'].get('percentile',{}).items()})
except Exception as e:print('WARN fio JSON',e);sys.exit(1)
PY
 parse_rc=$?
 if ((parse_rc)); then echo "WARN fio_parse=$parse_rc"; fi
 else cat "$work/fio.json"; fi
 if ((rc)); then echo "WARN fio exit=$rc"; break; fi
 done
 rm -f -- "$work/io"
 fi
 if ((online)); then
 section "Network: egress, ASN, DNS, HTTP and transfer"
 if [[ ${ok[python3]} == 1 && ${ok[curl]} == 1 ]]; then
 bounded 850 python3 -I -u - "$site" "$quick" <<'PY'
import os,sys,subprocess as sp,statistics,json,ipaddress,shutil,tempfile
site=sys.argv[1];q=int(sys.argv[2])
def call(args,limit=35):
    try:
        r=sp.run(args,stdout=sp.PIPE,stderr=sp.DEVNULL,timeout=limit)
        return r.returncode,r.stdout.decode('utf8','replace')
    except (OSError,sp.TimeoutExpired):return 127,''
def curl(*a):
    return call(['curl','-q','--noproxy','*','-s','--connect-timeout','4','--max-time','25','--proto','=https',*a])
for ver,urls in [(4,['api.ipify.org','ipv4.icanhazip.com']),(6,['api6.ipify.org','ipv6.icanhazip.com'])]:
    for h in urls:
        rc,s=curl('-'+str(ver),'-f','--max-filesize','512','https://'+h)
        try:
            ip=ipaddress.ip_address(s.strip())
            if ip.version!=ver or rc:continue
        except ValueError:continue
        print('Egress IPv',ver,str(ip))
        for url,keys in [('https://ipinfo.io/'+str(ip)+'/json',['org','city','region','country','timezone']),('https://ipwho.is/'+str(ip),['isp','org','asn','domain'])]:
            try:
                rc,s=curl('-f','--max-filesize','32768',url)
                d=json.loads(s);d=d.get('connection',d)
                if not d.get('org') and not d.get('asn'):continue
                if rc:continue
                print('IP metadata (approximate)',json.dumps({k:d.get(k) for k in keys}));break
            except Exception:pass
        else:print('WARN ASN lookup unavailable')
        break
    else:print('WARN IPv',ver,'lookup failed')
if shutil.which('dig'):
    for h in ['cloud.ir','github.com','repo.packagist.org']:
        for _ in range(2):
            rc,s=call(['dig','+tries=1','+time=3','+noall','+comments','+stats',h])
            print('DNS',h,rc,' '.join(l for l in s.splitlines() if 'status:' in l or 'Query time' in l))
else:print('SKIP dig unavailable')
hosts=['cloud.ir','www.shatel.ir','respina.net','www.digikala.com','www.zarinpal.com','liara.ir','github.com','api.github.com','ghcr.io/v2/','registry-1.docker.io/v2/','repo.packagist.org/packages.json','registry.npmjs.org','getcomposer.org','archive.ubuntu.com']
for h,is_get in [(v,v.endswith('/v2/')) for v in hosts]+([(site,True)] if site else []):
    a=[]
    for _ in range((3 if q else 12) if h==site else (1 if q else 3)):
        rc,s=curl('-o','/dev/null','--max-filesize','2097152','--max-time','8','-w','%{http_code} %{remote_ip} %{time_namelookup} %{time_connect} %{time_appconnect} %{time_starttransfer} %{time_total} %{size_download}',*([] if is_get else ['-I']),'https://'+h)
        print('GET' if is_get else 'HEAD',h,'curl_rc',rc,'HTTP IP DNS TCP TLS TTFB TOTAL(seconds cumulative) bytes:',s)
        if rc:print('WARN HTTP transport',h,'curl_rc',rc)
        elif s.startswith(('403','429','5')):print('WARN HTTP response',h,s[:3])
        elif s.startswith('2') and len(s.split())>=7:a.append(float(s.split()[5])*1000)
        if rc and h!=site:break
    if not a: print('INFO no 2xx samples',h,'check redirects, authentication or errors')
    if a:print(h,'2xx_count',len(a),'median_TTFB_ms',round(statistics.median(a),2),'max_ms',round(max(a),2))
print('Cloudflare HTTPS single stream, payload Mbps including setup; not guaranteed international route',flush=True)
for op in ['download','upload']:
    size=(4 if q else (32 if op=='download' else 16))*1048576
    rates=[]
    with tempfile.TemporaryFile() as f:
        if op=='upload':
            for _ in range(size//1048576):f.write(os.urandom(1048576))
            f.flush()
        for i in range(1 if q else 3):
            f.seek(0)
            args=['curl','-q','--noproxy','*','-s','-o','/dev/null','--connect-timeout','5','--max-time','25','--max-filesize',str(size),'-w','%{http_code} %{remote_ip} %{size_download} %{size_upload} %{time_total}']
            if op=='download':args+=['https://speed.cloudflare.com/__down?bytes='+str(size)]
            else:args+=['-H','Content-Type: application/octet-stream','-H','Expect:','--data-binary','@-','https://speed.cloudflare.com/__up']
            try:
                r=sp.run(args,stdin=f,stdout=sp.PIPE,timeout=30)
                s=r.stdout.decode();print(op,'rc',r.returncode,'status ip down_B up_B seconds',s,flush=True)
                status,ip,d,u,t=s.split()
                if r.returncode or not status.startswith('2') or int(d if op=='download' else u)!=size:continue
                rates.append(round(size*8/float(t)/1e6,2))
            except Exception:continue
    if len(rates)!=(1 if q else 3):print('WARN incomplete',op,'samples',len(rates))
    print(op,'Mbps',rates,'median',statistics.median(rates) if rates else 'UNAVAILABLE',flush=True)
PY
 rc=$?
 if ((rc)); then echo "WARN network_python_exit=$rc"; fi
 else echo "SKIP HTTPS measurements require working Python and curl"; fi
 section "IPv4 latency/loss and routes"
 for dest in cloud.ir www.shatel.ir respina.net 1.1.1.1 github.com "$site"; do
 [[ -n $dest ]] || continue
 run ping -4 -n -q -c "$((quick ? 4 : 15))" -i 0.3 -W 2 "$dest"
 done
 if ((!quick)); then
 for dest in cloud.ir github.com "$site"; do
 [[ -n $dest ]] || continue
 echo "route $dest"; run mtr -4 -n -r -w -c 5 "$dest"
 done
 fi
 if [[ -n $peer ]]; then
 section "iperf3 peer=$peer"
 run iperf3 -c "$peer" -P 4 -t "$dur"
 run iperf3 -c "$peer" -P 4 -t "$dur" -R
 fi
 fi
 section "End of round"
 snapshot
 if ((round<rounds)); then sleep "$gap"; fi
done
finish
