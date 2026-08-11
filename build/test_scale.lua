-- Self-check for the ui scale layout. Run with: lua build/test_scale.lua
--
-- Two things are pinned here, both of which have already broken once.
--
-- The dispatch: callbacks registered on OnScaleChanged create slots, and every
-- new slot subscribes to that same list. Walking the live list while it grows
-- silently skips subscribers, which left half the panel at the old scale.
--
-- The numbers: the layout below 1x has to keep clear of a font that does not
-- scale, and 1x itself has to stay exactly where it is.

local SETTINGS_PATH = "mod/EquipmentUI/42/media/lua/client/EquipmentUI/Settings.lua"

-- Stubs. headerClearance is already guarded with pcall, so leaving the text
-- manager out is the same situation as the game still loading: it falls back
-- to a 14px font, which is what the expectations below assume.
getActivatedMods = function()
    return { contains = function() return false end }
end

local failures = 0
local function check(ok, label, detail)
    print(string.format("  %-4s %s%s", ok and "PASS" or "FAIL", label,
        ok and "" or ("  <- " .. tostring(detail))))
    if not ok then failures = failures + 1 end
end

local Settings = assert(loadfile(SETTINGS_PATH))()

-- --- dispatch ------------------------------------------------------------

local fired = {}
local function subscriber(name)
    return function() fired[name] = (fired[name] or 0) + 1 end
end

-- The first one behaves like BodySlotDisplay: it builds slots, and those slots
-- subscribe from inside the dispatch that is already running.
table.insert(Settings.OnScaleChanged, function()
    fired.builder = (fired.builder or 0) + 1
    table.insert(Settings.OnScaleChanged, subscriber("newborn"))
    table.insert(Settings.OnScaleChanged, subscriber("newborn2"))
end)
for i = 1, 6 do
    table.insert(Settings.OnScaleChanged, subscriber("slot" .. i))
end

Settings:applyScale(1.5)

check(fired.builder == 1, "de bouwer draaide", fired.builder)
local missed = {}
for i = 1, 6 do
    if fired["slot" .. i] ~= 1 then table.insert(missed, i) end
end
check(#missed == 0, "elke bestaande subscriber draaide precies een keer",
    "overgeslagen: " .. table.concat(missed, ", "))
check(not fired.newborn and not fired.newborn2,
    "wie zich tijdens de dispatch aanmeldt draait pas de volgende keer")

Settings:applyScale(1.5)
check(fired.newborn == 1, "en dan wel", fired.newborn)

-- --- layout numbers ------------------------------------------------------

local FONT = 14
local clearance = Settings.HEADER_LINE_Y + FONT / 2 + 6
local textBottom = Settings.HEADER_LINE_Y + FONT / 2

Settings:applyScale(1)
check(Settings.EQUIPMENT_UI_Y_OFFSET == 24, "1x: de pop staat nog op 24",
    Settings.EQUIPMENT_UI_Y_OFFSET)
check(Settings.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET == 332, "1x: de rijen eronder nog op 332",
    Settings.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET)
check(Settings.HOTBAR_SLOT_Y_OFFSET == 26, "1x: de hotbar nog op 26",
    Settings.HOTBAR_SLOT_Y_OFFSET)

for _, scale in ipairs({ 0.5, 0.75, 1, 1.25, 1.5, 2, 4 }) do
    Settings:applyScale(scale)

    -- The head slot sits 4 above the doll and must clear the header text.
    local headSlotTop = 4 * scale + Settings.EQUIPMENT_UI_Y_OFFSET
    check(headSlotTop > textBottom,
        string.format("%gx: de kop raakt de bovenste rij niet", scale),
        headSlotTop .. " vs tekst tot " .. textBottom)

    -- The rows under the doll must start below the doll's feet.
    local dollBottom = Settings.EQUIPMENT_UI_Y_OFFSET + Settings.DOLL_HEIGHT * scale
    check(Settings.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET >= dollBottom,
        string.format("%gx: de losse rijen staan onder de pop", scale),
        Settings.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET .. " vs pop tot " .. dollBottom)

    -- And the hotbar slots below their own header.
    check(Settings.HOTBAR_SLOT_Y_OFFSET >= clearance,
        string.format("%gx: de hotbar staat onder zijn kop", scale),
        Settings.HOTBAR_SLOT_Y_OFFSET .. " vs " .. clearance)
end

print(failures == 0 and "\nRESULT: alles ok" or ("\nRESULT: " .. failures .. " fout"))
os.exit(failures == 0 and 0 or 1)
