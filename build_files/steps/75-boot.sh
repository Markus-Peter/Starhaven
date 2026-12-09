#!/usr/bin/env bash
# Boot: systemd-boot's menu (5 seconds, current image and rollback) and the boot
# splash (Plymouth with a placeholder logo, a big X; the real logo comes from the
# themes project). The initramfs is built afterwards, in 80-initramfs.sh.
set -xeuo pipefail

brand=/ctx/build_files/branding

# --- boot menu ---------------------------------------------------------------------
# New installations: bootc copies this loader.conf to the EFI system partition.
grep -qx 'timeout 5' /usr/lib/bootc/install/systemd-boot/loader.conf
# Existing installations: set once as an EFI variable.
test -x /usr/lib/starhaven/boot-timeout
systemctl enable starhaven-boot-timeout.service

# --- kernel arguments: quiet splash --------------------------------------------------
cat /usr/lib/bootc/kargs.d/10-starhaven-splash.toml
python3 -c 'import tomllib,sys; d=tomllib.load(open("/usr/lib/bootc/kargs.d/10-starhaven-splash.toml","rb")); assert d["kargs"]==["quiet","splash","plymouth.use-simpledrm"], d'

# --- Plymouth theme ------------------------------------------------------------------
# Built from Plymouth's own "spinner" theme (two-step module: spinner, password
# prompt), so it fits the installed Plymouth version; only logo, colours and
# positions are ours.
pacman -Q plymouth
ls /usr/share/plymouth/themes
cat /etc/plymouth/plymouthd.conf 2>/dev/null || true
theme=starhaven-placeholder
src=/usr/share/plymouth/themes/spinner
dst=/usr/share/plymouth/themes/${theme}
test -f "${src}/spinner.plymouth"
ls "${src}" | wc -l
rm -rf "${dst}"
cp -a "${src}" "${dst}"
mv "${dst}/spinner.plymouth" "${dst}/${theme}.plymouth"
install -m 0644 "${brand}/plymouth-logo.png" "${dst}/watermark.png"

python3 - "${dst}/${theme}.plymouth" "${dst}" <<'PY'
import sys
path, image_dir = sys.argv[1], sys.argv[2]
want = {
    "Plymouth Theme": {
        "Name": "Starhaven placeholder",
        "Description": "Placeholder boot logo (a big X) with a spinner; the real logo comes from the themes project.",
    },
    "two-step": {
        "ImageDir": image_dir,
        # Tokyo Night background
        "BackgroundStartColor": "0x1a1b26",
        "BackgroundEndColor": "0x1a1b26",
        # logo in the middle, spinner below it
        "WatermarkHorizontalAlignment": ".5",
        "WatermarkVerticalAlignment": ".42",
        "HorizontalAlignment": ".5",
        "VerticalAlignment": ".82",
        "Transition": "none",
    },
}
out, section, seen = [], None, set()
def flush(name):
    for key, value in want.get(name, {}).items():
        if (name, key) not in seen:
            out.append(f"{key}={value}")
for line in open(path, encoding="utf-8").read().split("\n"):
    stripped = line.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        if section is not None:
            while out and not out[-1].strip():
                out.pop()
            flush(section)
            out.append("")
        section = stripped[1:-1]
        out.append(line)
        continue
    key = stripped.split("=", 1)[0] if "=" in stripped else None
    if section in want and key in want[section]:
        out.append(f"{key}={want[section][key]}")
        seen.add((section, key))
    else:
        out.append(line)
if section is not None:
    while out and not out[-1].strip():
        out.pop()
    flush(section)
missing = [s for s in want if not any(l.strip() == f"[{s}]" for l in out)]
assert not missing, f"sections missing in the spinner theme: {missing}"
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
cat "${dst}/${theme}.plymouth"
grep -q '^ModuleName=two-step$' "${dst}/${theme}.plymouth"
grep -q "^ImageDir=${dst}$" "${dst}/${theme}.plymouth"
test -f "${dst}/watermark.png"
compgen -G "${dst}/throbber-*.png" > /dev/null

# Default theme (the plymouth package owns this file; written after it is installed).
install -d /etc/plymouth
cat > /etc/plymouth/plymouthd.conf <<CONF
# Starhaven: boot splash theme (build_files/steps/75-boot.sh).
[Daemon]
Theme=${theme}
ShowDelay=0
CONF
test "$(plymouth-set-default-theme)" = "${theme}"
