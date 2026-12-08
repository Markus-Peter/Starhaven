# Starhaven package routing, shared by the Omarchy command replacements.
# Sourced, no shebang. Routes: /usr/share/starhaven/routes.tsv

STARHAVEN_ROUTES=${STARHAVEN_ROUTES:-/usr/share/starhaven/routes.tsv}
STARHAVEN_NERDFONTS_VERSION=3.5.1
STARHAVEN_STORE_ID=io.github.kolunmi.Bazaar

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

# starhaven_install <package>: install one package by its route. Fails with a notice
# when it is neither in the image nor routed.
starhaven_install() {
  local pkg=$1
  starhaven_present "$pkg" && return 0
  if ! starhaven_route "$pkg"; then
    echo
    echo "'$pkg' is not part of the Starhaven image and has no other source yet." >&2
    echo "Look for it in Bazaar (Flathub), or add it to the image's package list." >&2
    starhaven_notify "Not available: $pkg" "Not in the Starhaven image. Try Bazaar (Flathub)."
    return 1
  fi
  case $ROUTE in
    flatpak) starhaven_flatpak_install "$TARGET" ;;
    script) echo "Installing ${pkg} with its official installer..."; bash -c "$TARGET" ;;
    nerdfont) starhaven_nerdfont_install "$TARGET" ;;
    skip) return 0 ;;
    *) echo "Unknown route '$ROUTE' for $pkg" >&2; return 1 ;;
  esac
}

# starhaven_store: open Bazaar, installing it first when it is missing.
starhaven_store() {
  if ! starhaven_flatpak_installed "$STARHAVEN_STORE_ID"; then
    starhaven_flatpak_install "$STARHAVEN_STORE_ID" || return 1
  fi
  setsid flatpak run "$STARHAVEN_STORE_ID" >/dev/null 2>&1 &
}
