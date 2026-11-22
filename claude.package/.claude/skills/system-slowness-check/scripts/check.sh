#!/usr/bin/env bash
# Snapshot read-only do estado da máquina para diagnosticar lentidão.
# Uso: bash check.sh   (não mata nem altera nada)

set -u
LC_ALL=C
export LC_ALL

section() { printf '\n===== %s =====\n' "$1"; }

section "LOAD / CPUs"
uptime
echo "nproc: $(nproc)"

section "PRESSURE (PSI) — avg10 > ~10 indica contenção real"
for r in cpu memory io; do
  printf '%-7s ' "$r"; tr '\n' ' ' < /proc/pressure/$r; echo
done

section "MEMÓRIA / SWAP"
free -h

section "TOP CPU AGORA (amostra de 2s via top — ps %CPU é média da vida do processo)"
top -b -d 2 -n 2 -o %CPU -w 200 | awk '/^top -/{n++} n==2' | sed -n '7,22p'

section "TOP RSS"
ps -eo pid,user,rss,etime,comm --sort=-rss | head -11

section "MAIOR USO DE SWAP POR PROCESSO (> 20MB)"
for f in /proc/[0-9]*/status; do
  awk '/^Name/{n=$2} /^Pid/{p=$2} /^VmSwap/{if ($2>20000) print $2" kB", p, n}' "$f" 2>/dev/null
done | sort -rn | head -8

section "PROCESSOS EM ESTADO D (bloqueados em IO) / ZUMBIS"
ps -eo pid,stat,etime,comm | awk 'NR==1 || $2 ~ /^[DZ]/' | head -15

section "ORIGEM DOS TOP-5 POR CPU (container? cwd? cmdline)"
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
  section "CONTAINERS RODANDO (procure sobras de testes)"
  docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
fi

if command -v nvidia-smi >/dev/null; then
  section "GPU"
  nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu --format=csv,noheader 2>/dev/null
  nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader 2>/dev/null | head -10 | awk -F', ' '{split($2,a," "); print $1", "a[1]", "$NF}'
fi

section "TEMPERATURA / THROTTLING"
if command -v sensors >/dev/null; then
  sensors 2>/dev/null | grep -E 'Package|Tctl|Tdie|Core 0|edge' | head -5
fi
grep -H . /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null

section "DISCO (sistemas de arquivos > 85%)"
df -h -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null | awk 'NR==1 || ($5+0 > 85 && $6 !~ /^\/tmp\/\.mount_/)'

section "UNITS SYSTEMD FALHANDO"
systemctl --failed --no-legend 2>/dev/null | head
systemctl --user --failed --no-legend 2>/dev/null | head
