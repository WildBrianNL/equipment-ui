#!/usr/bin/env python3
"""Checks for Equipment UI before it is packaged.

The failures worth guarding against here are the quiet ones. A translation file
that does not parse does not error: every string silently becomes its own key,
which is exactly how the original mod broke. A body location that the game has
and the slot table does not means an item is worn but appears nowhere on the
doll, with nothing in any log to say so.
"""
import json
import os
import pathlib
import re
import subprocess
import sys
import zipfile

FAILED = []

# Override with PZ_HOME if the game lives somewhere other than the Steam default.
GAME = pathlib.Path(
    os.environ.get("PZ_HOME")
    or pathlib.Path.home()
    / "Library/Application Support/Steam/steamapps/common/ProjectZomboid"
    / "Project Zomboid.app/Contents/Java"
)

# Worn states rather than equipment. They belong on a health panel, not here.
NOT_EQUIPMENT = {"BANDAGE", "WOUND", "ZED_DMG"}


def check(ok, label, detail=""):
    print("  %-4s %s%s" % ("PASS" if ok else "FAIL", label, "" if ok else "  <- " + detail))
    if not ok:
        FAILED.append(label)


def game_body_locations():
    """Every ItemBodyLocation the installed game knows about."""
    jar = GAME / "projectzomboid.jar"
    if not jar.exists():
        return None
    out = subprocess.run(
        ["javap", "-cp", str(jar), "-p", "zombie.scripting.objects.ItemBodyLocation"],
        capture_output=True, text=True,
    ).stdout
    return set(re.findall(r"ItemBodyLocation ([A-Z_0-9]+);", out))


def main(root):
    root = pathlib.Path(root)
    lua = sorted(root.rglob("*.lua"))

    if subprocess.run(["which", "luac"], capture_output=True).returncode == 0:
        bad = [p.name for p in lua
               if subprocess.run(["luac", "-p", str(p)], capture_output=True).returncode]
        check(not bad, "alle Lua parseert (%d bestanden)" % len(lua), ", ".join(bad[:4]))

    # The self-checks next to this file. They stub enough of the game to load a
    # module outside PZ, which is the only way to test this code without the
    # game running. Run from the repo root, same as this script.
    if subprocess.run(["which", "lua"], capture_output=True).returncode == 0:
        for test in sorted(pathlib.Path(__file__).parent.glob("test_*.lua")):
            done = subprocess.run(["lua", str(test)], capture_output=True, text=True)
            tail = (done.stdout or done.stderr).strip().splitlines()
            check(done.returncode == 0, test.stem, tail[-1] if tail else "geen uitvoer")

    # --- translations ------------------------------------------------------
    tr = root / "42/media/lua/shared/Translate"
    leftovers = list(tr.rglob("*.txt"))
    check(not leftovers, "geen .txt-vertalingen meer over",
          "B42 leest JSON; deze bleven staan: %s" % [p.name for p in leftovers[:3]])

    langs = sorted(tr.glob("*/UI.json"))
    check(len(langs) >= 10, "vertalingen aanwezig (%d talen)" % len(langs))

    en = {}
    for path in langs:
        raw = path.read_text(encoding="utf-8")
        # PZ's reader allows the trailing comma vanilla itself ships; json does not.
        try:
            data = json.loads(re.sub(r",(\s*})", r"\1", raw))
        except Exception as e:
            check(False, "%s parseert" % path.parent.name, str(e)[:60])
            continue
        check(bool(data), "%s heeft sleutels (%d)" % (path.parent.name, len(data)))
        if path.parent.name == "EN":
            en = data

    # --- keys the code actually asks for -----------------------------------
    used = set()
    for p in lua:
        used |= set(re.findall(r'getText(?:OrNull)?\("([^"]+)"', p.read_text(encoding="utf-8", errors="replace")))
    # A key may legitimately belong to vanilla rather than to this mod, and some
    # are built by concatenation (IGUI_HotbarAttachment_ .. slotType) so only the
    # prefix appears in the source. Both count as defined.
    vanilla_keys = set()
    vtr = GAME / "media/lua/shared/Translate/EN"
    for f in vtr.glob("*.json") if vtr.is_dir() else []:
        vanilla_keys |= set(re.findall(r'"([A-Za-z0-9_]+)"\s*:', f.read_text(encoding="utf-8", errors="replace")))

    def known(key):
        if key in en or key in vanilla_keys:
            return True
        # Concatenated prefix: accept when vanilla has keys starting with it.
        return any(v.startswith(key) for v in vanilla_keys)

    missing = sorted(k for k in used if not known(k))
    check(not missing, "elke opgevraagde sleutel bestaat (%d)" % len(used), ", ".join(missing[:4]))

    # --- body locations ----------------------------------------------------
    slots = root / "42/media/lua/client/EquipmentUI/Definitions/EquipmentSlotDefinitions.lua"
    covered = set(re.findall(r"ItemBodyLocation\.([A-Z_0-9]+)", slots.read_text(encoding="utf-8")))
    game = game_body_locations()
    if game:
        gap = sorted(game - covered - NOT_EQUIPMENT)
        check(not gap, "elke kledinglocatie van de game heeft een slot (%d)" % len(covered),
              "geen slot voor: %s" % ", ".join(gap[:6]))
        stale = sorted(covered - game)
        check(not stale, "geen slots voor locaties die de game niet kent",
              ", ".join(stale[:6]))

    # --- packaging ---------------------------------------------------------
    for rel in ("mod.info", "42/mod.info"):
        check((root / rel).exists(), "%s aanwezig" % rel,
              "zonder deze weigert de Workshop-uploader de mod")

    info = (root / "mod.info").read_text(encoding="utf-8")
    # Its own id, not the original's: the two are separate Workshop items and
    # sharing an id would make them mutually exclusive for no good reason.
    check("id=EquipmentUI_B42" in info, "eigen mod-id")
    opts = (root / "42/media/lua/client/EquipmentUI/ModOptions.lua").read_text(encoding="utf-8")
    check('MOD_ID = "EquipmentUI_B42"' in opts and "ModOptions:create(MOD_ID" in opts,
          "mod-opties op hetzelfde eigen id",
          "anders vecht dit met het origineel om dezelfde opgeslagen instellingen")
    check("pzversion=42.20" in info, "richt op B42.20+")

    check((root / "LICENSE").exists(), "LICENSE meegeleverd",
          "MIT eist dat de vermelding bij het werk blijft")
    lic = (root / "LICENSE").read_text(encoding="utf-8") if (root / "LICENSE").exists() else ""
    check("Notloc" in lic, "originele auteur staat in de LICENSE")

    # B41 leftovers would load alongside the B42 folder and fight it.
    for dead in ("common", "42.13", "media"):
        check(not (root / dead).exists(), "geen %s/ meer (alleen B42.20+)" % dead)

    print()
    if FAILED:
        sys.exit("RESULT: %d controle(s) gefaald" % len(FAILED))
    print("RESULT: alles ok")


if __name__ == "__main__":
    main(sys.argv[1])
