# AGENTS.md

This file provides guidance to coding agents working in this repository.

## What this is

Juracy Filho's personal dotfiles, managed with GNU Stow. There is no build/compile step — the repo *is* the
configuration; changes take effect once (re-)stowed into `$HOME`, or immediately for tools that hot-reload
their config (Hyprland, zsh, kitty, etc.).

## Repository layout — Stow packages

Packages use GNU Stow's `--dotfiles` mode (requires GNU Stow >= 2.4): leading `dot-` prefixes on files and
directories are translated to `.` when stowed into `$HOME`, so `home/dot-config/hypr/...` stows to
`~/.config/hypr/...` while staying visible to tools like `rg` and `fd` by default.

- `home/` — single core package mirroring `$HOME`:
  - `dot-config/` — `~/.config/*` for most apps (Hyprland, DankMaterialShell, kitty, zed, rofi, yazi, tmux, etc.)
  - `dot-local/` — `~/.local/*` (scripts in `bin/`, zsh helpers in `bin/zsh/` and `share/zsh/`, `.desktop` launchers)
  - `dot-assets/` — `~/.assets/*`
  - `dot-gitconfig`, `dot-gnupg/`, `dot-zshrc`, `dot-zshenv` — dotfiles that live directly in `$HOME`

### Extras — opt-in packages (`extras/<name>/`)

Niche/personal-taste packages that should **not** be applied by default for someone cloning the repo. Same
Stow `--dotfiles` layout, but only applied when listed (one name per line) in the per-machine file
`~/.config/dotfiles/extras`, which lives outside the repo:

- `extras/netflix-chrome/` — `netflix-chrome` wrapper (Chrome app window forced to X11 for Widevine
  DRM), its `.desktop` launcher and icon under `dot-local/`.
- `extras/claude/` — `~/.claude/*` (`dot-claude/`: personal Claude Code skills, e.g. `skills/system-slowness-check`,
  and `statusline-command.sh`). `~/.claude/settings.json` is **not** stowed: Claude Code rewrites it in place
  and it holds private `autoMode` rules/environment. `settings.json.sample` keeps only the shareable part
  (plugins, marketplaces, preferences, statusline) — merge it by hand on a new machine.
- `extras/antigravity/` — `~/.gemini/antigravity-cli/*` (`dot-gemini/antigravity-cli/`: `statusline-command.sh`
  and `settings.json.sample`). `~/.gemini/antigravity-cli/settings.json` is **not** stowed because Antigravity
  CLI manages it directly; enable the status line via `/statusline` or by merging `settings.json.sample`.
- `extras/agents/` — `~/.agents/.skill-lock.json` only (`dot-agents/dot-skill-lock.json`, manifest of third-party
  skills installed via `npx skills`; the skills themselves stay unversioned).
- `extras/teams-matugen/` — Chrome MV3 unpacked extension (`~/.local/share/teams-matugen/`) that injects
  the Matugen/DMS Fluent UI v9 theme (`home/dot-config/matugen/templates/teams.css`) into Microsoft Teams
  with live reload, plus `teams-matugen-setup` (`~/.local/bin/teams-matugen-setup`) which syncs `theme.css`
  and opens `chrome://extensions` in `$WORK_CHROME_PROFILE`. `theme.css` inside the extension directory is
  generated and git-ignored.
- `extras/fonts/` — personal opt-in fonts stowed into `~/.local/share/fonts/` (currently `Playwrite CU`
  and `Dancing Script` variable TTFs with their OFL licenses). Run `fc-cache -f` after applying so
  fontconfig indexes newly stowed fonts immediately.
- `extras/logseq/` — versioned Logseq `custom.css` stowed into `~/.config/logseq/custom.css` as a
  canonical reference to copy into Logseq Sync graphs, paired with the unpacked `logseq-matugen`
  Logseq plugin (`~/.local/share/logseq-matugen/`) that live-reloads the Matugen/DMS dynamic palette
  (`home/dot-config/matugen/templates/logseq.css` -> `matugen.css`, generated and git-ignored) without
  cache or restarts for dark/light surfaces while preserving Logseq's native accent (`--lx-accent-*`)
  and degrading to built-in fallbacks on synced devices, plus `logseq-matugen-sync`
  (`~/.local/bin/logseq-matugen-sync`) for immediate palette sync from DMS.

