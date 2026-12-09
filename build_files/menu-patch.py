#!/usr/bin/env python3
"""Patch Omarchy's menu (omarchy-menu.jsonc) entry by entry.

  menu-patch.py <omarchy-menu.jsonc> [--installed <file>] <patch.json>...

The menu file has one entry per line: "key": {...},
A patch maps keys to fields to set; a field set to null is removed. Every key
must exist, so an Omarchy update that renames an entry fails the build instead
of passing silently. A patch entry with "_after": "<existing key>" is a new
entry, added below that one (icon taken from it unless given).

--installed <file>: package names in the image, one per line. Then
  * install entries whose "disabled" test is `omarchy-pkg-present <packages>`
    with all of them in the image are hidden (nothing to install),
  * remove entries whose "when" test is the same are hidden (image packages
    cannot be removed),
  * submenus under Install/Remove whose entries are all hidden are hidden too.
"""
import json
import re
import sys

args = sys.argv[1:]
installed = None
if "--installed" in args:
    i = args.index("--installed")
    installed = set(open(args[i + 1]).read().split())
    del args[i:i + 2]
menu_path, patch_paths = args[0], args[1:]

line_re = re.compile(r'^(\s*)"([^"]+)":\s*(\{.*\})(\s*,?)\s*$')
present_re = re.compile(r'omarchy-pkg-present ([A-Za-z0-9@._+-]+(?: [A-Za-z0-9@._+-]+)*)')

lines = open(menu_path, encoding="utf-8").read().split("\n")
order, entries, raw = [], {}, {}          # keys in file order; key -> dict; line index -> key
for index, line in enumerate(lines):
    m = line_re.match(line)
    if m:
        order.append(m.group(2))
        entries[m.group(2)] = json.loads(m.group(3))
        raw[index] = m.group(2)

added = {}                                # anchor key -> [new keys]
for path in patch_paths:
    patch = json.load(open(path))
    missing = []
    for key, fields in patch.items():
        fields = dict(fields)
        anchor = fields.pop("_after", None)
        if anchor is not None:
            if anchor not in entries:
                missing.append(f"{key} (after {anchor})")
                continue
            if key not in entries:
                entries[key] = {k: v for k, v in entries[anchor].items() if k in ("icon", "iconFont")}
                added.setdefault(anchor, []).append(key)
                print(f"added {key}")
        elif key not in entries:
            missing.append(key)
            continue
        for field, value in fields.items():
            if value is None:
                entries[key].pop(field, None)
            else:
                entries[key][field] = value
        if anchor is None:
            print(f"patched {key}")
    if missing:
        sys.exit(f"menu-patch: {path}: entries not found: {sorted(missing)}")

all_keys = list(entries)
if installed is not None:
    for key in all_keys:
        entry = entries[key]
        field = "disabled" if key.startswith("install.") else "when" if key.startswith("remove.") else None
        if not field or entry.get("when") == "false":
            continue
        m = present_re.fullmatch(entry.get(field, ""))
        if m and all(p in installed for p in m.group(1).split()):
            entry["when"] = "false"
            print(f"hidden (in the image) {key}")
    changed = True
    while changed:
        changed = False
        for key in all_keys:
            entry = entries[key]
            if key.count(".") < 1 or not key.startswith(("install.", "remove.")):
                continue
            if "action" in entry or "provider" in entry or entry.get("when") == "false":
                continue
            children = [k for k in all_keys if k.startswith(key + ".")]
            if children and all(entries[k].get("when") == "false" for k in children):
                entry["when"] = "false"
                changed = True
                print(f"hidden (empty submenu) {key}")

def render(indent, key, comma):
    return f'{indent}"{key}": {json.dumps(entries[key], ensure_ascii=False, separators=(",", ":"))}{comma}'

out = []
for index, line in enumerate(lines):
    key = raw.get(index)
    if key is None:
        out.append(line)
        continue
    indent, _, _, comma = line_re.match(line).groups()
    new = added.get(key, [])
    out.append(render(indent, key, "," if new else comma))
    for position, new_key in enumerate(new):
        out.append(render(indent, new_key, "," if position < len(new) - 1 else comma))
open(menu_path, "w", encoding="utf-8").write("\n".join(out))
hidden = sorted(k for k in entries if entries[k].get("when") == "false")
print(f"menu: {len(entries)} entries, {len(hidden)} hidden")
