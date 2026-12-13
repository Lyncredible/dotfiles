# AGENTS.md for .dotfiles

Personal dotfiles for macOS, Linux, WSL, and Windows.
Zsh shell, Powerlevel10k, window management, terminal configs.

## Scope

- Development environment configuration only.
- Multi-platform: detect OS and adapt behavior.
- Portable scripts go in `.local/bin/` (auto-symlinked by setup.sh).

## Operating principles

- `setup.sh` must stay idempotent.
- Prefer symlink-based config over appending lines into user files.
- `.zshrc` is a **sourcing wrapper** created by `setup.sh`, not a symlink.
  Do not replace it with a symlink.
- Preserve local customizations via `~/.zshrc_pre` and `~/.zshrc_post`.
- Keep scripts as minimal POSIX `sh` with `set -e` where possible.

## Shell loading order

```
~/.zshrc (created by setup.sh):
  [[ -f ~/.zshrc_pre ]]  && source ~/.zshrc_pre   # optional local pre
  source ~/.dotfiles/.zshrc                        # common.sh + main.zshrc
  [[ -f ~/.zshrc_post ]] && source ~/.zshrc_post   # optional local post
```

- `~/.zshenv` is also a wrapper: `source ~/.dotfiles/.zshenv`, then `~/.zshenv_post`. Every
  zsh reads it, including non-interactive `zsh -c` used by agents, so it puts `~/.local/bin`
  on PATH. A hand-written `~/.zshenv` moves to `~/.zshenv_post` (`.bak` if that exists).
- `~/.zshrc_pre`: env vars or overrides needed before plugins load.
- `~/.zshrc_post`: aliases, functions, or work-specific config.
- Neither file is tracked by this repo.

## Auto-update behavior

- `maybe_update_dotfiles()` in `.zshrc` runs every 24 hours
  (tracked via `~/.dotfiles-update`).
- Runs `git fetch && git rebase origin/master`.
- On success, triggers `antigen selfupdate && antigen update`.
- On failure it warns, aborts a failed rebase, and retries an hour later.

## Antigen cache locking

- `acquire_antigen_cache_lock()` / `release_antigen_cache_lock()` in
  `common.sh` prevent race conditions when multiple shells start
  simultaneously (e.g. tmux with many panes).
- Uses `zsh/system` native file locking with a persistent file beside Antigen's
  shared state (`${ADOTDIR:-$HOME/.antigen}/.dotfiles-cache.lock`).
- Never delete that lock file. The OS releases ownership when the shell exits;
  there are no PID files, age checks, or stale-lock deletion.
- Initialization and periodic Antigen updates share the lock. Manual Antigen
  commands outside this wrapper still rely on Antigen's internal locking.

## PowerShell (Windows)

- `install.ps1` / `setup.ps1` mirror `install.sh` / `setup.sh`; `setup.ps1` stays idempotent.
- Both setups add `.gitconfig` to the global git `include.path`, so every OS shares it.
  Keep it valid for Git for Windows: size values must be 2g or less. Don't pin
  `http.sslBackend`: gnutls-only git builds reject `openssl` and abort every https
  operation; Git for Windows keeps the installer's system setting instead.
- PowerShell 7 (`pwsh`) only. `install.ps1` is the exception: a fresh machine only has Windows
  PowerShell 5.1, so it installs git and pwsh, clones, then runs `setup.ps1` with pwsh. Keep
  `install.ps1` ASCII with 5.1 syntax; a Pester test parses it in `powershell.exe`.
- The pwsh `$PROFILE` is a **sourcing wrapper** written by `setup.ps1`: `~/.pwsh_pre.ps1`,
  then `powershell/profile.ps1`, then `~/.pwsh_post.ps1`. A profile it did not write is moved
  to `.bak` first. It removes the Windows PowerShell 5.1 wrapper earlier versions wrote.
- Modules install with PSResourceGet using `-Repository PSGallery`: the Microsoft Artifact
  Registry outranks PSGallery and answers Not Found.
- `powershell/p10k.omp.json` is the oh-my-posh port of `.p10k.zsh`. It uses palette color
  indexes, not hex, so it follows the terminal theme like p10k does. Keep the two in sync.
