# Apps travando após suspensão: fence perdido no driver NVIDIA

Investigação de 2026-11-11. Mudanças aplicadas no commit `0309588`.

## Resumo

Depois de algumas suspensões, um app que usa a GPU NVIDIA fica travado: o **Chrome** continua desenhando mas
ignora teclado e mouse, e o **kitty** fica girando a 100% de CPU, às vezes por alguns minutos, às vezes para
sempre. A causa é um **bug do driver NVIDIA**: ao entrar em suspensão, ele perde um fence de sincronização
(registra no kernel `Failed to register auto-value-update on pre-wait value for sync FD semaphore surface`), e o
app que tinha um quadro pendente naquele momento fica esperando para sempre. O app atingido é aleatório.

Não existe correção nem contorno confiável do lado do Hyprland, do Chrome ou do kitty. Aplicamos uma mitigação
parcial e uma notificação de recuperação. A solução definitiva é a NVIDIA corrigir o driver ou a tela deixar de
passar pela NVIDIA (Intel como GPU primária).

## Ambiente

| Item | Valor |
|---|---|
| Hardware | Dell, Intel Iris Xe (`card1`/`renderD128`) + NVIDIA RTX 3050 Laptop (`card2`/`renderD129`) |
| BIOS | **dGPU NVIDIA como primária** (escolha antiga por problemas com a Intel como principal) |
| Kernel | `linux 7.2.11-arch1-1` |
| Driver | `nvidia-open-dkms 615.78.08` |
| Parâmetros NVIDIA | `UseKernelSuspendNotifiers=1`, `PreserveVideoMemoryAllocations=2`, `DynamicPowerManagement=2` (RTD3), `TemporaryFilePath=/var/tmp` |
| Serviços `nvidia-suspend/resume/hibernate` | desabilitados (correto no modo de kernel suspend notifiers) |
| systemd | `10-nvidia-no-freeze-session.conf` (do `nvidia-utils`): `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false` |
| Compositor | Hyprland 0.57.x, config em Lua, NVIDIA como `primary drm`, explicit sync sempre ligado |
| Shell | Dux Shell 2.1.2 (antigo DankMaterialShell, `dms`) |
| Suspensão | `s2idle`, `HandleLidSwitch=suspend` |
| Chrome | 157, `--ozone-platform=wayland`, renderizando na NVIDIA |

## Sintomas

**Chrome** (pior caso):
- Todas as janelas param de responder a teclado e mouse, inclusive janelas novas.
- O processo está vivo: janelas novas abertas por comando externo **renderizam**, e pedidos de fechar vindos do
  Hyprland **funcionam**. Só o input é descartado.
- Não se recupera sozinho.

**kitty**:
- A janela congela; a thread principal fica a 100% de CPU em espaço de usuário, com zero syscalls.
- Às vezes volta depois de alguns minutos, às vezes não volta.

**Logseq** (Electron) e outros apps funcionaram normalmente nas mesmas suspensões: só trava quem tinha um quadro
em andamento no instante da suspensão.

## Evidências

### O erro do kernel coincide com os travamentos

```
kernel: [drm:__nv_drm_semsurf_wait_fence_work_cb [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100]
        Failed to register auto-value-update on pre-wait value for sync FD semaphore surface
```

| Suspensão | Como entrou | Erro `semsurf` | Resultado |
|---|---|---|---|
| 3 suspensões por idle | idle de 1 h, tela já apagada | não | ok |
| Uso normal (dia 1) | tampa fechada com o Chrome em uso | sim | Chrome travado até ser encerrado |
| Uso normal (dia 2) | tampa fechada com o Chrome em uso | sim | Chrome travado até ser encerrado |
| Teste 1 | tampa fechada, vídeo tocando | não | ok |
| Teste 2 | tampa fechada | **sim** | — |
| Teste 3+ | tampa fechada | **sim** | Chrome ok (3 testes), **kitty travado** |

O erro aparece de 1 a 2 s depois de `PM: suspend entry`, ou seja, durante a suspensão dos dispositivos.

### Chrome: vivo, mas descarta input

Medido com o Chrome travado:

