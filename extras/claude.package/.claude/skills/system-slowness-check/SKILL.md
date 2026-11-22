---
name: system-slowness-check
description: Use when the user says the machine/computer is slow, sluggish, "sloggy", lento, travando, engasgando, fan spinning, high load, or asks which process is eating CPU, RAM, swap, IO or GPU on this Linux (Arch/Hyprland) workstation.
---

# Machine slowness check

## Principle

Find **the concrete process** (and who owns it: container, systemd unit, editor, browser) before suggesting
anything. Diagnosis is read-only: **never kill, stop or restart anything unless the user asks** — present the
commands and ask.

## Step 1 — snapshot

```bash
bash ~/.claude/skills/system-slowness-check/scripts/check.sh
```

The script covers: load/nproc, PSI, memory/swap, *current* top CPU (2s sample), top RSS, swap per process, D/Z
states, origin of the top 5 (docker container, unit, cmdline), `docker stats`, GPU, temperature/frequency, full
disks and failed units.

## Step 2 — interpret

| Signal | Reading |
|---|---|
| One process at ~100% for hours/days | One pinned core — the classic cause of "slightly slow". Check its origin. |
| PSI cpu `some avg10` > 10 | CPU really saturated (many processes competing). |
| PSI memory/io `full avg10` > 5 | Thrashing/IO stalling everything. Check swap per process and D states. |
| Swap full but PSI memory ≈ 0 and plenty of RAM available | Cold pages in swap — **not** the cause. |
| High `ps %CPU` but low `top` | `ps` is the process lifetime average; trust the `top` sample. |
| PID with `container=name` | Investigate/act through `docker`, not `kill`. |
| High temperature + current freq << max | Thermal throttling. |

## Step 3 — attribute the cause

For the suspect, find out **why** it consumes, not just that it does:

- Dev servers (Django `runserver`/`runserver_plus`, Werkzeug, nodemon, vite, webpack) at ~100% while idle
  → autoreloader doing *stat polling* (common in containers, scanning `.venv`/`node_modules`).
  Fix: use `watchdog`/inotify, `--reloader-type watchdog`, a longer interval, or `--noreload`.
- `tsserver`, language servers, indexers (baloo, tracker) → large project / recursive watch.
- Browser → `chrome://processes` / task manager to find the tab.
- Several similar containers named `-gw0..gwN`, `test-*` → leftovers from `pytest-xdist`/testcontainers.
- Persistent `D` state process → stuck IO (disk, NFS, FUSE); check `cat /proc/PID/stack` (root) or `wchan`.

Useful commands to dig deeper: `top -H -p PID` (threads), `cat /proc/PID/cgroup`, `readlink /proc/PID/cwd`,
`ps -o ppid= -p PID` (walk up the tree), `docker top NAME`.

## Step 4 — report (format)

Write the report in the user's language.

1. **Main culprit**: process, owner (container/unit/app), usage and for how long.
2. **Why**: the likely mechanism.
3. **Secondary**: smaller items (leftovers, swap, etc.) — and what is *not* a problem.
4. **Suggestions**: immediate relief + definitive fix, with exact commands.
5. Closing question: offer to run the actions (nothing was changed).

## Common mistakes

- Stopping at the process name (`python3`) without finding out it is a specific container/dev server.
- Checking dependencies (e.g. `import watchdog`) with the `python`/`node` on PATH instead of **the same
  interpreter as the process** — use the path from the cmdline (e.g. `/app/.venv/bin/python3`), otherwise the
  venv is ignored and the conclusion is wrong.
- Ignoring explicit flags in the cmdline (e.g. `--reloader-type stat`) — they can cancel the "obvious" fix
  (`watchdog` being installed does not help if the reloader type is pinned to `stat`).
- Blaming a full swap without looking at PSI.
- Using `ps --sort=-pcpu` as "current usage".
- Killing processes/containers on your own.
