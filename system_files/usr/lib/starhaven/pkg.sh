# Starhaven package routing, shared by the Omarchy command replacements.
# Sourced, no shebang. Routes: /usr/share/starhaven/routes.tsv (generated from
# apps/apps.tsv by tools/apps.py for the image's edition).

# System services have no HOME; every script that sources this may run under `set -u`.
: "${HOME:=$(getent passwd "$(id -u)" | cut -d: -f6)}"
export HOME

STARHAVEN_ROUTES=${STARHAVEN_ROUTES:-/usr/share/starhaven/routes.tsv}
STARHAVEN_NERDFONTS_VERSION=3.5.1
STARHAVEN_STORE_ID=io.github.kolunmi.Bazaar
STARHAVEN_BREW=/home/linuxbrew/.linuxbrew
STARHAVEN_BOX=starhaven-arch
STARHAVEN_STATE=${XDG_STATE_HOME:-$HOME/.local/state}/starhaven

# starhaven_route <package>: sets ROUTE, TARGET, CHECK; fails when the package has no row.
starhaven_route() {
  ROUTE="" TARGET="" CHECK=""
  local line
  line=$(awk -F'\t' -v p="$1" '$1 !~ /^#/ && $1 == p { print; exit }' "$STARHAVEN_ROUTES" 2>/dev/null)
  [[ -n $line ]] || return 1
  IFS=$'\t' read -r _ ROUTE TARGET CHECK <<<"$line"
}

starhaven_flatpak_installed() {
  [[ -d /var/lib/flatpak/app/$1 || -d $HOME/.local/share/flatpak/app/$1 ]]
}

# starhaven_present <package>: in the image, or installed the way its route says.
starhaven_present() {
  pacman -Q -- "$1" &>/dev/null && return 0
  starhaven_route "$1" || return 1
  case $ROUTE in
    flatpak) starhaven_flatpak_installed "$TARGET" ;;
    skip) return 0 ;;
    script) command -v "$CHECK" &>/dev/null || [[ -x $HOME/.local/bin/$CHECK ]] ;;
    nerdfont) [[ -d $HOME/.local/share/fonts/nerd-$TARGET ]] ;;
    home) starhaven-home-app present "$TARGET" ;;
    brew) [[ -x $STARHAVEN_BREW/bin/${CHECK:-${TARGET##*/}} ]] ;;
    aur) [[ -e $STARHAVEN_STATE/aur/$1 ]] ;;
    *) return 1 ;;
  esac
}

starhaven_notify() {
  command -v notify-send &>/dev/null && notify-send -a Starhaven "$1" "${2:-}" 2>/dev/null || true
}

starhaven_flatpak_install() {
  echo "Installing ${1} from Flathub..."
  flatpak install --system --noninteractive -y flathub "$1"
}

starhaven_nerdfont_install() {
  local name=$1 dir=$HOME/.local/share/fonts/nerd-$1 tmp
  tmp=$(mktemp -d) || return 1
  echo "Downloading the ${name} Nerd Font..."
  curl -fL --retry 3 -o "$tmp/font.tar.xz" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/v${STARHAVEN_NERDFONTS_VERSION}/${name}.tar.xz" &&
    mkdir -p "$dir" && tar -xJf "$tmp/font.tar.xz" -C "$dir" && fc-cache -f "$dir" >/dev/null
  local status=$?
  rm -rf "$tmp"
  return $status
}

# Homebrew formula; sets Homebrew up on first use. A formula whose command has
# another name than the package Omarchy asks for (helix -> hx) also gets that name.
starhaven_brew_install() {
  local pkg=$1 formula=$2 cmd=${3:-${2##*/}}
  starhaven-brew-setup || return 1
  echo "Installing ${formula} with Homebrew..."
  (cd "$HOME" && "$STARHAVEN_BREW/bin/brew" install "$formula") || return 1
  if [[ $cmd != "$pkg" && -x $STARHAVEN_BREW/bin/$cmd ]] && ! command -v "$pkg" &>/dev/null; then
    mkdir -p "$HOME/.local/bin" && ln -sfn "$STARHAVEN_BREW/bin/$cmd" "$HOME/.local/bin/$pkg"
  fi
}

# starhaven_install <package>: install one package by its route. Fails with a notice
# when it is neither in the image nor routed.
starhaven_install() {
  local pkg=$1
  starhaven_present "$pkg" && return 0
  if ! starhaven_route "$pkg"; then
    echo
    echo "'$pkg' is not part of the Starhaven image and has no other source yet." >&2
    echo "Look for it in Bazaar (Flathub), or try Install > AUR (Arch container)." >&2
    starhaven_notify "Not available: $pkg" "Not in the Starhaven image. Try Bazaar or Install > AUR."
    return 1
  fi
  case $ROUTE in
    flatpak) starhaven_flatpak_install "$TARGET" ;;
    script) echo "Installing ${pkg} with its official installer..."; bash -c "$TARGET" ;;
    nerdfont) starhaven_nerdfont_install "$TARGET" ;;
    home) starhaven-home-app install "$TARGET" ;;
    brew) starhaven_brew_install "$pkg" "$TARGET" "$CHECK" ;;
    aur) starhaven-aur install "$pkg" ;;
    edition)
      echo
      echo "'$pkg' is part of the Starhaven ${TARGET^^} edition and cannot be added to this one." >&2
      echo "Switching edition keeps your home folder; see /usr/share/doc/starhaven/editions.md." >&2
      starhaven_notify "Part of the ${TARGET^^} edition: $pkg" "Not in this edition of Starhaven."
      return 1
      ;;
    skip) return 0 ;;
    *) echo "Unknown route '$ROUTE' for $pkg" >&2; return 1 ;;
  esac
}

# starhaven_remove <package>: undo starhaven_install.
starhaven_remove() {
  local pkg=$1
  if pacman -Q -- "$pkg" &>/dev/null; then
    echo "'$pkg' is part of the Starhaven system image and cannot be removed here." >&2
    return 1
  fi
  starhaven_route "$pkg" || return 0
  case $ROUTE in
    flatpak)
      if starhaven_flatpak_installed "$TARGET"; then
        echo "Removing ${TARGET}..."
        flatpak uninstall --system --noninteractive -y "$TARGET"
      fi
      ;;
    nerdfont) rm -rf "$HOME/.local/share/fonts/nerd-$TARGET" && fc-cache -f >/dev/null ;;
    home) starhaven-home-app remove "$TARGET" ;;
    brew)
      [[ -x $STARHAVEN_BREW/bin/brew ]] && (cd "$HOME" && "$STARHAVEN_BREW/bin/brew" uninstall "$TARGET")
      [[ -L $HOME/.local/bin/$pkg ]] && rm -f "$HOME/.local/bin/$pkg"
      return 0
      ;;
    aur) starhaven-aur remove "$pkg" ;;
    script) echo "'$pkg' was installed into your home folder; remove it with its own uninstaller." >&2 ;;
  esac
}

# starhaven_store: open Bazaar, installing it first when it is missing.
starhaven_store() {
  if ! starhaven_flatpak_installed "$STARHAVEN_STORE_ID"; then
    starhaven_flatpak_install "$STARHAVEN_STORE_ID" || return 1
  fi
  setsid flatpak run "$STARHAVEN_STORE_ID" >/dev/null 2>&1 &
}
