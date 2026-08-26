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
import struct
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


def hidden_items_with_an_icon():
    """Worn items the game flags hidden, that do carry an icon after all.

    The doll skips hidden items because every one of them is a body state,
    not equipment, and none of them ship an icon, so a slot holding one drew
    the missing-texture question mark. If a build ever gives one a picture
    that reasoning stops holding and the filter starts hiding something a
    player could have seen.
    """
    scripts = GAME / "media/scripts"
    if not scripts.is_dir():
        return None
    item = re.compile(r"\bitem\s+(\w+)\s*\{(.*?)\n\s*\}", re.S)
    found = []
    for path in scripts.rglob("*.txt"):
        text = path.read_text(errors="replace")
        for match in item.finditer(text):
            body = match.group(2)
            if re.search(r"^\s*hidden\s*=\s*true", body, re.M | re.I) \
               and re.search(r"^\s*Icon\s*=", body, re.M):
                found.append(match.group(1))
    return found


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
    by_lang = {}
    for path in langs:
        raw = path.read_text(encoding="utf-8")
        # PZ's reader allows the trailing comma vanilla itself ships; json does not.
        try:
            data = json.loads(re.sub(r",(\s*})", r"\1", raw))
        except Exception as e:
            check(False, "%s parseert" % path.parent.name, str(e)[:60])
            continue
        check(bool(data), "%s heeft sleutels (%d)" % (path.parent.name, len(data)))
        by_lang[path.parent.name] = data
        if path.parent.name == "EN":
            en = data

    # Elke taal moet dezelfde sleutels hebben als EN. Een nieuwe optie belandt
    # anders in EN en in niets anders, en dat valt pas op als iemand in die taal
    # speelt: 3.3.0 shipte zo met een optielabel dat maar in twee talen bestond.
    gaps = {lang: sorted(set(en) - set(data))
            for lang, data in sorted(by_lang.items()) if set(en) - set(data)}
    check(not gaps, "elke taal heeft dezelfde sleutels als EN (%d)" % len(en),
          "; ".join("%s mist %s" % (lang, ", ".join(keys[:3])) for lang, keys in list(gaps.items())[:3]))

    extra = {lang: sorted(set(data) - set(en))
             for lang, data in sorted(by_lang.items()) if set(data) - set(en)}
    check(not extra, "geen sleutels die EN niet kent",
          "; ".join("%s: %s" % (lang, ", ".join(keys[:3])) for lang, keys in list(extra.items())[:3]))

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

    iconed = hidden_items_with_an_icon()
    if iconed is not None:
        check(not iconed, "geen enkel verborgen item heeft een icoon",
              "deze wel, dus de doll verbergt nu iets zichtbaars: %s"
              % ", ".join(sorted(iconed)[:6]))

    # --- packaging ---------------------------------------------------------
    for rel in ("mod.info", "42/mod.info"):
        check((root / rel).exists(), "%s aanwezig" % rel,
              "zonder deze weigert de Workshop-uploader de mod")

    info = (root / "mod.info").read_text(encoding="utf-8")
    # Its own id, not the original's: the two are separate Workshop items and
    # sharing an id would make them mutually exclusive for no good reason.
    check("id=EquipmentUI_B42" in info, "eigen mod-id")

    # Chuckleberry Finn's alert system draws this next to the mod's name in its
    # changelog panel: it reads modInfo:getIcon() and hands the path straight to
    # getTexture. No icon line means no logo, and nothing anywhere says so.
    # Both folders, because the uploader copies mod.info into 42/ as well.
    if "icon=" in info:
        name = re.search(r"^icon=(.+)$", info, re.M).group(1).strip()
        missing = [str(rel) for rel in ("", "42")
                   if not (root / rel / name).exists()]
        check(not missing, "icoon %s ligt naast beide mod.info" % name,
              "ontbreekt in: %s" % ", ".join(m or "de wortel" for m in missing))
        icon = root / name
        if icon.exists():
            width, height = struct.unpack(">II", icon.read_bytes()[16:24])
            check(width == height and width <= 64,
                  "icoon is vierkant en klein genoeg (%dx%d)" % (width, height),
                  "de mods die dit systeem gebruiken leveren 32x32")
    else:
        check(False, "mod.info noemt een icon", "zonder icon= toont het alert-paneel geen logo")
    opts = (root / "42/media/lua/client/EquipmentUI/ModOptions.lua").read_text(encoding="utf-8")
    check('MOD_ID = "EquipmentUI_B42"' in opts and "ModOptions:create(MOD_ID" in opts,
          "mod-opties op hetzelfde eigen id",
          "anders vecht dit met het origineel om dezelfde opgeslagen instellingen")
    check("pzversion=42.20" in info, "richt op B42.20+")

    # De Lua houdt zijn eigen versietabel bij. Die stond twee majors achter op
    # mod.info, dus wie hem uitlas kreeg het verkeerde antwoord.
    declared = re.search(r"modversion=(\d+)\.(\d+)\.(\d+)", info)
    vfile = root / "42/media/lua/client/EquipmentUI/EquipmentUI.lua"
    lua_version = re.search(r"major\s*=\s*(\d+).*?minor\s*=\s*(\d+).*?revision\s*=\s*(\d+)",
                            vfile.read_text(encoding="utf-8"), re.S)
    check(bool(declared and lua_version) and declared.groups() == lua_version.groups(),
          "EquipmentUI.lua meldt dezelfde versie als mod.info",
          "mod.info %s, Lua %s" % (declared.groups() if declared else "?",
                                   lua_version.groups() if lua_version else "?"))

    check((root / "LICENSE").exists(), "LICENSE meegeleverd",
          "MIT eist dat de vermelding bij het werk blijft")
    lic = (root / "LICENSE").read_text(encoding="utf-8") if (root / "LICENSE").exists() else ""
    check("Notloc" in lic, "originele auteur staat in de LICENSE")

    # B41 leftovers would load alongside the B42 folder and fight it.
    for dead in ("42.13", "media"):
        check(not (root / dead).exists(), "geen %s/ meer (alleen B42.20+)" % dead)

    # common/ is the same trap with one exception. Chuckleberry Finn's alert
    # system reads a mod's changelog out of it, and that is a text file the game
    # never loads, so it cannot fight the B42 folder the way stray Lua would.
    # Anything else appearing in there is the old problem coming back.
    common = root / "common"
    if common.exists():
        strays = sorted(p.name for p in common.rglob("*")
                        if p.is_file() and p.name != "ChangeLog.txt")
        check(not strays, "common/ bevat alleen ChangeLog.txt",
              "en verder: %s" % ", ".join(strays[:5]))
    else:
        check(True, "geen common/ meer (alleen B42.20+)")

    print()
    if FAILED:
        sys.exit("RESULT: %d controle(s) gefaald" % len(FAILED))
    print("RESULT: alles ok")


if __name__ == "__main__":
    main(sys.argv[1])