- The pwsh tab title matches the zsh one at the prompt (`user@$WHEREAMI:~\path`).
  `Get-DotfilesWhereami` in `common.ps1` ports `.local/bin/whereami` and reads its emoji list
  from that script, so keep the hash and the `emojis=` line format in step. Unlike zsh, the
  running command isn't added; Ghostty's integration shows the command line then.
- PSReadLine colors in `profile.ps1` mirror the zsh-syntax-highlighting defaults.
- `powershell/aliases.ps1` ports `.aliases` as functions (PowerShell aliases take no
  arguments). Add new aliases to both, or list zsh-only ones in `$DotfilesZshOnlyAliases`;
  `spec/powershell/aliases.Tests.ps1` fails otherwise. It removes built-in aliases that would
  hide a function; check new names with `Get-Alias <name>`.
- It also ports the oh-my-zsh git plugin aliases in actual use (`$DotfilesGitAliases`: gst,
  gl, gco, gcm, glg), with `Get-GitMainBranch` standing in for `git_main_branch`. On Windows
  they replace the built-in `gl` (Get-Location) and `gcm` (Get-Command) aliases.
- Auto-update: the profile starts `powershell/update.ps1` in a hidden process when
  `~/.dotfiles-update-pwsh` is a day old. It takes a lock on `~/.dotfiles-update-pwsh.lock`
  (never delete it), fetches and rebases onto origin/master, reruns `setup.ps1 -SkipInstall`
  if HEAD moved, then upgrades the winget packages and modules. App settings (Claude,
  Codex, OpenCode, Rex) sync only through setup — manually, or on that HEAD-moved rerun —
  never from the profile or a HEAD-unchanged update, so a change pulled in by hand waits
  for the next setup run. Like zsh, a failed rebase is aborted and a failed update retried
  an hour later. Set `DOTFILES_SKIP_UPDATE=1` to turn it off. Output goes to
  `~/.dotfiles-update-pwsh.log`.
- Ghostty has no per-OS config conditionals. `ghostty/config` is shared; `ghostty/macos`,
  `ghostty/linux`, and `ghostty/windows` hold per-OS settings. Shortcuts use Cmd in `macos`
  and Alt in `keys-alt`, which `linux` and `windows` include. Ghostty's config dir is a real
  directory, not a link to the repo: `setup.sh` writes `~/.config/ghostty/config.ghostty`
  (picking `macos` or `linux` from `uname -s`) and `setup.ps1` writes
  `%LOCALAPPDATA%\ghostty\config.ghostty`. Each includes `config`, the OS file, then an
  optional machine-local `config.local`. Change shortcuts in both `macos` and `keys-alt`.
- Herdr themes live in `herdr/themes/`. `setup.sh` links them into
  `${HERDR_APP_HOME:-~/.config/herdr-app}/themes`; `setup.ps1` links them too, or copies them without Developer Mode. Pick one
  with Herdr's theme picker; that choice is per machine.
- Herdr mods live in `herdr/mods/`; both setups copy them (Herdr skips images from linked mod
  folders), replacing a copy only when it differs. `files-plus` is vendored from
  jjongkwann/herdr-files-plus (word wrap, Markdown/Mermaid preview), patched to honor `bare`
  and to preview images (PNG, JPEG, GIF incl. animated, ICO, BMP, WebP, TIFF, SVG). Mods get
  no fs access and `image()` only draws files under the app folder, so `store-image.sh` /
  `.ps1` copy each one to `data/files-plus/images/<sha1>.<ext>` (the newest 40 are kept); remote
  files come over `exec` as Base64, up to 6 MiB.
  Setup builds `layouts/main-files-plus.json` from Herdr's shipped `main` (read-only, replaced on
  update) with the Files block swapped and the Dimmed Monokai theme, and switches to it only
  when it first creates it.
