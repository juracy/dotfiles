#!/usr/bin/env bash
# Read-only snapshot of the machine state to diagnose slowness.
# Usage: bash check.sh   (kills or changes nothing)

set -u
LC_ALL=C
export LC_ALL

section() { printf '\n===== %s =====\n' "$1"; }

section "LOAD / CPUs"
uptime
echo "nproc: $(nproc)"

section "PRESSURE (PSI) — avg10 > ~10 means real contention"
for r in cpu memory io; do
  printf '%-7s ' "$r"; tr '\n' ' ' < /proc/pressure/$r; echo
done

section "MEMORY / SWAP"
free -h

section "TOP CPU NOW (2s sample via top — ps %CPU is a lifetime average)"
top -b -d 2 -n 2 -o %CPU -w 200 | awk '/^top -/{n++} n==2' | sed -n '7,22p'

section "TOP RSS"
ps -eo pid,user,rss,etime,comm --sort=-rss | head -11

section "LARGEST SWAP USAGE PER PROCESS (> 20MB)"
for f in /proc/[0-9]*/status; do
  awk '/^Name/{n=$2} /^Pid/{p=$2} /^VmSwap/{if ($2>20000) print $2" kB", p, n}' "$f" 2>/dev/null
done | sort -rn | head -8

section "PROCESSES IN D STATE (blocked on IO) / ZOMBIES"
ps -eo pid,stat,etime,comm | awk 'NR==1 || $2 ~ /^[DZ]/' | head -15

section "ORIGIN OF TOP-5 BY CPU (container? unit? cmdline)"
top -b -d 2 -n 2 -o %CPU -w 200 | awk '/^top -/{n++} n==2 && /^ *[0-9]+ /{print $1}' | head -5 |
while read -r pid; do
  [ -r /proc/$pid/cmdline ] || continue
  cg=$(grep -oE '(docker|libpod)-[0-9a-f]{12}' /proc/$pid/cgroup 2>/dev/null | head -1)
  cname=""
  if [ -n "$cg" ] && command -v docker >/dev/null; then
    cname=$(docker inspect --format '{{.Name}}' "${cg#*-}" 2>/dev/null | sed 's#^/##')
  fi
  unit=$(grep -oE '[^/]+\.(service|scope)$' /proc/$pid/cgroup 2>/dev/null | head -1)
  printf '%s  container=%s  unit=%s\n    %s\n' "$pid" "${cname:--}" "${unit:--}" \
    "$(tr '\0' ' ' < /proc/$pid/cmdline | cut -c1-180)"
done

if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
  section "DOCKER STATS"
  { printf 'NAME\tCPU%%\tMEM\n'
    docker stats --no-stream --format '{{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}' | sort -t$'\t' -k2 -rn | head -20
  } | column -t -s$'\t'
  section "RUNNING CONTAINERS (look for leftover test containers)"
  docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
fi

if command -v nvidia-smi >/dev/null; then
  section "GPU"
  nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader 2>/dev/null
  nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader 2>/dev/null | head -10 | awk -F', ' '{split($2,a," "); print $1", "a[1]", "$NF}'
fi

section "TEMPERATURE / THROTTLING"
if command -v sensors >/dev/null; then
  sensors 2>/dev/null | grep -E 'Package|Tctl|Tdie|Core 0|edge' | head -5
fi
grep -H . /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null

section "DISK (filesystems > 85%)"
df -h -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null | awk 'NR==1 || ($5+0 > 85 && $6 !~ /^\/tmp\/\.mount_/)'

section "FAILED SYSTEMD UNITS"
systemctl --failed --no-legend 2>/dev/null | head
systemctl --user --failed --no-legend 2>/dev/null | head
