-- Keybindings
-- Locking is handled by hypridle's before_sleep_cmd (dpms off -> sleep 1 -> lock-session) so displays
-- blank before the lock screen starts drawing. Keep suspend here because logind ignores lid close when
-- an external monitor is connected (HandleLidSwitchDocked=ignore).
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd(suspend), { locked = true })
