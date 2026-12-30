# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Joe Archer's personal dotfiles, managed with [GNU Stow](https://www.gnu.org/software/stow/). Each top-level directory is a stow "package" whose contents mirror the layout they should have relative to `$HOME`. Stow symlinks the files into place rather than copying them.

## Repository layout

- `shell/` — stow package for shell config: `.bashrc`, `.bash_profile`, `.bash_aliases`, `.inputrc`
- `vim/` — stow package for `.vimrc`
- `senpai/` — stow package for the senpai IRC client: `.config/senpai/senpai.scfg`
- `foot/` — stow package for the foot terminal: `.config/foot/foot.ini`. `install.sh` also links `~/.local/share/icons/hicolor/scalable/apps/footclient.svg` to foot's own icon (`link_footclient_icon`): foot's notifications ask for an icon named after the app-id, `footclient`, which no icon theme has. It's a link made by `install.sh`, not a stow file, because stow refuses absolute symlinks
- `git/` — stow package for git settings shared by every host: `.config/git/config` (commit identity, `init.defaultBranch`, `core.editor`). Not `~/.gitconfig`: that stays a real per-host file (trunks keeps its credential helper there), git reads it after the XDG file so it overrides, and `install.sh` creates it empty if missing so `git config --global` never writes through the symlink into this repo
- `mpv/` — stow package for the mpv video player: `.config/mpv/mpv.conf`, `input.conf` and `script-opts/osc.conf` are shared by every host; `hosts/<hostname>.conf` holds one machine's renderer and decoder settings (see below)
- `yt-dlp/` — stow package for yt-dlp: `.config/yt-dlp/config`, which mpv's YouTube playback reads too. It sets `--js-runtimes node`, because YouTube needs a JavaScript runtime and yt-dlp only looks for deno by default
- `aerc/` — stow package for the aerc mail client: `.config/aerc/aerc.conf`, `binds.conf` and `filters/html-80` (HTML mail to 80-column text through w3m, with no network; keep its `-cols` equal to `centered-layout-width` in `aerc.conf`). `~/.config/aerc/accounts.conf` holds the mail accounts: it stays a real per-host file, is gitignored, and must never be committed, because this repo is on GitHub
- `install.sh` — the current installer (stow-based)
- `check-contrast.py` — verifies foot's ANSI palettes still meet WCAG AAA (see below)
- `.stowrc` — default stow flags (`--target=$HOME --verbose=2`)

To add a new package, create a new top-level directory whose internal path structure mirrors `$HOME` (e.g. `tmux/.config/tmux/tmux.conf`), then add the package name to the `PACKAGES` array in `install.sh`.

## Installing / applying changes

```bash
./install.sh
```

This backs up any existing non-symlinked files at the target paths into `~/.dotfiles_backup_<timestamp>/`, then runs `stow -R shell vim` to (re)create the symlinks in `$HOME`. It also offers to repeat the process for `/root` via `sudo` when not already run as root.

Validate changes by running `./install.sh` and opening a new shell (`bash -l`) or sourcing the affected file directly (e.g. `source ~/.bashrc`). Foot's config can be syntax-checked without launching it:

```bash
foot --check-config -c foot/.config/foot/foot.ini
```

There is otherwise no build or lint step — this is plain configuration — but colour changes do have a test:

```bash
./check-contrast.py          # or --quiet to show only failures
```

It measures every ANSI slot in `foot.ini` against its background and exits non-zero if any drops below WCAG AAA (7:1), so a regression is caught rather than assumed. Run it after touching either `[colors-*]` section. If a slot is deliberately allowed to sit below AAA, add it to `EXCEPTIONS` in the script with a reason — don't lower the threshold.

## Editing conventions

- Edit files under `shell/` or `vim/` in this repo, never the symlinked copies in `$HOME` — the symlinks point back here, but editing the repo copies keeps intent clear and history accurate.
- `shell/.bashrc` is only for interactive, non-login shells; `shell/.bash_profile` sources `.bashrc` and additionally manages `PATH` for login shells. Keep `PATH` additions in `.bash_profile` (login-shell-only setup) unless the addition genuinely needs to apply to every non-login shell too, in which case it belongs at the bottom of `.bashrc` alongside the existing `PATH` exports.
- `shell/.bashrc` has a hard requirement: the Ghostty shell-integration `source` block must remain the first substantive thing in the file (after the interactive-shell guard) — Ghostty's own docs require this ordering for cursor state to sync correctly.
- The `PS1` prompt in `.bashrc` uses bold *foreground* colors on the terminal's own background (no color blocks), so it stays legible in any ambient light and in both foot themes. The `@host` segment's color is hashed from `hostname` (`cksum`) into the accessible ANSI foreground set (bold `31`–`36`, bright `91`–`96`) — stable per-host, distinct across hosts; preserve this if touching the prompt. The exit code and prompt marker are green on success / red on failure via `EXIT_COLOR`, set once per prompt in `set_prompt()`.
- Aliases live in `.bash_aliases` (the bulk, plus `ls`/`grep` color setup with a macOS/BSD fallback). New aliases go there, not in `.bashrc`.
- `foot/.config/foot/foot.ini` carries the **Modus** palettes (Protesilaos Stavrou): `[colors-light]` is Modus Operandi Tinted on cream (`fbf7f0`), `[colors-dark]` is Modus Vivendi on pure black (`000000`). Modus is built to **WCAG AAA** (≥7:1), and this config holds that: every ANSI slot rendered as text measures ≥7:1 against its background — worst case 7.02:1 in light, 7.03:1 in dark. **Preserve that if you touch the colors.** Two rules matter most:
    - Use the *tinted* Modus values for the light theme, not the plain Modus Operandi ones. Plain Operandi is tuned for a `#ffffff` background and drops to ~6.6:1 on this cream, i.e. AA not AAA. Source of truth is `modus-themes.el` (`modus-themes-operandi-tinted-palette` / `modus-themes-vivendi-palette`).
    - `regular0` in `[colors-dark]` (`1e1e1e`) is the one deliberate exception at 1.26:1. It is Modus's `bg-dim`, a background colour; "black" text on a black background cannot be legible without ceasing to be black. TUIs paint backgrounds with it, not glyphs.
