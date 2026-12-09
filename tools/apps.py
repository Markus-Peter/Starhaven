#!/usr/bin/env python3
"""Turn apps/apps.tsv into what the image build uses, per edition.

  python3 tools/apps.py generate          write build_files/generated/<edition>/ and apps/README.md
  python3 tools/apps.py check             fail when the generated files are out of date
  python3 tools/apps.py check --menu F    also check the menu entries against Omarchy's menu file

build_files/generated/<edition>/
  software.txt   packages 65-software.sh installs into the image
  routes.tsv     /usr/share/starhaven/routes.tsv: how Omarchy's package requests are served
  menu.json      menu entries to hide (read by build_files/menu-patch.py)
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TABLE = ROOT / "apps" / "apps.tsv"
OUT = ROOT / "build_files" / "generated"
EDITIONS = ["mini", "dx", "gamer"]
HARDWARE = ["all", "tuxedo", "rog"]
SOURCES = ["image", "flatpak", "home", "script", "brew", "aur", "nerdfont", "skip", "hide"]
COLUMNS = ["id", "name", "source", "target", "edition", "hardware", "omarchy", "menu", "check", "else"]
# Menu entries Starhaven adds itself (build_files/menu-patch.json).
OWN_MENU = {"install.editor.vscodium"}
WHERE = {
    "image": "in the image",
    "flatpak": "Flatpak (Flathub)",
    "home": "vendor download into the home folder",
    "script": "vendor installer",
    "brew": "Homebrew",
    "aur": "Arch container (Omarchy repo / AUR)",
    "nerdfont": "font download into the home folder",
    "skip": "not needed",
    "hide": "not offered",
}


def load():
    rows, errors = [], []
    for number, line in enumerate(TABLE.read_text(encoding="utf-8").split("\n"), 1):
        if not line.strip() or line.startswith("#"):
            continue
        cells = line.split("\t")
        if len(cells) != len(COLUMNS):
            errors.append(f"line {number}: {len(cells)} columns, expected {len(COLUMNS)}")
            continue
        row = {k: ("" if v == "-" else v.strip()) for k, v in zip(COLUMNS, cells)}
        row["line"] = number
        rows.append(row)

    seen_ids, seen_pkgs, seen_menu = set(), {}, {}
    for row in rows:
        where = f"line {row['line']} ({row['id']})"
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", row["id"]):
            errors.append(f"{where}: bad id")
        if row["id"] in seen_ids:
            errors.append(f"{where}: id used twice")
        seen_ids.add(row["id"])
        if row["source"] not in SOURCES:
            errors.append(f"{where}: unknown source '{row['source']}'")
        if row["edition"] not in EDITIONS:
            errors.append(f"{where}: unknown edition '{row['edition']}'")
        if row["hardware"] not in HARDWARE:
            errors.append(f"{where}: unknown hardware '{row['hardware']}'")
        if row["source"] in ("image", "flatpak", "home", "script", "brew", "aur", "nerdfont") and not row["target"]:
            errors.append(f"{where}: source '{row['source']}' needs a target")
        if row["source"] in ("script", "brew") and not row["check"]:
            errors.append(f"{where}: source '{row['source']}' needs a check command")
        if row["source"] == "flatpak" and not re.fullmatch(r"[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+){2,}", row["target"]):
            errors.append(f"{where}: '{row['target']}' is not a Flatpak app ID")
        if row["source"] in ("image", "aur", "brew"):
            for name in row["target"].split():
                if not re.fullmatch(r"[A-Za-z0-9@._+/-]+", name):
                    errors.append(f"{where}: bad package name '{name}'")
        other = row["else"]
        if other and row["source"] != "image":
            errors.append(f"{where}: 'else' is only for image rows")
        if other and other not in ("notice", "hide", "skip") and not re.fullmatch(r"flatpak:[A-Za-z0-9_.-]+", other):
            errors.append(f"{where}: bad 'else' value '{other}'")
        for name in row["omarchy"].split():
            if name in seen_pkgs:
                errors.append(f"{where}: Omarchy package '{name}' already answered by {seen_pkgs[name]}")
            seen_pkgs[name] = row["id"]
        for entry in row["menu"].split():
            if entry in seen_menu:
                errors.append(f"{where}: menu entry '{entry}' already used by {seen_menu[entry]}")
            seen_menu[entry] = row["id"]
    if errors:
        sys.exit("apps.tsv:\n  " + "\n  ".join(errors))
    return rows


def in_image(row, edition, hardware="all"):
    return (row["source"] == "image"
            and EDITIONS.index(row["edition"]) <= EDITIONS.index(edition)
            and row["hardware"] in ("all", hardware))


def generate(rows, edition):
    software, routes, hidden = [], [], []
    for row in rows:
        names = row["omarchy"].split()
        entries = row["menu"].split()
        source = row["source"]
        if in_image(row, edition):
            software += [p for p in row["target"].split() if p not in software]
            hidden += entries
        elif source == "image":
            other = row["else"] or "notice"
            if other == "hide":
                hidden += entries
            for name in names:
                if other.startswith("flatpak:"):
                    routes.append((name, "flatpak", other.split(":", 1)[1], ""))
                elif other == "skip":
                    routes.append((name, "skip", "", ""))
                else:
                    routes.append((name, "edition", row["edition"], ""))
        elif source == "hide":
            hidden += entries
        elif source == "aur":
            # The container installs the package Omarchy asks for, by that name.
            for name in names:
                routes.append((name, "aur", name, ""))
        else:
            for name in names:
                routes.append((name, source, row["target"], row["check"]))

    out = {}
    out["software.txt"] = (
        f"# Generated by tools/apps.py from apps/apps.tsv - edition {edition}. Do not edit.\n"
        + "\n".join(software) + "\n")
    lines = [
        f"# Generated by tools/apps.py from apps/apps.tsv - edition {edition}. Do not edit.",
        "# How Omarchy's package requests are served on Starhaven (read-only system image).",
        "# package<TAB>route<TAB>target<TAB>check   - read by /usr/lib/starhaven/pkg.sh",
        "# Packages in the image are found by pacman and need no row.",
    ]
    lines += ["\t".join(r).rstrip("\t") for r in sorted(routes)]
    out["routes.tsv"] = "\n".join(lines) + "\n"
    out["menu.json"] = json.dumps({e: {"when": "false"} for e in sorted(set(hidden))}, indent=2) + "\n"
    return out


def readme(rows):
    lines = [
        "# Starhaven apps",
        "",
        "Generated by `tools/apps.py` from `apps/apps.tsv`. Edit the table, not this file.",
        "",
        "Where each app comes from. Editions: mini < dx < gamer (a bigger edition has everything of the smaller ones).",
        "",
    ]
    for source in SOURCES:
        group = [r for r in rows if r["source"] == source]
        if not group:
            continue
        lines += [f"## {WHERE[source][0].upper()}{WHERE[source][1:]}", ""]
        if source == "image":
            lines += ["| App | Packages | From edition | In smaller editions |", "|---|---|---|---|"]
            for r in group:
                other = r["else"] or "notice"
                other = {"notice": "notice: part of a bigger edition", "hide": "hidden", "skip": "not needed"}.get(other, other.replace("flatpak:", "Flatpak "))
                lines.append(f"| {r['name']} | `{r['target']}` | {r['edition']} | {'-' if r['edition'] == 'mini' else other} |")
        elif source in ("hide", "skip"):
            lines += ["| App | Omarchy packages |", "|---|---|"]
            for r in group:
                lines.append(f"| {r['name']} | {('`' + r['omarchy'] + '`') if r['omarchy'] else '-'} |")
        else:
            lines += ["| App | Source | Omarchy package |", "|---|---|---|"]
            for r in group:
                lines.append(f"| {r['name']} | `{r['target']}` | `{r['omarchy']}` |")
        lines.append("")
    return "\n".join(lines)


def files(rows):
    result = {ROOT / "apps" / "README.md": readme(rows)}
    for edition in EDITIONS:
        for name, text in generate(rows, edition).items():
            result[OUT / edition / name] = text
    return result


def main():
    args = sys.argv[1:]
    if not args or args[0] not in ("generate", "check"):
        sys.exit(__doc__)
    rows = load()
    wanted = files(rows)
    if args[0] == "generate":
        for path, text in wanted.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
        print(f"{len(rows)} apps -> {len(wanted)} files")
        return
    stale = [str(p.relative_to(ROOT)) for p, text in wanted.items()
             if not p.exists() or p.read_text(encoding="utf-8") != text]
    if stale:
        sys.exit("out of date (run: python3 tools/apps.py generate):\n  " + "\n  ".join(stale))
    if "--menu" in args:
        menu = pathlib.Path(args[args.index("--menu") + 1]).read_text(encoding="utf-8")
        keys = set(re.findall(r'^\s*"([^"]+)":\s*\{', menu, re.M)) | OWN_MENU
        missing = sorted({e for r in rows for e in r["menu"].split()} - keys)
        if missing:
            sys.exit("menu entries not in Omarchy's menu:\n  " + "\n  ".join(missing))
    print(f"apps.tsv ok: {len(rows)} apps, generated files up to date")


if __name__ == "__main__":
    main()
