#!/bin/sh
# Build Equipment UI and stage it for the in-game Workshop uploader.
#
#   mod/EquipmentUI  --check.py-->  dist/EquipmentUI  -->  ~/Zomboid/Workshop/EquipmentUI
#
# Same shape as the other mods here, and the same traps: mod.info has to exist in
# the build subfolder as well as the root, preview.png has to be exactly 256x256,
# and workshop.txt has to be plain ASCII and under 8000 characters or the upload
# fails with no useful message.
set -e
cd "$(dirname "$0")/.."
UP="$HOME/Zomboid/Workshop/EquipmentUI"

# B42 finds a mod through its build subfolder, and so does the uploader: with
# only a root mod.info it refuses with "Your mod is missing a mod.info file".
cp mod/EquipmentUI/mod.info mod/EquipmentUI/42/mod.info

# common/ChangeLog.txt is generated from the version blocks in workshop.txt, so
# there is one changelog rather than two that drift. Chuckleberry Finn's alert
# system reads it and shows the release notes in game. Before the checks: one of
# them compares the newest entry against modversion.
echo "changelog:"
python3 build/changelog.py

echo "checks:"
python3 build/check.py mod/EquipmentUI

rm -rf dist
mkdir -p dist/EquipmentUI/Contents/mods
cp -R mod/EquipmentUI dist/EquipmentUI/Contents/mods/EquipmentUI
cp art/preview.png dist/EquipmentUI/preview.png

python3 - <<'PY'
import struct, sys
w, h = struct.unpack(">II", open("dist/EquipmentUI/preview.png", "rb").read(24)[16:24])
if (w, h) != (256, 256):
    sys.exit("  ABORT: preview.png is %dx%d" % (w, h))
print("  preview.png 256x256 ok")
PY

# Two ways an upload fails with nothing useful in the message:
#   non-ASCII -> the game's parser gives up and publishes the item with no
#                title, description or preview, silently.
#   over 8000 -> Steam refuses the update with "result=8", which reads as
#                "file not found" and is nothing of the sort.
python3 - <<'PY'
import sys
t = open("build/workshop.txt", encoding="utf-8").read()
bad = sorted({c for c in t if ord(c) > 126})
if bad:
    sys.exit("  ABORT: workshop.txt bevat niet-ASCII: %r" % bad)

body = "\n".join(l[len("description="):] for l in t.splitlines()
                 if l.startswith("description="))
# Steam's limit is 8000, but a browser textarea submits every newline as CRLF,
# so pasting into the web editor costs one extra byte per line.
crlf = len(body) + body.count("\n")
if crlf > 8000:
    sys.exit("  ABORT: omschrijving is %d tekens als CRLF, Steam kapt bij 8000" % crlf)
print("  workshop.txt ok: ASCII, %d tekens (%d als CRLF)" % (len(body), crlf))
PY

# workshop.txt carries the item id once Steam assigns one. Publishing again with
# an empty id= creates a SECOND item instead of updating the first.
mkdir -p "$UP"
if grep -q '^id=[0-9]' build/workshop.txt; then
    # build/ has the id under version control, so it wins. Preferring the staged
    # copy instead meant every description edit was silently thrown away here.
    cp build/workshop.txt /tmp/eq-workshop.txt
    echo "  workshop.txt uit build/ ($(grep '^id=' build/workshop.txt))"
elif [ -f "$UP/workshop.txt" ] && grep -q '^id=[0-9]' "$UP/workshop.txt"; then
    # No id in build/ yet: keep this description, take the id Steam wrote back.
    ID=$(grep '^id=' "$UP/workshop.txt")
    sed "s|^id=.*|$ID|" build/workshop.txt > /tmp/eq-workshop.txt
    echo "  $ID overgenomen uit de staging, beschrijving uit build/"
else
    cp build/workshop.txt /tmp/eq-workshop.txt
    echo "  workshop.txt aangemaakt (id= nog leeg, dit wordt een NIEUW item)"
fi
rm -rf "$UP"
cp -R dist/EquipmentUI "$UP"
cp /tmp/eq-workshop.txt "$UP/workshop.txt"
find "$UP" -name '._*' -delete 2>/dev/null || true

# The game does not load anything out of the Workshop folder, that one only
# feeds the uploader. Testing in singleplayer needs the mod in mods/.
LOCAL="$HOME/Zomboid/mods/EquipmentUI"
rm -rf "$LOCAL"
cp -R mod/EquipmentUI "$LOCAL"
find "$LOCAL" -name '._*' -delete 2>/dev/null || true

echo
echo "klaar:"
echo "  spelen:   $LOCAL"
echo "  uploaden: $UP"