- A thread principal estava em `poll` e não em deadlock (180 trocas de contexto em 3 s).
- A fila do socket Wayland do Chrome estava vazia (`Recv-Q=0`): ele lia todos os eventos.
- `Ctrl+T` sintético (`hl.dsp.send_shortcut`) e teclado virtual (`wtype`) foram ignorados.
- `hl.dsp.window.close` fechou a janela de teste: eventos Wayland eram processados normalmente.
- Matar só o GPU process (`--type=gpu-process`) recriou o processo, mas **não** destravou o input.
- `SIGTERM` no processo principal encerrou tudo de forma ordenada em 2 s.

### kitty: girando sobre um semáforo que nunca muda

Em 3 s: user `+299` ticks (100%), sys `+0`, trocas de contexto voluntárias `+0`, com 81 mapeamentos e 20 fds da
NVIDIA abertos. É o padrão do driver OpenGL da NVIDIA esperando um fence: lê um valor de semáforo em memória
mapeada até ele mudar. Quem deveria mudar o valor é exatamente o "auto-value-update" que o kernel diz ter falhado.

## Hipóteses descartadas

| Hipótese | Por que foi descartada |
|---|---|
| Troca de quadros entre GPUs (Chrome na NVIDIA, Hyprland na Intel) | O log do Hyprland mostra `card2 (nvidia-drm) becomes primary drm` |
| Superfície congelada por acquire point de explicit sync | Janelas novas também não recebiam input, mas renderizavam |
| GPU process do Chrome em deadlock | Recriar o GPU process não resolveu |
| Keyring travando a thread principal | O keyring estava desbloqueado, e a thread principal estava respondendo |
| `wl_seat`/input do Hyprland perdido no resume | O Logseq funcionava, e o Chrome processava outros eventos Wayland |
| Fechar a tampa com a tela acesa | Apagar a tela antes de suspender não impediu o erro no teste 2 |

## Causa raiz

Bug conhecido do driver NVIDIA, sem correção até a data desta investigação. Pelos relatos, ao suspender, o
callback que registra o auto-update do semáforo é rejeitado porque a GPU já está suspendendo. O driver loga o
erro e **descarta o pedido sem tentar de novo**. Quem esperava aquele fence (o compositor ou o próprio app) fica
esperando para sempre.

- Relatado em vários ramos: 565, 570, 580, 590, 615. Um usuário diz que voltar para o 610.57.04 não resolveu.
- O Hyprland fechou um relato parecido como "not planned".
- Pista não confirmada: o lock screen (aqui o do Dux Shell, com relógio animado) é um cliente que está desenhando
  justamente no momento da suspensão.

## O que foi aplicado

Commit `0309588`:

1. **Idle e lock consolidados no Dux Shell.** O hypridle e o Dux faziam as mesmas coisas em paralelo, e cada
   lock disparava dois lock screens (o `hyprlock` e o do Dux) mais uma corrida no `pidof hyprlock ||`.
   - `hypridle.conf` ficou só com o caminho da suspensão: `before_sleep_cmd` apaga a tela e depois chama
     `loginctl lock-session` (lock do Dux). `inhibit_sleep = 3` segura a suspensão até o lock ser confirmado.
     Há um listener vazio porque o hypridle reclama de `No rules configured` sem nenhum.
   - Dux Shell: `lockBeforeSuspend = false`; `batteryMonitorTimeout = 600` e `batterySuspendTimeout = 3600`
     (antes era o hypridle que apagava a tela e suspendia na bateria).
2. **`dpms` corrigido.** `hyprctl dispatch dpms on/off` falhava desde a migração da config do Hyprland para Lua
   (`')' expected near 'on'`). Agora é `hyprctl dispatch 'hl.dsp.dpms({action="on"})'`.
