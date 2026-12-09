#!/bin/bash

# Base desktop support (export session env before launching shell and daemons)
dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE
systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE

# DMS is supervised by dms.service (Restart=on-failure) when enabled; fall back to launching it directly.
if ! systemctl --user is-enabled --quiet dms.service 2>/dev/null; then
    dms run &
fi

# Wait for DMS IPC before changing the wallpaper so it doesn't race on startup
(
    for _ in $(seq 1 30); do
        if dms ipc call wallpaper getFor 0 >/dev/null 2>&1; then
            ~/.local/bin/wallpaper-changer.sh
            break
        fi
        sleep 1
    done
) &

nm-applet --indicator &

# Cosmic settings daemon (portal)
cosmic-settings-daemon &

# Clipboard control
wl-paste --type text --watch cliphist store &
wl-paste --type image --watch cliphist store &

# Auth agents
# systemctl --user start hyprpolkitagent
# /usr/lib/polkit-gnome/polkit-kde-authentication-agent-1 &
# /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 &

# HyprCursor
if [ -n "$HYPRCURSOR_THEME" ] && [ -n "$HYPRCURSOR_SIZE" ]; then
    hyprctl setcursor "$HYPRCURSOR_THEME" "$HYPRCURSOR_SIZE"
fi
