# ~/.bashrc: executed by bash(1) for non-login shells.
# Modified by: Joe Archer

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# Ghostty shell integration for Bash. This must be at the top of your bashrc!
if [ -n "${GHOSTTY_RESOURCES_DIR}" ]; then
    builtin source "${GHOSTTY_RESOURCES_DIR}/shell-integration/bash/ghostty.bash"
fi

# HISTORY
# Don't record duplicate commands, and ignore commands starting with a space or
# duplicates of the last command.
#
# The value is "erasedups", not "erasedupes". Bash ignores any element it
# doesn't recognise *silently*, so the misspelling this used to carry meant the
# erase-duplicates behaviour never once ran. Note it prunes the in-memory list
# only: `history -a` in set_prompt() appends just the new lines, so the on-disk
# file still accumulates duplicates. In-memory is what Ctrl+R searches.
HISTCONTROL="erasedups:ignoreboth"

# For setting history length see HISTSIZE and HISTFILESIZE in bash(1)
# Keep 50k commands in memory
HISTSIZE=50000
# Keep 500k commands on disk
HISTFILESIZE=500000

# Use standard ISO 8601 timestamp
# %F equivalent to %Y-%m-%d
# %T equivalent to %H:%M:%S (24-hours format)
HISTTIMEFORMAT='%F %T '

# Append to the history file, don't overwrite it
shopt -s histappend
# Save multi-line commands as one command
shopt -s cmdhist
# ...but keep their newlines rather than collapsing them onto one
# semicolon-joined line, so a recalled loop or heredoc reads the way it was
# typed. Only has an effect alongside cmdhist above.
shopt -s lithist
# History expansions (!!, !$, !foo) land on the command line for review before
# running, instead of executing immediately -- a safety net against surprises.
shopt -s histverify

# Don't record noise commands. Space-prefixed and consecutive-duplicate
# filtering is already handled by HISTCONTROL above, so this only lists the
# specific commands not worth keeping.
#
# Patterns are matched against the whole line, not a prefix, so a bare "ls"
# entry never matches "ls -la". The trailing-* forms are what actually keep
# routine listings and directory changes out of the history.
HISTIGNORE="exit:clear:bg:fg:history:history *:ls:ls *:cd:cd *:pwd"

# TERMINAL/WINDOW BEHAVIOUR
# Check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# On exit, list stopped/running jobs and refuse the first exit instead of
# silently killing them. A second exit still goes through.
shopt -s checkjobs

# Don't scan the whole of PATH when Tab is pressed on an empty command line.
shopt -s no_empty_cmd_completion

# Disable XON/XOFF flow control so Ctrl+S is freed for readline's
# forward-i-search, instead of freezing terminal output. Ctrl+Q is freed too.
# Nothing on a modern terminal relies on software flow control.
#
# Ctrl+S's backward partner is Ctrl+Alt+R, not Ctrl+R: the fzf integration
# further down takes Ctrl+R for fuzzy history search, so readline's own
# reverse-i-search is rebound there. See the TOOL INTEGRATIONS section.
stty -ixon 2>/dev/null

# The pattern "**" in a pathname expansion context matches all files and zero
# or more directories and subdirectories (e.g. ls **/*.md).
shopt -s globstar

# FILE VIEWING
# Make less more friendly for non-text input files, see lesspipe(1)
# Debian ships the binary as `lesspipe`; Fedora/Arch ship it as `lesspipe.sh`.
if command -v lesspipe.sh >/dev/null 2>&1; then
    eval "$(SHELL=/bin/sh lesspipe.sh)"
elif command -v lesspipe >/dev/null 2>&1; then
    eval "$(SHELL=/bin/sh lesspipe)"
fi

# DEBIAN CHROOT DETECTION
# Set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

# Initialize exit-code state on startup, before the first prompt renders.
LAST_EXIT_CODE=0
EXIT_COLOR=$'\001\033[0;1;32m\002'   # bold green (success)

