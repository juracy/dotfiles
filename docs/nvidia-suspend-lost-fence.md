# Apps hanging after suspend: lost fence in the NVIDIA driver

Investigation from 2026-11-11. Changes applied in commit `0309588`.

## Summary

After some suspends, an app that uses the NVIDIA GPU hangs: **Chrome** keeps drawing but ignores keyboard and
mouse, and **kitty** spins at 100% CPU, sometimes for a few minutes, sometimes forever. The cause is an **NVIDIA
driver bug**: while entering suspend it loses a synchronization fence (the kernel logs `Failed to register
auto-value-update on pre-wait value for sync FD semaphore surface`), and the app that had a frame pending at that
moment waits forever. Which app gets hit is random.

There is no reliable fix or workaround on the Hyprland, Chrome or kitty side. We applied a partial mitigation and a
recovery notification. The definitive fix is NVIDIA fixing the driver, or the display no longer going through the
NVIDIA GPU (Intel as the primary GPU).

## Environment

| Item | Value |
|---|---|
| Hardware | Dell, Intel Iris Xe (`card1`/`renderD128`) + NVIDIA RTX 3050 Laptop (`card2`/`renderD129`) |
| BIOS | **NVIDIA dGPU as primary** (an old choice due to problems with Intel as primary) |
| Kernel | `linux 7.2.11-arch1-1` |
| Driver | `nvidia-open-dkms 615.78.08` |
| NVIDIA parameters | `UseKernelSuspendNotifiers=1`, `PreserveVideoMemoryAllocations=2`, `DynamicPowerManagement=2` (RTD3), `TemporaryFilePath=/var/tmp` |
| `nvidia-suspend/resume/hibernate` services | disabled (correct in kernel suspend notifiers mode) |
| systemd | `10-nvidia-no-freeze-session.conf` (from `nvidia-utils`): `SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false` |
| Compositor | Hyprland 0.57.x, Lua config, NVIDIA as `primary drm`, explicit sync always on |
| Shell | Dux Shell 2.1.2 (formerly DankMaterialShell, `dms`) |
| Suspend | `s2idle`, `HandleLidSwitch=suspend` |
| Chrome | 157, `--ozone-platform=wayland`, rendering on the NVIDIA GPU |

## Symptoms

**Chrome** (worst case):
- Every window stops responding to keyboard and mouse, including new windows.
- The process is alive: new windows opened by an external command **render**, and close requests coming from
  Hyprland **work**. Only input is dropped.
- It does not recover on its own.

**kitty**:
- The window freezes; the main thread sits at 100% CPU in user space, with zero syscalls.
- Sometimes it comes back after a few minutes, sometimes it does not.

**Logseq** (Electron) and other apps worked normally across the same suspends: only whoever had a frame in flight
at the moment of suspend hangs.

## Evidence

### The kernel error matches the hangs

```
kernel: [drm:__nv_drm_semsurf_wait_fence_work_cb [nvidia_drm]] *ERROR* [nvidia-drm] [GPU ID 0x00000100]
        Failed to register auto-value-update on pre-wait value for sync FD semaphore surface
```

| Suspend | How it started | `semsurf` error | Result |
|---|---|---|---|
| 3 idle suspends | 1 h idle, screen already off | no | ok |
| Normal use (day 1) | lid closed with Chrome in use | yes | Chrome hung until killed |
| Normal use (day 2) | lid closed with Chrome in use | yes | Chrome hung until killed |
| Test 1 | lid closed, video playing | no | ok |
| Test 2 | lid closed | **yes** | — |
| Test 3+ | lid closed | **yes** | Chrome ok (3 tests), **kitty hung** |

The error shows up 1 to 2 s after `PM: suspend entry`, that is, while devices are being suspended.

### Chrome: alive, but dropping input

Measured with Chrome hung:

