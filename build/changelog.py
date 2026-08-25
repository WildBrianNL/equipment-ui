#!/usr/bin/env python3
"""Write common/ChangeLog.txt from the version blocks in build/workshop.txt.

Chuckleberry Finn's "Mod Update and Alert System" (Workshop 3077900375) shows a
changelog panel in the main menu and the escape menu for every enabled mod that
ships one. It asks nothing of us but this file: no Lua, no dependency, no
registration. It scans the mods that are on and reads whichever of
ChangeLog.txt, ChangeLog.md or ChangeLog.bbcode it finds first.

Generated rather than written by hand so there is one changelog, not two that
drift. workshop.txt is the source, this is a rendering of it.

Three things the mod's description does not say and its source does:

  Newest last. It treats alerts[#alerts] as the current version and stores that
  title to work out what a player has already seen. workshop.txt reads newest
  first, so the order is flipped here.

  Header and footer are literal. "[ title ]" on its own line, contents, then
  "[ ------ ]" with exactly six hyphens. The reader's pattern is
  "%[ ([^%]]+)% ](.-)%[ ------ %]" and it matches nothing else.

  The header is what the panel puts on screen, and every mod using this system
  puts the release date there rather than a version number. So the heading in
  workshop.txt carries the date, "Version 3.3.4 - 25 August 2026", and it ends
  up here as "25 August 2026 - v3.3.4". Dates for past releases came from the
  commits that bumped modversion, not from memory.

  A block titled ALERT_CONFIG is config, not an entry. Its lines are
  "key = label = url," and the mod already knows the colours and icons for a
  handful of hosts, Steam among them.

The .txt reader does no BBCode stripping of its own, only the .bbcode one does,
so that happens here.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "build/workshop.txt"
TARGET = ROOT / "mod/EquipmentUI/common/ChangeLog.txt"

FOOTER = "[ ------ ]"


def description(text):
    """The Steam description, one line per description= key."""
    return "\n".join(line[len("description="):] for line in text.splitlines()
                     if line.startswith("description="))


def strip_bbcode(text):
    """Steam markup to something worth reading in a small in-game panel."""
    text = re.sub(r"\[/?list\]", "", text)
    text = re.sub(r"\[\*\]\s*", "- ", text)
    text = re.sub(r"\[url=([^\]]+)\](.*?)\[/url\]", r"\2 (\1)", text)
    text = re.sub(r"\[/?[a-z][a-z0-9]*(=[^\]]*)?\]", "", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def entries(body):
    """Every [h1]Version x[/h1] block, oldest first, as (title, contents)."""
    heads = list(re.finditer(r"^\[h1\]Version ([0-9][0-9.]*)(?:\s*-\s*([^\[]+?))?\[/h1\]$",
                             body, re.M))
    found = []
    for index, head in enumerate(heads):
        stop = heads[index + 1].start() if index + 1 < len(heads) else len(body)
        chunk = body[head.end():stop]
        # Sections are separated by a horizontal rule. Anything after one
        # belongs to the next heading, not to this version.
        chunk = chunk.split("[hr][/hr]")[0]
        contents = strip_bbcode(chunk)
        if contents:
            version, date = head.group(1), head.group(2)
            title = "%s - v%s" % (date.strip(), version) if date else "v" + version
            found.append((title, contents))
    found.reverse()
    return found


def alert_config(text):
    """One button back to the Workshop item, so a reader can go and comment."""
    item = re.search(r"^id=([0-9]+)$", text, re.M)
    if not item:
        return None
    url = "https://steamcommunity.com/sharedfiles/filedetails/?id=" + item.group(1)
    return "steam = Workshop page = %s," % url


def main():
    text = SOURCE.read_text(encoding="utf-8")
    body = description(text)

    blocks = []
    config = alert_config(text)
    if config:
        blocks.append(("ALERT_CONFIG", config))
    blocks.extend(entries(body))

    versions = [title for title, _ in blocks if title != "ALERT_CONFIG"]
    if not versions:
        sys.exit("  ABORT: geen [h1]Version x[/h1] blokken in workshop.txt")

    out = "".join("[ %s ]\n%s\n%s\n" % (title, contents, FOOTER)
                  for title, contents in blocks)

    bad = sorted({c for c in out if ord(c) > 126})
    if bad:
        sys.exit("  ABORT: ChangeLog.txt bevat niet-ASCII: %r" % bad)

    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(out, encoding="utf-8")
    print("  ChangeLog.txt: %d versies, %s bovenaan, %s onderaan"
          % (len(versions), versions[0], versions[-1]))


if __name__ == "__main__":
    main()