# OPTIMIZED: Simplified prompt function
# Store exit code and update history efficiently
set_prompt() {
    LAST_EXIT_CODE=$?
    # Colour the exit code and prompt marker green on success, red on failure.
    # Raw ESC bytes (not \033) with \001/\002 non-print markers, since PS1
    # decodes backslash escapes *before* it expands ${EXIT_COLOR}, so \033 here
    # would render literally. \001/\002 are what \[ \] decode to.
    if [ "$LAST_EXIT_CODE" -eq 0 ]; then
        EXIT_COLOR=$'\001\033[0;1;32m\002'   # bold green
    else
        EXIT_COLOR=$'\001\033[0;1;31m\002'   # bold red
    fi
    # -a flushes this session's new commands to the history file; -n then reads
    # in commands other open terminals have flushed, so history is shared live
    # across sessions without a jarring full reload.
    history -a
    history -n
}

# Set PROMPT_COMMAND to run our function before each prompt
PROMPT_COMMAND=set_prompt

# Collapse \w to the last few components once a path gets deep, so the first
# prompt line stops wrapping. Leading components become "...".
PROMPT_DIRTRIM=3

# Prompt design: bold *foreground* colours on the terminal's own background,
# with no colour blocks. Blocks with black text turn illegible on a dimmed
# backlight; foreground text rides the full brightness range behind it and
# inherits foot's accessible 16-colour palette, so it stays readable in both
# the light and dark themes (Ctrl+Shift+t) and in any ambient light.
#
# Layout (two lines):
#   user@host:[cwd]
#   HH:MM:SS {exit} >          (exit + marker: green on success, red on error)
#
# id -u is checked once here, not per render.
if [ "$(id -u)" -eq 0 ]; then
    # Root: whole identity in bold red as a danger signal, marker is a red '#'.
    PS1='\[\e]0;\u@\h: \w\a\]\[\033[1;31m\]\u@\h\[\033[0m\]:\[\033[1;33m\][\w]\[\033[0m\]\n\[\033[1m\]\t\[\033[0m\] \[\033[2m\]{${EXIT_COLOR}${LAST_EXIT_CODE}\[\033[0;2m\]}\[\033[0m\] ${EXIT_COLOR}#\[\033[0m\] '
else
    # Per-host colour, hashed into the accessible ANSI foreground set (bold
    # 31-36 and bright 91-96) so it's distinct per host yet legible in both
    # themes. $HOSTNAME is a bash builtin, avoiding a fork of hostname(1).
    _hc=$(( $(printf '%s' "$HOSTNAME" | cksum | cut -d' ' -f1) % 12 ))
    if [ "$_hc" -lt 6 ]; then
        HOST_COLOR="1;3$((_hc + 1))"   # bold 31..36
    else
        HOST_COLOR="1;9$((_hc - 5))"   # bright 91..96
    fi
    unset _hc

    # user (bold green) @host (per-host colour) :[cwd] (bold cyan)
    PS1='\[\e]0;\u@\h: \w\a\]\[\033[1;32m\]\u\[\033[0m\]\[\033['"${HOST_COLOR}"'m\]@\h\[\033[0m\]:\[\033[1;36m\][\w]\[\033[0m\]\n\[\033[1m\]\t\[\033[0m\] \[\033[2m\]{${EXIT_COLOR}${LAST_EXIT_CODE}\[\033[0;2m\]}\[\033[0m\] ${EXIT_COLOR}>\[\033[0m\] '
fi

# OPTIMIZED: Removed redundant color_prompt checks and xterm title setting
# (now integrated directly into PS1 above)

# Enable programmable completion features
if ! shopt -oq posix; then
    if [ -f /usr/share/bash-completion/bash_completion ]; then
        . /usr/share/bash-completion/bash_completion
    elif [ -f /etc/bash_completion ]; then
        . /etc/bash_completion
    fi
fi

# OPTIMIZED: Lazy-load bash aliases only if file exists
if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# OPTIMIZED: Lazy-load acme.sh only if directory exists
if [ -d "$HOME/.acme.sh" ]; then
    . "$HOME/.acme.sh/acme.sh.env"
