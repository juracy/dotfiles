---
name: system-slowness-check
description: Use when the user says the machine/computer is slow, sluggish, "sloggy", lento, travando, engasgando, fan spinning, high load, or asks which process is eating CPU, RAM, swap, IO or GPU on this Linux (Arch/Hyprland) workstation.
---

# Checagem de lentidão da máquina

## Princípio

Achar **o processo concreto** (e quem é o dono dele: container, unit systemd, editor, navegador)
antes de sugerir qualquer coisa. Diagnóstico é read-only: **nunca mate, pare ou reinicie nada sem
o usuário pedir** — apresente os comandos e pergunte.

## Passo 1 — snapshot

```bash
bash ~/.claude/skills/system-slowness-check/scripts/check.sh
```

O script cobre: load/nproc, PSI, memória/swap, top CPU *atual* (amostra de 2s), top RSS, swap
por processo, estados D/Z, origem dos top-5 (container docker, unit, cmdline), `docker stats`,
GPU, temperatura/frequência, discos cheios e units falhando.

## Passo 2 — interpretar

| Sinal | Leitura |
|---|---|
| Um processo ~100% por horas/dias | Um núcleo travado — causa clássica de "levemente lento". Veja a origem. |
| PSI cpu `some avg10` > 10 | CPU realmente saturada (muitos processos competindo). |
| PSI memory/io `full avg10` > 5 | Thrashing/IO travando tudo. Cheque swap por processo e estados D. |
| Swap cheio mas PSI memory ≈ 0 e RAM disponível alta | Páginas frias no swap — **não** é a causa. |
| `ps %CPU` alto mas `top` baixo | `ps` é média da vida do processo; confie na amostra do `top`. |
| PID com `container=nome` | Investigue/atue via `docker`, não via `kill`. |
| Temperatura alta + freq atual << máx | Throttling térmico. |

## Passo 3 — atribuir a causa

Para o suspeito, descubra **por que** ele consome, não só que consome:

- Dev servers (Django `runserver`/`runserver_plus`, Werkzeug, nodemon, vite, webpack) a ~100% ociosos
  → autoreloader fazendo *stat polling* (comum em container, varrendo `.venv`/`node_modules`).
  Correção: instalar `watchdog`/usar inotify, `--reloader-type watchdog`, aumentar intervalo ou `--noreload`.
- `tsserver`, language servers, indexadores (baloo, tracker) → projeto grande / watch recursivo.
- Navegador → `chrome://processes` / task manager para achar a aba.
- Vários containers parecidos com nomes `-gw0..gwN`, `test-*` → sobras de `pytest-xdist`/testcontainers.
- Processo em `D` persistente → IO travado (disco, NFS, FUSE); veja `cat /proc/PID/stack` (root) ou `wchan`.

Comandos úteis para aprofundar: `top -H -p PID` (threads), `cat /proc/PID/cgroup`,
`readlink /proc/PID/cwd`, `ps -o ppid= -p PID` (subir na árvore), `docker top NOME`.

## Passo 4 — relatório (formato)

1. **Culpado principal**: processo, dono (container/unit/app), consumo e há quanto tempo.
2. **Por quê**: o mecanismo provável.
3. **Secundários**: itens menores (sobras, swap, etc.) — e o que *não* é problema.
4. **Sugestões**: alívio imediato + correção definitiva, com os comandos exatos.
5. Pergunta final: oferecer executar as ações (nada foi alterado).

## Erros comuns

- Parar no nome do processo (`python3`) sem descobrir que é um container/dev server específico.
- Checar dependências (ex.: `import watchdog`) com o `python`/`node` do PATH em vez do **mesmo
  interpretador do processo** — use o caminho da cmdline (ex.: `/app/.venv/bin/python3`), senão a venv
  é ignorada e a conclusão sai errada.
- Ignorar flags explícitas na cmdline (ex.: `--reloader-type stat`) — elas podem anular a correção
  "óbvia" (o `watchdog` estar instalado não adianta se o tipo de reloader foi fixado em `stat`).
- Culpar o swap cheio sem olhar PSI.
- Usar `ps --sort=-pcpu` como "uso atual".
- Matar processos/containers por conta própria.