- The main thread was in `poll`, not deadlocked (180 context switches in 3 s).
- Chrome's Wayland socket queue was empty (`Recv-Q=0`): it was reading every event.
- A synthetic `Ctrl+T` (`hl.dsp.send_shortcut`) and a virtual keyboard (`wtype`) were ignored.
- `hl.dsp.window.close` closed the test window: Wayland events were being processed normally.
- Killing only the GPU process (`--type=gpu-process`) recreated the process, but did **not** unblock input.
- `SIGTERM` on the main process shut everything down cleanly in 2 s.

### kitty: spinning on a semaphore that never changes

In 3 s: user `+299` ticks (100%), sys `+0`, voluntary context switches `+0`, with 81 NVIDIA mappings and 20 NVIDIA
fds open. This is the pattern of the NVIDIA OpenGL driver waiting on a fence: it reads a semaphore value in mapped
memory until it changes. What should change the value is exactly the "auto-value-update" the kernel says failed.

## Discarded hypotheses

| Hypothesis | Why it was discarded |
|---|---|
| Frame handoff between GPUs (Chrome on NVIDIA, Hyprland on Intel) | The Hyprland log shows `card2 (nvidia-drm) becomes primary drm` |
| Surface frozen by an explicit sync acquire point | New windows did not get input either, but they rendered |
| Chrome GPU process deadlocked | Recreating the GPU process did not help |
| Keyring blocking the main thread | The keyring was unlocked, and the main thread was responsive |
| Hyprland `wl_seat`/input lost on resume | Logseq worked, and Chrome was processing other Wayland events |
| Closing the lid with the screen on | Turning the screen off before suspending did not prevent the error in test 2 |

## Root cause

A known NVIDIA driver bug, with no fix as of this investigation. According to reports, on suspend the callback
that registers the semaphore auto-update is rejected because the GPU is already suspending. The driver logs the
error and **drops the request without retrying**. Whoever was waiting on that fence (the compositor or the app
itself) waits forever.