fi

# Aliases live in ~/.bash_aliases (sourced above), not here.

# Make CD show different options for when you have a spelling mistake
shopt -s cdspell 2> /dev/null
shopt -s dirspell 2> /dev/null
shopt -s autocd 2> /dev/null

# Refuse to clobber an existing file with > (use >| to force the overwrite).
set -o noclobber

# Editor and collation settings
export EDITOR=vim
export LC_COLLATE=C
export VISUAL=vim

# Cache dircolors output so dircolors is forked once (to build the cache), then
# cheaply sourced on every later shell startup. Delete the cache file to force a
# regenerate. This is the single owner of LS_COLORS; the ls/grep colour aliases
# live in .bash_aliases.
DIRCOLORS_CACHE=~/.cache/dircolors
if [ ! -f "$DIRCOLORS_CACHE" ]; then
    mkdir -p ~/.cache
    dircolors -b > "$DIRCOLORS_CACHE" 2>/dev/null
fi
[ -f "$DIRCOLORS_CACHE" ] && . "$DIRCOLORS_CACHE"

# Man pages: recolour groff's SGR output on the way to the pager.
#
# groff 1.23 emits real SGR escapes (ESC[1m bold, ESC[4m underline) instead of
# the old overstrike encoding (char, BS, char). The LESS_TERMCAP_md/us settings
# below only fire when less has to *translate* overstrike into terminal codes,
# so under this groff they never run and man pages render in plain bold and
# underline with no colour at all.
#
# The usual fix is GROFF_NO_SGR=1, which forces groff back to overstrike and
# does work -- but it also drops the OSC-8 hyperlinks groff embeds in man pages
# (verified: 60 links to 0), and foot renders those, see osc8-underline in
# foot.ini. So rewrite the SGR codes instead: hyperlinks pass through untouched
# and the colours stay ANSI *indices*, so they still inherit the Modus palette
# and follow the Ctrl+Shift+t toggle.
#
# \x1b in a pattern is a GNU sed extension, so this is guarded; on BSD/macOS
# sed it falls back to an uncoloured pager rather than a broken one.
if printf 'x' | sed -E 's/\x78/y/' 2>/dev/null | grep -q y; then
    export MANPAGER="sh -c 'sed -E \"s/\x1b\[1m/\x1b[1;32m/g; s/\x1b\[4m/\x1b[4;34m/g\" | less -R'"
else
    export MANPAGER="less -R"
fi

# Render ANSI colour instead of printing it as literal escape codes. Needed
# whenever colour is piped into less, e.g. `ls -lah --color=always | less` or
# `grep --color=always ... | less` -- note the `always`, since the --color=auto
# in .bash_aliases correctly strips colour as soon as stdout isn't a terminal.
#
# -R (not -r): -R passes only colour escapes through and keeps less's idea of
# the line width correct, whereas -r passes every control character raw and can
# corrupt the display on binary-ish input. MANPAGER above already spells out
# `less -R` for itself, so it doesn't depend on this.
export LESS=-R

# less's own rendering. LESS_TERMCAP_so is still live regardless of the above:
# less uses the standout capability for its status line and for search-match
# highlighting, independent of what the input looks like. md/us apply to any
# overstrike-encoded input less is given (man is no longer such a source).
# These use ANSI *indices* only, never hardcoded RGB, so
# they inherit foot's Modus palette and follow the Ctrl+Shift+t theme toggle.
#
# Standout (search matches and the prompt line) uses reverse video rather than
# a colour pair. The old value here was `103;30` -- black on bright yellow --
# which assumed bright yellow is a light colour. Under any AAA palette it
# isn't: bright yellow has to be dark enough to clear 7:1 on a light
# background, so black-on-it measured 1.61:1 and search hits were effectively
# invisible in light mode. Reverse video swaps the terminal's own foreground
# and background, so it is always at maximum contrast in both themes -- the
# same trick tmux's status bar uses.
export LESS_TERMCAP_mb=$'\e[1;31m'     # start blink      -> bold red
export LESS_TERMCAP_md=$'\e[1;32m'     # start bold       -> bold green
export LESS_TERMCAP_me=$'\e[0m'        # turn off bold, blink and underline
export LESS_TERMCAP_so=$'\e[7m'        # start standout   -> reverse video
export LESS_TERMCAP_se=$'\e[27m'       # stop standout    -> reverse off
export LESS_TERMCAP_us=$'\e[4;34m'     # start underline  -> underlined blue
export LESS_TERMCAP_ue=$'\e[24m'       # stop underline   -> underline off

