#!/usr/bin/env bash
set -euo pipefail

# install.sh -- set up these dotfiles with GNU Stow.
#
# For each package in PACKAGES, any existing non-symlinked file at a target
# path is moved into ~/.dotfiles_backup_<timestamp>/ (preserving its relative
# path), then `stow -R` symlinks the package into $HOME. Files this repo already
# owns are left untouched, so the script is idempotent and safe to re-run. Run
# as root to additionally stow into /root. Stow defaults live in .stowrc.

command -v stow >/dev/null 2>&1 || { echo "stow is not installed"; exit 1; }

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles_backup_$(date +%Y%m%d_%H%M%S)"

# Packages to stow (add more as you create them)
PACKAGES=(
  shell
  vim
  senpai
  foot
  tmux
  git
  mpv
  yt-dlp
  aerc
)

# The git package stows ~/.config/git/config, which git reads before
# ~/.gitconfig. Make sure ~/.gitconfig exists, so `git config --global` writes
# a per-host setting there instead of through the symlink into this repo.
ensure_local_gitconfig() {
    local target_dir="$1"
    if [ ! -e "$target_dir/.gitconfig" ]; then
        : > "$target_dir/.gitconfig"
        echo "Created empty $target_dir/.gitconfig for per-host git settings"
    fi
}

# The mpv package keeps each machine's GPU tuning in
# ~/.config/mpv/hosts/<hostname>.conf, and mpv.conf includes ~/.config/mpv/host.conf.
# That link differs per machine, so it is made here rather than kept in the repo.
# A host with no file of its own gets no link (mpv then runs on its defaults and
# warns at startup that host.conf is missing). An existing host.conf is left alone.
link_mpv_host_conf() {
    local mpv_dir="$1/.config/mpv"
    local host="${HOSTNAME%%.*}"
    if [ -e "$mpv_dir/hosts/$host.conf" ] && [ ! -e "$mpv_dir/host.conf" ] && [ ! -L "$mpv_dir/host.conf" ]; then
        ln -s "hosts/$host.conf" "$mpv_dir/host.conf"
        echo "Linked $mpv_dir/host.conf -> hosts/$host.conf"
    fi
}

# Flatpak mpv (io.mpv.Mpv, as on gohan) reads ~/.var/app/io.mpv.Mpv/config/mpv
# and never looks in ~/.config/mpv. A per-user override setting MPV_HOME points
# it at the stowed config, which its sandbox can read (it has host:ro). Resume
# points, history and cache stay in the sandbox's own writable directories.
# Skipped as root: a --user override applies to whoever sets it.
point_mpv_flatpak_at_dotfiles() {
    [ "$EUID" -ne 0 ] || return 0
    command -v flatpak >/dev/null 2>&1 || return 0
    flatpak info io.mpv.Mpv >/dev/null 2>&1 || return 0
    local want="MPV_HOME=$HOME/.config/mpv" current
    current="$(flatpak override --user --show io.mpv.Mpv 2>/dev/null || true)"
    if ! grep -qxF "$want" <<<"$current"; then
        flatpak override --user --env="$want" io.mpv.Mpv
        echo "Pointed Flatpak mpv at $HOME/.config/mpv ($want override)"
    fi
}

# foot's desktop notifications ask for an icon named after the window's app-id,
# and footclient windows are "footclient". foot installs only an icon called
# "foot", so GNOME shows a missing-image placeholder in every notification.
# Alias the one name to the other. Not a stow file: stow refuses a package
# entry that is an absolute symlink.
link_footclient_icon() {
    local icon=/usr/share/icons/hicolor/scalable/apps/foot.svg
    local apps="$1/.local/share/icons/hicolor/scalable/apps"
    if [ -e "$icon" ] && [ ! -e "$apps/footclient.svg" ] && [ ! -L "$apps/footclient.svg" ]; then
        mkdir -p "$apps"
        ln -s "$icon" "$apps/footclient.svg"
        echo "Linked $apps/footclient.svg -> $icon"
    fi
}

# Function to backup existing files
backup_existing_files() {
    local target_dir="$1"
    echo "Checking for existing dotfiles in $target_dir..."
    
    for package in "${PACKAGES[@]}"; do
        if [ -d "$DOTFILES_DIR/$package" ]; then
            # Find all files in the package directory
            find "$DOTFILES_DIR/$package" -type f -print0 | while IFS= read -r -d '' file; do
                # Get relative path from package directory
                rel_path="${file#$DOTFILES_DIR/$package/}"
                target_file="$target_dir/$rel_path"

                # Skip anything stow already owns. A leaf symlink is caught by the
                # `! -L` test below, but stow's *tree-folding* can symlink a whole
                # parent directory (e.g. ~/.config/foot -> repo/foot/.config/foot).
                # The leaf file is then not itself a symlink, so a naive `! -L`
                # test treats it as a real user file and mv's it -- but the move
                # travels THROUGH the folded parent symlink and lands the file
                # outside the repo, deleting the stow source. Nested-config
                # packages (foot, senpai) fold; flat ones (.bashrc) don't, which
                # is why only the former vanished on repeat runs. If the target
                # resolves to a path inside the repo it is already stowed -- leave
                # it be.
                resolved_target="$(readlink -f "$target_file" 2>/dev/null || true)"
                case "$resolved_target" in
                    "$DOTFILES_DIR"/*) continue ;;
                esac

                if [ -e "$target_file" ] && [ ! -L "$target_file" ]; then
                    echo "Found existing file: $target_file"
                    
                    # Create backup directory if it doesn't exist
                    if [ ! -d "$BACKUP_DIR" ]; then
                        mkdir -p "$BACKUP_DIR"
                        echo "Created backup directory: $BACKUP_DIR"
                    fi
                    
                    # Create subdirectories in backup if needed
                    backup_file="$BACKUP_DIR/${rel_path}"
                    backup_dir="$(dirname "$backup_file")"
                    mkdir -p "$backup_dir"
                    
                    # Move the existing file to backup
                    mv "$target_file" "$backup_file"
                    echo "Backed up $target_file to $backup_file"
                fi
            done
        fi
    done
}

echo "Stowing packages into $HOME ..."
cd "$DOTFILES_DIR"

# Backup existing files before stowing
backup_existing_files "$HOME"

# Stow the packages
stow -R "${PACKAGES[@]}"
ensure_local_gitconfig "$HOME"
link_mpv_host_conf "$HOME"
point_mpv_flatpak_at_dotfiles
link_footclient_icon "$HOME"

# Optionally set up for root as well
if [ "$EUID" -eq 0 ]; then
  if [ "$HOME" != "/root" ]; then
    echo "Stowing packages into /root ..."
    backup_existing_files "/root"
    stow -R -t /root "${PACKAGES[@]}"
    ensure_local_gitconfig "/root"
    link_mpv_host_conf "/root"
  fi
else
  echo "To set up for root, run:"
  echo "    sudo $(realpath "$0")"
fi

if [ -d "$BACKUP_DIR" ]; then
    echo "Backup created at: $BACKUP_DIR"
fi

echo "Done!"
