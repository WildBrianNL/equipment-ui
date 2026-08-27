-- Self-check for hiding worn items from the inventory list.
-- Run with: lua build/test_hide_equipped.lua
--
-- This file has now been wrong in both directions, so both are pinned here.
--
-- Once it kept its own copy of the list and put that back after the draw, and
-- the game rebuilds the list from inside the draw, so every rebuild that
-- happened there was discarded. An eaten item sat in the list at zero weight
-- until something else forced a refresh.
--
-- Before that, the fix for the discarded rebuild let the rest of the draw run
-- on the unfiltered list, so worn items flashed back in while a bottle emptied.
--
-- The stand-in below is vanilla's shape, not vanilla: refreshContainer builds a
-- fresh list, and renderdetails calls refreshContainer when the container is
-- dirty, which is the line the whole thing turns on.

local PATCH = "mod/EquipmentUI/42/media/lua/client/EquipmentUI/Patches/ISInventoryPane_hide_equipped_items.lua"

local failures = 0
local function check(ok, label, detail)
    print(string.format("  %-4s %s%s", ok and "PASS" or "FAIL", label,
        ok and "" or ("  <- " .. tostring(detail))))
    if not ok then failures = failures + 1 end
end

local SETTINGS = { HIDE_EQUIPPED_ITEMS = true, InventoryTetris = nil }

_G.require = function(name)
    if name == "EquipmentUI/Settings" then return SETTINGS end
    return {}
end

local started
_G.Events = { OnGameStart = { Add = function(_, fn) started = fn end } }
-- PZ passes the table as self, so Add(self, fn) lands the function in arg two.
_G.Events.OnGameStart.Add = function(fn) started = fn end

--- The contents of the container, as the game would stack them.
local world = {}

_G.ISInventoryPane = {}

--- Stands in for vanilla. Throws the old list away and builds a new one, the
--- way the real one does, so anything holding the old table is holding a table
--- that is no longer the list.
function ISInventoryPane:refreshContainer()
    self.itemslist = {}
    for _, entry in ipairs(world) do
        table.insert(self.itemslist, entry)
    end
    self.rebuilds = (self.rebuilds or 0) + 1
end

function ISInventoryPane:updateScrollbars()
    self.scrollbarsUpdated = (self.scrollbarsUpdated or 0) + 1
end

function ISInventoryPane:renderdetails()
    -- The line this all turns on: vanilla rebuilds mid-draw when dirty.
    if self.drawDirty then
        self.drawDirty = false
        self:refreshContainer()
    end
    -- Whatever the list is at this point is what the player sees.
    self.drawnList = self.itemslist
end

assert(loadfile(PATCH))()
assert(started, "the patch never registered its OnGameStart handler")
started()

local function newPane()
    local pane = { parent = { onCharacter = true } }
    setmetatable(pane, { __index = ISInventoryPane })
    return pane
end

local function names(list)
    local out = {}
    for _, entry in ipairs(list or {}) do out[#out+1] = entry.name end
    table.sort(out)
    return table.concat(out, ",")
end

world = {
    { name = "apple" },
    { name = "jacket", equipped = true },
    { name = "hammer", inHotbar = true },
    { name = "nails" },
}

-- 1. The plain case.
local pane = newPane()
pane:refreshContainer()
check(names(pane.itemslist) == "apple,nails",
    "gedragen en hotbar-spullen staan niet in de lijst", names(pane.itemslist))

-- 2. A rebuild from inside the draw has to survive it. This is the eaten item
--    that lingered: the list changed halfway through and the change was lost.
pane = newPane()
pane:refreshContainer()
world = { { name = "nails" }, { name = "jacket", equipped = true } }
pane.drawDirty = true
pane:renderdetails()
check(names(pane.itemslist) == "nails",
    "een verversing tijdens het tekenen blijft staan", names(pane.itemslist))

-- 3. And what the player was shown that same frame has to be the filtered list,
--    not the raw rebuild. This is the flicker while drinking.
check(names(pane.drawnList) == "nails",
    "en wat er dat frame getekend is, is ook gefilterd", names(pane.drawnList))

-- 4. Option off: vanilla's list, untouched.
SETTINGS.HIDE_EQUIPPED_ITEMS = false
world = { { name = "apple" }, { name = "jacket", equipped = true } }
pane = newPane()
pane:refreshContainer()
check(names(pane.itemslist) == "apple,jacket",
    "met de optie uit blijft de lijst compleet", names(pane.itemslist))

-- 5. Switching the option while the window is open rebuilds once.
SETTINGS.HIDE_EQUIPPED_ITEMS = true
local before = pane.rebuilds
pane:renderdetails()
check(pane.rebuilds == before + 1, "de optie omzetten bouwt de lijst opnieuw op",
    "rebuilds ging van " .. before .. " naar " .. tostring(pane.rebuilds))
check(names(pane.itemslist) == "apple", "en meteen gefilterd", names(pane.itemslist))

-- 6. A container that is not the player's own is nobody's business.
SETTINGS.HIDE_EQUIPPED_ITEMS = true
world = { { name = "apple" }, { name = "jacket", equipped = true } }
local loot = newPane()
loot.parent.onCharacter = false
loot:refreshContainer()
check(names(loot.itemslist) == "apple,jacket",
    "een kist of ander vak wordt niet gefilterd", names(loot.itemslist))

print(failures == 0 and "\nRESULT: alles ok" or ("\nRESULT: " .. failures .. " fout"))
os.exit(failures == 0 and 0 or 1)
