#!/usr/bin/env python3
"""Convert the mod's translations from B41 .txt tables to B42 .json.

TWO PROBLEMS, ONE PASS.

**The .txt files do not parse.** Eleven of the thirteen are missing a comma after
their first entry, which in Lua table syntax ends the table early and makes the
whole file a syntax error. The game then has no strings at all for that language
and every getText() falls back to printing its own key, which is what "the text
stopped working" looks like from the outside. `luac -p` reports it on line 3 of
each file.

**B42 moved to JSON.** Vanilla ships 1248 .json translation files against 2 .txt,
so the .txt path is on its way out and there is no reason for a B42-only mod to
stay on it.

Parsing is done with a regex for `KEY = "value"` pairs rather than by evaluating
the table, precisely because the tables do not evaluate. That also means a file
with a missing comma converts cleanly instead of having to be hand-repaired
first.

Output matches vanilla's own style, trailing comma included: PZ's reader is
lenient and the files it ships all look like that.
"""
import json
import pathlib
import re
import sys

# `KEY = "value"` with the value possibly containing escaped quotes. Anything
# else on the line (comments, stray commas, the table header) is ignored.
PAIR = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"((?:[^"\\]|\\.)*)"', re.M)


def convert(txt_path: pathlib.Path) -> dict:
    text = txt_path.read_text(encoding="utf-8-sig", errors="replace")
    pairs = {}
    for key, value in PAIR.findall(text):
        # The table header (UI_EN = {) has no quoted value, so it never matches.
        pairs[key] = value
    return pairs


def write_json(path: pathlib.Path, pairs: dict) -> None:
    lines = ["{"]
    for key, value in pairs.items():
        lines.append("    %s: %s," % (json.dumps(key), json.dumps(value, ensure_ascii=False)))
    lines.append("}")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main(root: str) -> None:
    translate = pathlib.Path(root) / "media/lua/shared/Translate"
    if not translate.is_dir():
        sys.exit("geen Translate-map onder %s" % root)

    reference = None
    total = 0
    for txt in sorted(translate.rglob("UI_*.txt")):
        pairs = convert(txt)
        if not pairs:
            sys.exit("GEEN sleutels uit %s, dat kan niet kloppen" % txt)

        out = txt.parent / "UI.json"
        write_json(out, pairs)
        txt.unlink()

        # EN is the reference: every other language may have fewer keys, but a
        # language with keys EN does not have is a typo somewhere.
        if txt.parent.name == "EN":
            reference = set(pairs)
        total += 1
        print("  %-6s %3d sleutels" % (txt.parent.name, len(pairs)))

    if reference is None:
        sys.exit("geen EN-bestand gevonden")

    print("\n%d talen omgezet, EN heeft %d sleutels" % (total, len(reference)))


if __name__ == "__main__":
    main(sys.argv[1])