3. **`~/.local/bin/nvidia-resume-check`**, chamado pelo `after_sleep_cmd`:
   - sai em silêncio se o erro `semsurf` não ocorreu na última suspensão;
   - senão, espera 15 s e procura processos com `/dev/nvidia*` aberto que estejam a ≥80% de CPU em espaço de
     usuário sem nenhuma troca de contexto voluntária;
   - mostra uma notificação crítica com a lista e os botões **Encerrar travados** (`SIGKILL` só nos listados) e
     **Reiniciar Chrome** (`SIGTERM` ordenado e reabertura com `--restore-last-session`);
   - nunca mata nada sozinho: kittys com abas sem tmux ficam por conta do usuário.
   - Limitação: o travamento do Chrome não gira CPU, então ele não aparece na lista. Por isso o botão do Chrome
     é sempre oferecido.

Apagar a tela antes de suspender **reduz** a janela do problema, mas **não evita** (teste 2).

## Recuperação manual

| App | Como recuperar |
|---|---|
| Chrome | `pkill -TERM -xo chrome` e reabrir: a sessão é salva, ao contrário do `kill -9` |
| kitty | `kill -9 <pid>` (não atende `SIGTERM`, porque o laço não volta ao event loop); a sessão tmux sobrevive |
| Outros | Identificar com o próprio `nvidia-resume-check` ou pelo padrão 100% user / 0 syscalls |

## Pendências e questões em aberto

- **Lock extra na suspensão:** no fechamento da tampa, a sessão é travada antes do `sleep 1` do
  `before_sleep_cmd`. Não é o `lockBeforeSuspend` do Dux (confirmado `false` em tempo de execução). A origem não
  foi identificada.
- **Log do Chrome:** `--enable-logging=stderr --vmodule=*/ui/ozone/platform/wayland/*=1` foi usado
  temporariamente no `~/.config/chrome-flags.conf` (arquivo pessoal) e não produziu nenhuma linha de Wayland.
  Removido depois que a causa foi atribuída ao driver.
- **`hyprlock.conf`** não é mais usado e tem um `source = colors.conf` quebrado.
- **`chrome-flags.conf.sample`** ainda tem `--ozone-platform=x11`, enquanto o arquivo real usa Wayland.
- O Dux Shell agora define os tempos na tomada: lock em 3 min, tela apagada em 30 min, suspensão em 1h30 (antes,
  pelo hypridle, eram 2 min / 10 min / 1 h).

## Próximos passos

1. **Testar a Intel como GPU primária na BIOS.** O bug está no caminho de exibição e sync do `nvidia-drm`. Com a
   Intel na tela, a NVIDIA fica só para offload. Ponto de atenção: Netflix/Widevine, que já tem wrapper próprio
   (`netflix-chrome`, X11 e perfil separado).
2. **Reportar à NVIDIA** com estes dados, principalmente o padrão "erro de auto-value-update na entrada da
   suspensão" mais "cliente EGL a 100% em espaço de usuário sem syscalls".
3. **Acompanhar** novas versões do driver e remover a mitigação quando corrigido.

## Referências

- [NVIDIA Forums: [BUG] Failed to register auto-value-update on pre-wait value for sync FD semaphore surface](https://forums.developer.nvidia.com/t/bug-failed-to-register-auto-value-update-on-pre-wait-value-for-sync-fd-semaphore-surface/387548)
- [NVIDIA Forums: 580.178.04: sync-FD auto-update rejected before NVKMS resume completes](https://forums.developer.nvidia.com/t/580-178-04-sync-fd-auto-update-rejected-before-nvkms-resume-completes/385523)
- [NVIDIA Forums: EGL clients wedge in libnvidia-eglcore or lose their context after S3 resume](https://forums.developer.nvidia.com/t/80-178-04-wayland-egl-clients-wedge-in-libnvidia-eglcore-or-lose-their-context-14-s-after-s3-resume-kde-plasmashell-firefox/384806)
- [NVIDIA/open-gpu-kernel-modules #1167: Display freezes shortly after resuming from suspend](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1167)
- [hyprwm/Hyprland #16356: Compositor IPC dead after s2idle resume](https://github.com/hyprwm/Hyprland/issues/16356)
- [hypridle v0.1.8 `Hypridle.cpp`](https://github.com/hyprwm/hypridle/blob/v0.1.8/src/core/Hypridle.cpp): `before_sleep_cmd` é disparado sem espera; `inhibit_sleep = 3` libera o inibidor só com o lock confirmado
