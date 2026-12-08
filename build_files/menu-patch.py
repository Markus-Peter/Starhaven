#!/usr/bin/env python3
"""Patch Omarchy's menu (omarchy-menu.jsonc) entry by entry.

  menu-patch.py <omarchy-menu.jsonc> <patch.json>

The menu file has one entry per line: "key": {...},  The patch maps keys to
fields to set; a field set to null is removed. Every key must exist, so an
Omarchy update that renames an entry fails the build instead of passing silently.
"""
import json
import re
import sys

menu_path, patch_path = sys.argv[1], sys.argv[2]
patch = json.load(open(patch_path))
line_re = re.compile(r'^(\s*)"([^"]+)":\s*(\{.*\})(\s*,?)\s*$')

lines = open(menu_path, encoding="utf-8").read().split("\n")
done = set()
for i, line in enumerate(lines):
    m = line_re.match(line)
    if not m or m.group(2) not in patch:
        continue
    indent, key, obj, comma = m.groups()
    entry = json.loads(obj)
    for field, value in patch[key].items():
        if value is None:
            entry.pop(field, None)
        else:
            entry[field] = value
    lines[i] = f'{indent}"{key}": {json.dumps(entry, ensure_ascii=False, separators=(",", ":"))}{comma}'
    done.add(key)
    print(f"patched {key}")

missing = set(patch) - done
if missing:
    sys.exit(f"menu-patch: entries not found: {sorted(missing)}")
open(menu_path, "w", encoding="utf-8").write("\n".join(lines))