# Only prepend host-specific dirs to PATH if they exist and aren't already present,
# so PATH doesn't grow with each new non-login shell that inherits an already-populated PATH.
# Prepended (rather than appended) so these user-installed binaries take priority over system ones.
for dir in "$HOME/.spicetify" "$HOME/.local/bin"; do
    if [ -d "$dir" ] && [[ ":$PATH:" != *":$dir:"* ]]; then
        PATH="$dir:$PATH"
    fi
done
export PATH

# TOOL INTEGRATIONS
# Placed after the PATH block above so tools installed under ~/.local/bin are
# found, and -- critically -- after PROMPT_COMMAND is assigned. zoxide hooks
# itself in by *prepending* to PROMPT_COMMAND, and the assignment above is a
# plain string, so initialising zoxide any earlier would be silently clobbered.
# Each is guarded, so a host without the tool installed still starts cleanly.

# fzf: Ctrl+R fuzzy history, Ctrl+T file paths, Alt+C cd into a subdirectory.
#
# --color=16 is load-bearing. fzf otherwise draws with 256-colour codes, which
# would be the first thing outside foot.ini to hardcode colour and would ignore
# the Ctrl+Shift+t theme toggle; restricting it to the 16 ANSI slots keeps it on
# the Modus palette in both themes, like everything else here.
#
# fzf's Ctrl+R *replaces* readline's reverse-i-search. That is wanted -- it
# searches the whole history fuzzily and, like the histverify setting above,
# only puts the result on the command line rather than running it. The binding
# it displaces is kept on Ctrl+Alt+R so Ctrl+S's forward search still has its
# counterpart. The arrow-key prefix search from .inputrc is untouched by fzf.
if command -v fzf >/dev/null 2>&1; then
    export FZF_DEFAULT_OPTS='--color=16 --height=40% --layout=reverse --border'
    # Respect .gitignore and reach hidden files, but never descend into .git.
    if command -v fd >/dev/null 2>&1; then
        export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
    fi
    if command -v bat >/dev/null 2>&1; then
        export FZF_CTRL_T_OPTS="--preview 'bat --style=numbers --color=always {}'"
    fi
    eval "$(fzf --bash)"
    bind '"\e\C-r": reverse-search-history'
fi

# zoxide: `z foo` jumps to the most frecent directory matching foo, `zi` picks
# interactively through fzf. Its PROMPT_COMMAND hook preserves $?, so the exit
# code set_prompt() reads for the green/red prompt marker survives intact.
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init bash)"
fi