- Title-bar items: while `<herdr home>/title-bar-items` exists (`<seconds> <command>` per line,
  written by machine-local config), setup builds `mods/sheet-tabs-plus` from Herdr's shipped
  `sheet-tabs` plus `herdr/sheet-tabs-plus/title-bar.js` and the layout uses it. An awk patch
  adds three hooks; if they no longer match, setup warns and keeps `sheet-tabs`. Each command
  prints text or `{segments: [{text, color}], tooltip, open, detail, note}` JSON, shown left of
  Files/Changes. `detail` sections (header, note, row columns, bar chart) show on hover in the
  `title-bar-detail` popup mod, which sizes to its content and closes when the pointer leaves.
- `~/.vimrc` (Git for Windows' Vim) and `~/_vimrc` (native Vim) are generated files that source
  the repo `.vimrc`, then `~/.vimrc_local`; links would need admin or Developer Mode.
- AutoHotkey (`init.ahk`) is installed with winget and run at logon from a Startup-folder
  shortcut, `init.ahk.lnk`. `setup.ps1`, including the daily `-SkipInstall` rerun, restarts
  it with `/restart` so edits to `init.ahk` take effect.
- Pester 5 tests live in `spec/powershell/` (`make test-powershell`). They are not part of
  `make check`, and `setup.ps1` does not set `core.hooksPath` because Windows lacks `make`.

## Gotchas

1. **Powerlevel10k needs a Nerd Font for icons.** Setup installs JetBrainsMono Nerd Font
   Mono for the current user on macOS, Linux, and Windows. Ghostty and the bundled iTerm2
   profile are configured to use that family.

2. **Git remote uses a custom SSH host alias**:
   `git@github.lync:Lyncredible/dotfiles.git`.
   Requires SSH config for `github.lync`.

3. **SSH agent in tmux**: precmd hook in `main.zshrc` updates
   `SSH_AUTH_SOCK` from tmux environment on each prompt.

4. **Window management parity**: Hammerspoon (macOS) and
   AutoHotkey (Windows) mirror each other's keybindings.
   Update both when changing window shortcuts.

5. **Editor detection**: Sublime Text in a GUI session, vim otherwise. `has_gui` in
   `main.zshrc`: not SSH (`SSH_CONNECTION`/`SSH_TTY`), and macOS, WSL, or a Linux display.
   WSL uses `wslsubl`, which finds Windows `subl.exe`. Without Sublime Text, vim.
   `Get-DotfilesEditor` in `common.ps1` does SSH → vim, else subl, else vim.

## Hooks

- `hooks/pre-push` runs full `make check` (lint + test + integration).
- `setup.sh` auto-configures `core.hooksPath hooks`.

## Claude Code

- `~/.claude` is Claude Code's own directory (login, history, transcripts, caches). Never link
  it to the repo; older setups did, and `setup.sh` moves that state back home.
- The settings merge and `claude/statusline-command.sh` need jq. Without one, `setup.sh`
  installs the pinned, checksummed release binary to `~/.local/bin/jq`; Windows gets
  `jqlang.jq` from winget.
- `claude/` holds what roams: `CLAUDE.md`, `settings.json`, `agents/`, and `rules/`.
  - `~/.claude/CLAUDE.md` is a generated one-line `@import` of `claude/CLAUDE.md`.
    Machine-local instructions go below the import; setup keeps them.
  - `~/.claude/agents` and `~/.claude/rules` link to `claude/` (junctions on Windows).
  - `claude/settings.json` is merged into `~/.claude/settings.json`, which Claude Code also
    writes. Repo keys win, lists are combined, local-only keys stay. It only merges when the
    repo file changed since the last merge (copy kept in `~/.claude/.dotfiles-settings.json`),
    so `/config` changes stick until then. zsh merges at startup
    (`merge_dotfiles_json_settings`); `setup.ps1` merges on Windows
    (`Merge-DotfilesJsonSettings`).
- `/.claude/` is gitignored: the old link target, and this repo's project-local settings.

## Codex

- `.codex/config.toml.dist` holds repo-managed Codex defaults. Its root keys and the two
  status line keys in `[tui]` replace those in `~/.codex/config.toml`; other settings are left
  alone. Keep managed values on a single line. zsh merges at startup (`merge_codex_settings`).
  Windows merges only in setup (`Sync-DotfilesCodexSettings`), which the daily update
  reruns when HEAD moved.

## Antigravity CLI

- `antigravity/settings.json` and `antigravity/settings.windows.json` configure the
  `agy` status line in `~/.gemini/antigravity-cli/settings.json`. zsh merges at startup
  and `setup.ps1` merges on Windows. Both use the Claude Code merge policy.
- Both commands run `antigravity/statusline.jq` using the jq installed by setup.

## OpenCode

- `opencode/cli.json` (TUI settings and plugins) is merged into
  `~/.config/opencode/cli.json` (`$XDG_CONFIG_HOME` on Unix) with the Claude Code merge
  policy. zsh merges at startup (`sync_opencode_settings`); Windows syncs it only in
  setup (`Sync-DotfilesOpenCodeSettings` in `powershell/opencode.ps1`), which the daily
  update reruns when HEAD moved. `opencode-token-metrics` adds a tok/s meter to the
  prompt footer.
- `opencode/themes/dimmed-monokai.json` uses the Herdr/Rex Dimmed Monokai palette.
  zsh links the theme into OpenCode's config directory; Windows setup copies it,
  replacing a copy only when it differs. `cli.json` selects it in dark mode. Later
  local theme choices persist until that config changes.

## Rex

- `rex/themes/dimmed_monokai.ini` is the approved full Windows theme and the source of the
  macOS terminal palette. Keep its ANSI colors in sync with Herdr's Dimmed Monokai theme.
- Windows setup calls `Sync-DotfilesRexSettings` (the daily update reruns setup when
  HEAD moved; neither the profile nor a HEAD-unchanged update syncs it).
  It installs `palettes/dimmed_monokai.ini` beside Rex's `config.ini`, migrates the old inline
  palette, and merges only `rex/settings.windows.ini` root keys. Existing config is backed
  up once to `config.ini.before-dotfiles.bak`. No app directory is created if Rex is absent.
- macOS setup and zsh startup run `rex/sync-macos.sh`. It generates a Ghostty theme and uses
  Rex's documented CLI import/settings actions. A missing CLI or stopped client is retried
  on a later shell startup. It uses Classic, tinted dark appearance and sRGB colors.
  macOS derives its own native UI surfaces; it cannot import Windows UI tokens this way.
- Both syncs remember the last applied source and apply preferences only when it changes,
  so later local theme choices stick until the next repo theme/settings update. macOS state
  lives in `~/Library/Application Support/dotfiles/rex`. Neither sync installs the Rex app.

## Agent Skills

- Skills live in `.agents/skills/` and are installed to `~/.agents/skills`.
  `~/.claude/skills` links there on Unix. On Windows, `setup.ps1` junctions each skill into
  `~/.agents/skills` and into `~/.claude/skills`, which also holds the skills Claude Code syncs
  from claude.ai.
- `add-lync-skill`: Add or update a skill in this repo from any working
  directory, then commit and push the intended changes.
- `herdr-core`: Points agents at `hc --skill`, hc's own manual for the installed version,
  instead of a copy that goes stale.

## Tests and linting

- Unit tests use [shellspec](https://shellspec.info/) under `spec/`.
- Integration tests in `spec/integration_*.sh` are stub-driven.
- `make check` runs lint + test + integration in one command.
- GitHub Actions (`.github/workflows/ci.yml`) runs lint on Ubuntu, `make test` and
  `make test-integration` on Ubuntu and macOS, and the Pester tests on Windows under
  PowerShell 7.
- `make lint`: ShellCheck, line-length (100 chars), CRLF, exec-bit.
- Pass `FILES=` to target specific files.

## Agent conventions

1. **Always add tests** for new functions and behavior changes.
   Follow existing patterns: stubs, fallback paths, edge cases.
   See `spec/main_zshrc_spec.sh` for comprehensive examples.

2. **Preserve existing patterns**. Don't introduce new plugin
   managers or tools without discussion.

3. **Respect the override system**. Don't force changes that
   should be local — use `~/.zshrc_pre`/`~/.zshrc_post`.

4. **Update both platforms** when changing window management.
   Keep Hammerspoon and AutoHotkey keybindings consistent.

5. **Max line length is 100 characters** (enforced by Makefile).