- Reported across several branches: 565, 570, 580, 590, 615. One user says going back to 610.57.04 did not help.
- Hyprland closed a similar report as "not planned".
- Unconfirmed lead: the lock screen (here Dux Shell's, with an animated clock) is a client that is drawing right at
  the moment of suspend.

## What was applied

Commit `0309588`:

1. **Idle and lock consolidated in Dux Shell.** hypridle and Dux were doing the same things in parallel, and each
   lock fired two lock screens (`hyprlock` and Dux's) plus a race in `pidof hyprlock ||`.
   - `hypridle.conf` now only handles the suspend path: `before_sleep_cmd` turns the screen off and then calls
     `loginctl lock-session` (Dux lock). `inhibit_sleep = 3` holds suspend until the lock is confirmed.
     There is an empty listener because hypridle complains about `No rules configured` without one.
   - Dux Shell: `lockBeforeSuspend = false`; `batteryMonitorTimeout = 600` and `batterySuspendTimeout = 3600`
     (hypridle used to turn the screen off and suspend on battery).
2. **`dpms` fixed.** `hyprctl dispatch dpms on/off` had been failing since the Hyprland config moved to Lua
   (`')' expected near 'on'`). It is now `hyprctl dispatch 'hl.dsp.dpms({action="on"})'`.
3. **`~/.local/bin/nvidia-resume-check`**, called from `after_sleep_cmd`:
   - exits silently if the `semsurf` error did not happen on the last suspend;
   - otherwise waits 15 s and looks for processes with `/dev/nvidia*` open at ≥80% user-space CPU with no voluntary
     context switches;
   - shows a critical notification with the list and the **Kill hung apps** buttons (`SIGKILL` only on the listed
     ones) and **Restart Chrome** (clean `SIGTERM` and reopen with `--restore-last-session`);
   - never kills anything on its own: kittys with tabs outside tmux are left to the user.
   - Limitation: the Chrome hang does not spin the CPU, so it does not show up in the list. That is why the Chrome
     button is always offered.

Turning the screen off before suspending **reduces** the problem window, but **does not prevent** it (test 2).

## Manual recovery

| App | How to recover |
|---|---|
| Chrome | `pkill -TERM -xo chrome` and reopen: the session is saved, unlike with `kill -9` |
| kitty | `kill -9 <pid>` (it ignores `SIGTERM` because the loop never returns to the event loop); the tmux session survives |
| Others | Identify them with `nvidia-resume-check` itself or by the 100% user / 0 syscalls pattern |

## Open issues and questions

- **Extra lock on suspend (resolved):** `home/dot-config/hypr/hypr.d/76-keybindings-multimedia.lua` bound
  `Lid Switch` to `dms ipc call lock lock` alongside `suspend`, locking the session before `hypridle`'s
  `before_sleep_cmd` could blank the displays. Removed the duplicate lock bind while keeping `suspend`
  (needed because `logind` defaults to `HandleLidSwitchDocked=ignore` with an external monitor connected).
- **NVIDIA `620.xx` `Flip event timeout` on resume:** Starting with `620.70.06` (also seen on `620.73.04` and
  `620.85.02`), `nvidia-drm` logs `Flip event timeout on head 0/1` + `WARNING: nv_flip == NULL` on DPMS/resume,
  blocking 3 s per display head (6 s on dual-head, exceeding `hyprctl`'s 5 s IPC timeout). Mitigated by
  enabling `key_press_enables_dpms`, `mouse_move_enables_dpms`, and `allow_session_lock_restore` in
  `hyprland.lua`, retrying DPMS wake and DMS recovery in `~/.local/bin/hypr-resume-wake`, and supervising DMS
  via `dms.service` (`Restart=on-failure`).
- **Chrome logging:** `--enable-logging=stderr --vmodule=*/ui/ozone/platform/wayland/*=1` was temporarily added to
  `~/.config/chrome-flags.conf` (personal file) and produced no Wayland lines at all. Removed once the cause was
  attributed to the driver.
- **`hyprlock.conf`** is no longer used and has a broken `source = colors.conf`.
- **`chrome-flags.conf.sample`** still has `--ozone-platform=x11`, while the real file uses Wayland.
- Dux Shell now sets the AC timeouts: lock at 3 min, screen off at 30 min, suspend at 1h30 (previously, via
  hypridle, they were 2 min / 10 min / 1 h).

## Next steps

1. **Try Intel as the primary GPU in the BIOS.** The bug is in the `nvidia-drm` display and sync path. With Intel
   driving the display, NVIDIA is only used for offload. Watch out for Netflix/Widevine, which already has its own
   wrapper (the `netflix-chrome` extra: X11 and a separate profile).
2. **Report to NVIDIA** with this data, especially the pattern "auto-value-update error on suspend entry" plus "EGL
   client at 100% user space with no syscalls".
3. **Track** new driver releases and remove the mitigation once fixed.

## References

- [NVIDIA Forums: [BUG] Failed to register auto-value-update on pre-wait value for sync FD semaphore surface](https://forums.developer.nvidia.com/t/bug-failed-to-register-auto-value-update-on-pre-wait-value-for-sync-fd-semaphore-surface/387548)
- [NVIDIA Forums: 580.178.04: sync-FD auto-update rejected before NVKMS resume completes](https://forums.developer.nvidia.com/t/580-178-04-sync-fd-auto-update-rejected-before-nvkms-resume-completes/385523)
- [NVIDIA Forums: EGL clients wedge in libnvidia-eglcore or lose their context after S3 resume](https://forums.developer.nvidia.com/t/80-178-04-wayland-egl-clients-wedge-in-libnvidia-eglcore-or-lose-their-context-14-s-after-s3-resume-kde-plasmashell-firefox/384806)
- [NVIDIA/open-gpu-kernel-modules #1167: Display freezes shortly after resuming from suspend](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1167)
- [hyprwm/Hyprland #16356: Compositor IPC dead after s2idle resume](https://github.com/hyprwm/Hyprland/issues/16356)
- [hypridle v0.1.8 `Hypridle.cpp`](https://github.com/hyprwm/hypridle/blob/v0.1.8/src/core/Hypridle.cpp): `before_sleep_cmd` fires without waiting; `inhibit_sleep = 3` only releases the inhibitor once the lock is confirmed