- Modus ships no official 16-colour terminal mapping — Prot [declined to make one](https://protesilaos.com/codelog/2022-01-23-base16-modus-themes/), arguing 16 slots can't carry the themes' context-specific intent — so the ANSI mapping here is ours: `regular` = Modus's base colour, `bright` = its `-cooler` variant (`-warmer` for yellow). On a light background both members of a pair must clear 7:1, leaving no lightness headroom to separate them, so **the pairs are distinguished by hue, not lightness**. The four grey slots are hand-picked because 7:1 admits only `#000000`–`#545454` on cream and `#959595`–`#ffffff` on black; slot 8 is load-bearing dim-text (senpai's status colour, tmux's pane borders) and is held at 7:1 rather than allowed to fade.
- The default `foreground` is pure black (`000000`) on cream in light mode and pure white (`ffffff`) on black in dark mode, chosen for maximum contrast on a dimmed backlight; foot swaps the two on the `Ctrl+Shift+t` theme toggle, and typed input plus the bold prompt clock ride this foreground.
- Everything else inherits those 16 colors rather than hardcoding RGB — vim (`termguicolors` deliberately off), the tmux status bar (reverse video), the `PS1` prompt (bold foreground indices), senpai, and `LESS_TERMCAP`. This is why retuning one file re-themes the whole setup, and it is worth keeping: **never hardcode a hex colour outside `foot.ini`.** In particular `LESS_TERMCAP` must not encode a fg/bg colour pair — the old `103;30` (black on bright yellow) measured 1.61:1 in light mode, because an AAA palette forces bright yellow to be dark; it now uses reverse video (`\e[7m`), which is theme-agnostic.
- Man pages are coloured by `MANPAGER` (in `.bashrc`), not by `LESS_TERMCAP`. groff 1.23 emits SGR escapes directly rather than the overstrike encoding `less` needs in order to apply `LESS_TERMCAP_md`/`us`, so those never fire for `man`; `MANPAGER` rewrites groff's `ESC[1m`/`ESC[4m` into coloured equivalents instead. Don't "simplify" this to `GROFF_NO_SGR=1` — that restores overstrike but strips the OSC-8 hyperlinks groff embeds, which foot renders (`osc8-underline`). `LESS_TERMCAP_so` is still live either way: `less` uses standout for its status line and search-match highlighting regardless of input encoding.
- `fzf` is bound by the same rule. `FZF_DEFAULT_OPTS` (in `.bashrc`) pins `--color=16`, which restricts fzf to the 16 ANSI slots so its menu rides the Modus palette and follows the `Ctrl+Shift+t` toggle. Left to itself fzf draws with 256-colour codes and ignores the theme entirely. Most `FZF_DEFAULT_OPTS` snippets found online spell out `--color=fg:#...,bg:#...` pairs — pasting one in hardcodes RGB outside `foot.ini` and breaks the toggle, so keep `--color=16` if you extend that variable.
- `mpv/` splits its config by host. Anything tied to one machine's GPU (renderer, `hwdec`, decoder fallbacks) goes in `hosts/<hostname>.conf`, never in the shared `mpv.conf`. `mpv.conf` pulls that file in on its last line through `~/.config/mpv/host.conf`, a per-machine symlink that `install.sh` creates. It lives outside the repo and must not be committed. `mpv --version` loads the whole config and prints any parse warnings, so it is the quick check after an edit. gohan's mpv is the Flatpak (`io.mpv.Mpv`), where the check is `flatpak run io.mpv.Mpv --version`. The Flatpak reads `~/.var/app/io.mpv.Mpv/config/mpv` and ignores `~/.config/mpv`, so without help it silently plays on stock settings. `install.sh` (`point_mpv_flatpak_at_dotfiles`) sets a per-user Flatpak override, `MPV_HOME=~/.config/mpv`, on any host that has the Flatpak. Resume points and history stay in the sandbox's own state dir. Two parser traps: a value that starts with `%` must be in quotes, or mpv reads it as its length-prefix syntax and drops the line; and `script-opts/*.conf` files allow no comment after a value, only on lines of their own.