# FOOT SHELL INTEGRATION
# Tells foot where each prompt and each command's output starts and ends, and
# which directory the shell is in. Without it these foot keys do nothing useful:
#
#   Ctrl+Shift+n      new window in the same directory      (OSC 7)
#   Ctrl+Shift+z / x  jump to the previous / next prompt     (OSC 133;A)
#   Ctrl+Shift+g      copy the last command's output         (OSC 133;C / D)
#
# It also sends a desktop notification (OSC 777) when a command that ran for
# 30 s or more finishes. foot shows it only if that window doesn't have focus
# (inhibit-when-focused, on by default), so a `sudo dnf update` left running
# in another window reports back and one you're watching doesn't.
#
# Guarded on TERM, so ghostty (which has its own integration at the top of this
# file), tmux and the console never see these sequences. Over ssh the prompt
# marks and notifications still work on any host carrying these dotfiles and
# foot's terminfo; OSC 7 is skipped there, because a remote path means nothing
# to a local Ctrl+Shift+n.
#
# PS1 and PS0 use BEL (\a) as the terminator, like the title sequence in PS1:
# ST (\e\\) would leave a backslash in front of the next prompt expansion.
if [[ $TERM == foot* ]]; then
    _foot_t0=
    _foot_osc7() {
        # Percent-encode byte by byte (LC_ALL=C), so non-ASCII paths survive.
        local LC_ALL=C i c out=
        for (( i = 0; i < ${#PWD}; i++ )); do
            c=${PWD:i:1}
            case $c in
                [-/:_.!\'\(\)~[:alnum:]]) out+=$c ;;
                *) printf -v c '%%%02X' "'$c"; out+=$c ;;
            esac
        done
        printf '\e]7;file://%s%s\e\\' "$HOSTNAME" "$out"
    }
    _foot_prompt() {
        # First in PROMPT_COMMAND, so $? is still the command's exit code. It is
        # handed back unchanged on return, for set_prompt's green/red marker.
        local ec=$? dur cmd
        if [ -n "$_foot_t0" ]; then
            printf '\e]133;D;%s\e\\' "$ec"
            dur=$(( SECONDS - _foot_t0 ))
            _foot_t0=
            if [ "$dur" -ge 30 ]; then
                # The newest history entry is this command: set_prompt's
                # `history -n` hasn't pulled in other windows' commands yet.
                # Not `fc -ln -1`: fc assumes the newest entry is the fc call
                # itself and skips it, so it would name the command before.
                # Commands kept out of history (leading space, HISTIGNORE) get
                # the one before anyway -- rare for anything that runs 30 s.
                cmd=$(HISTTIMEFORMAT= history 1)
                [[ $cmd =~ ^\ *[0-9]+\*?\ +(.*)$ ]] && cmd=${BASH_REMATCH[1]}
                cmd=${cmd%%$'\n'*}
                cmd=${cmd//[[:cntrl:]]/}
                cmd=${cmd//;/,}            # ';' would end OSC 777's title field
                [ "${#cmd}" -gt 60 ] && cmd="${cmd:0:59}…"
                if [ "$dur" -ge 60 ]; then
                    dur="$(( dur / 60 )) min $(( dur % 60 )) s"
                else
                    dur="$dur s"
                fi
                if [ "$ec" -eq 0 ]; then
                    printf '\e]777;notify;%s;%s\e\\' "${cmd:-Command} finished" "after $dur"
                else
                    printf '\e]777;notify;%s;%s\e\\' "${cmd:-Command} failed" "exit $ec after $dur"
                fi
            fi
        fi
        [ -z "${SSH_CONNECTION:-}" ] && _foot_osc7
        return "$ec"
    }
    PROMPT_COMMAND="_foot_prompt;$PROMPT_COMMAND"
    PS1='\[\e]133;A\a\]'"$PS1"
    # PS0 is expanded just before a command runs, and not for an empty line.
    # The arithmetic inside a zero-length substring records the start time
    # without printing anything; prompt expansion runs in this shell, so the
    # assignment sticks.
    PS0='${_foot_t0:0:$(( _foot_t0 = SECONDS, 0 ))}\e]133;C\a'
fi

# SSH agent via keychain, for the per-host keys: android16 for Ansible work on
# popo, roshi_ed25519 for Claude Code's pushes on roshi. Each key exists only on
# its own host, so every other shell loads nothing. Guarded on both keychain
# being installed and the key existing, so shells on hosts that have neither
# stay error-free. keychain reuses a running agent, so re-running this per shell
# is cheap; the first shell after a boot asks for the passphrase.
for key in ~/.ssh/android16 ~/.ssh/roshi_ed25519; do
    if command -v keychain >/dev/null 2>&1 && [ -f "$key" ]; then
        eval "$(keychain --eval --quiet "$key")"
    fi
done
unset key
