# Shared helpers for the build steps. Sourced, no shebang.

# pkglist <file>: one package per line, without comments and blank lines.
pkglist() {
    sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | grep -v '^$' || true
}