New niche configs go into a new `extras/<name>/` rather than into `home/`.

### Applying

Use `./install.sh` from the repo root: it restows `home/` plus the enabled extras with `--dotfiles`.
`-n` simulates, `-D` unstows, `-e <extra>` (repeatable) applies/unstows only the named extra(s) without
touching `home/` or other extras, `-p` prunes broken symlinks in `$HOME` pointing into this repo before
applying (combine with `-n` to preview), `-l` lists extras and which are enabled on this machine, `-m`
migrates an existing machine from the legacy `*.package` layout (combine with `-n` to preview). Manual
equivalent:

```bash
stow --dotfiles -t "$HOME" home
stow --dotfiles -d extras -t "$HOME" netflix-chrome claude agents
```

Always preview structural changes (new/moved/renamed stowed paths) with `./install.sh -n` before applying.

### Ignore rules and personal/machine-specific overrides

- `home/.stow-local-ignore` lists paths inside `home/` that Stow must skip (currently `^/gitignore$`).
- Personal/secret values are split into separate `*-personal.*` / `*-personal.conf` files that are
  git-ignored (see root `.gitignore`) but read by the corresponding non-personal config. When adding a new
  personal override, follow the existing naming convention (`NN-name-personal.lua`/`.conf`) and add a
  `.sample` file alongside it (see `hypr.d/15-env-personal.lua.sample`) so the structure is discoverable
  without leaking machine-specific data.
- Personal Git settings (such as `user.email` and machine-specific overrides) live in `$HOME/.gitconfig-personal`
  (loaded via `[include]` in `home/dot-gitconfig`) — do not commit emails or secrets to `home/dot-gitconfig`.

## Hyprland configuration (`home/dot-config/hypr/`)

This is the most actively developed part of the repo and uses Hyprland's Lua config support (Hyprland
0.54+/0.55+, via DankMaterialShell/"dank linux"):

- `hyprland.lua` is the entry point; numbered files under `hypr.d/` (`00-apps.lua`, `10-env.lua`,
  `30-permissions.lua`, `60-input.lua`, `7X-keybindings-*.lua`, `80-rules.lua`, `9X-*.lua`, ...) are loaded
  in order — the numeric prefix controls load order, so new snippets should be inserted with a prefix matching
  their category (apps in `00`, env vars in the 10s, permissions in the 30s, input in the 60s, keybindings in
  the 70s, window rules in the 80s, app-specific rules/tweaks in the 90s).
- `hypr.d/*-personal.lua` files hold host-specific env/keybindings/rules and are git-ignored; edit the
  matching `.sample` file when changing the shape of a personal override.
- `dms/` holds DankMaterialShell-generated/managed Lua (binds, colors, cursor, input, layout, outputs, window
  rules) — `dms/colors.lua` and `dms/outputs.lua` are regenerated by DMS and git-ignored; don't hand-edit
  generated values there.
- `utils/` contains standalone Lua helper scripts (e.g. `swap-workspaces.lua`, `zoom.lua`) invoked from
  keybindings.
- `.luarc.json` at the repo root declares the `hl` global so `lua-language-server` doesn't flag Hyprland's
  injected API in these Lua files.

## Conventions

- **Language**: Write code, comments, scripts, notifications, docs, and commit messages in English.
- **Commit messages**: Use `<scope>: <concise imperative summary>` (e.g., `hypr, xdph: enable hardware cursors`,
  `stow: consolidate core packages into home/`).
- **Stow paths**: Use `dot-` prefixes for hidden files/directories inside `home/` and `extras/<name>/` (never
  bare leading dots for stowed entries, except `.stow-local-ignore`).
- **Spelling/lint**: `cspell.json` (root) and `.vscode/settings.json` hold project-specific spellcheck word
  lists — extend these rather than adding inline spellcheck-disable comments when a legitimately new term
  (tool name, CLI flag) trips the checker.
- **Agent instructions**: `AGENTS.md` is the canonical instruction file for all coding agents; `CLAUDE.md`
  imports it via `@AGENTS.md`. Keep updates in `AGENTS.md` only.
