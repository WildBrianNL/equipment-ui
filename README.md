# Equipment UI, continued for Build 42.20+

A Tarkov/STALKER style paper doll equipment panel for Project Zomboid.

Originally by **Notloc**, discontinued and released under the MIT licence. This
repository is that mod brought up to Build 42.20 and kept updated. All of the
design and essentially all of the code is Notloc's; see [LICENSE](LICENSE).

Original: [Workshop 2950902979](https://steamcommunity.com/sharedfiles/filedetails/?id=2950902979)

## What was wrong

**The text was gone.** Eleven of the thirteen translation files were missing a
comma after their first entry. In Lua table syntax that closes the table early
and makes the whole file a syntax error, so the game loaded no strings for that
language and every label printed its own key instead. `luac -p` reports it on
line 3 of each file. Only PTBR and RU parsed.

The fix is both halves at once: `build/translations.py` reads the pairs with a
regex rather than by evaluating the table, precisely because the tables do not
evaluate, and writes Build 42's JSON format. Vanilla ships 1248 `.json`
translation files against 2 `.txt`, so there was no reason for a B42-only mod to
stay on the old format.

**Build 42 armour had no slots.** The mod knew 83 equipment locations; B42.20 has
114. The 31 it lacked were almost entirely the armour layer added in Build 42:
cuirass, gorget, shoulder, elbow, fore-arm, thigh, knee, calf and gaiter pieces,
plus codpiece and make-up. Those items were worn but appeared nowhere on the
doll, and nothing anywhere said so. They are now folded into the slot a player
would look in, rather than given slots of their own, which would have changed the
layout.

`BANDAGE`, `WOUND` and `ZED_DMG` are still deliberately absent. They are body
states, not equipment.

## What was already fine

Worth recording, because it is what the update did *not* have to touch. All 28
Lua files parse. Every vanilla function the mod hooks still exists in 42.20:
`ISInventoryPage:createChildren`, the four joypad and mouse-outside handlers,
`ISInventoryPane:refreshContainer`, `renderdetails` and `updateTooltip`, and
`ISHotbar:refresh`. Every game global it calls still exists.

One small drift: the mod's own `doTooltipForItem` is a copy of vanilla's tooltip
logic from an earlier build, and vanilla has since added key-to-door highlighting
that the copy does not have. Not a crash, and only while the pointer is over the
equipment panel.

## Layout

```
mod/EquipmentUI/
  mod.info            also copied into 42/ by the build
  LICENSE             MIT ships with the mod, as MIT requires
  poster.png
  42/media/...        the only code path; B41 and 42.13 folders are gone
build/
  build.sh            checks, packages, stages for the uploader
  check.py            see below
  translations.py     one-off .txt to .json conversion, kept for the record
  test_*.lua          self-checks, one per bug that already shipped once
  workshop.txt        Steam listing, id= filled in on first publish
```

## Building

```sh
sh build/build.sh
```

Stages `~/Zomboid/Workshop/EquipmentUI` for the in-game Workshop uploader.

## What the checks catch

`check.py` exists for the failures that are silent:

- A translation file that does not parse. This is how the mod broke in the first
  place, and nothing in any log mentions it.
- A body location the game has and the slot table does not, which means an item
  is worn and shown nowhere.
- A slot for a location the game no longer has.
- A `getText` key defined in neither this mod nor vanilla.
- A leftover `.txt` translation, a missing `mod.info` in `42/`, a missing
  `LICENSE`, or a stray B41 folder.

## Traps

- **`mod.info` must be in `42/` as well as the root**, or the uploader refuses
  with "Your mod is missing a mod.info file".
- **`preview.png` must be exactly 256x256**, or Steam fails at the last step.
- **Non-ASCII in `workshop.txt`** makes the game's parser give up and publish the
  item with no title, description or preview, with no error anywhere.
- **Over 8000 characters** of description makes Steam refuse with `result=8`,
  which reads as "file not found" and is nothing of the sort.
- **The mod id is `EquipmentUI_B42`**, not the original's. That keeps the two
  Workshop items independent, but it also means the game will load both if both
  are enabled and you will get two panels. The mod options namespace was renamed
  to match, so a user coming from the original starts at default settings once.
