-- Self-check for common/ChangeLog.txt. Run with: lua build/test_changelog.lua
--
-- The file is only useful if somebody else's parser reads it, so this does not
-- invent a format to test against. Both patterns below are copied verbatim out
-- of chuckleberryFinnModding_modChangelog.lua in "Mod Update and Alert System"
-- (Workshop 3077900375), which is the only thing that reads this file.
--
-- What it pins: the blocks parse at all, the newest version is last (the mod
-- takes alerts[#alerts] as current and stores that title to work out what a
-- player has already seen, so a wrong order means everyone sees an old entry
-- flagged as new), and the ALERT_CONFIG block is config rather than an entry.

local CHANGELOG = "mod/EquipmentUI/common/ChangeLog.txt"
local MOD_INFO = "mod/EquipmentUI/mod.info"

-- chuckleberryFinnModding_modChangelog.lua, fetchMod()
local BLOCK = "%[ ([^%]]+)% ](.-)%[ ------ %]"
-- chuckleberryFinnModding_modChangelog.lua, parseModAlertConfig()
local CONFIG = "(%w+)%s*=%s*([^=]+)%s*=%s*([^,]+),?"

local failures = 0
local function check(ok, label, detail)
    print(string.format("  %-4s %s%s", ok and "PASS" or "FAIL", label,
        ok and "" or ("  <- " .. tostring(detail))))
    if not ok then failures = failures + 1 end
end

local function slurp(path)
    local handle = assert(io.open(path, "r"), "kan " .. path .. " niet openen")
    local text = handle:read("*a")
    handle:close()
    return text
end

local text = slurp(CHANGELOG)

local alerts, config = {}, nil
for title, contents in string.gmatch(text, BLOCK) do
    if title == "ALERT_CONFIG" then
        config = contents
    else
        table.insert(alerts, { title = title, contents = contents })
    end
end

check(#alerts > 0, "de blokken parsen met het patroon van de alert-mod",
    "geen enkel [ x ] ... [ ------ ] blok herkend")

-- Every block in the file must come back out. One malformed footer and the
-- pattern swallows the next entry whole without complaining. Footers look like
-- headers to a bracket count, so they are told apart on their contents.
local opened, closed = 0, 0
for inner in text:gmatch("%[ ([^%]]+) %]") do
    if inner:match("^%-+$") then closed = closed + 1 else opened = opened + 1 end
end
check(opened == closed, "elke kop heeft een voet (" .. opened .. ")",
    opened .. " koppen, " .. closed .. " voeten")
check(opened == #alerts + (config and 1 or 0),
    "geen blok verdwenen in het parsen",
    opened .. " in het bestand, " .. #alerts .. " alerts + config eruit")

for _, alert in ipairs(alerts) do
    check(alert.contents:match("%S") ~= nil,
        "versie " .. alert.title .. " heeft inhoud", "leeg blok")
end

-- The whole point of the ordering. The mod reads the last one as current.
-- The header shows the release date, the way every other mod using this system
-- writes it, with the version after it so the entry is still identifiable.
local newest = alerts[#alerts] and alerts[#alerts].title or ""
local declared = slurp(MOD_INFO):match("modversion=([0-9][0-9.]*)")
check(newest:find("v" .. declared, 1, true) ~= nil,
    "de onderste entry is de versie uit mod.info (" .. tostring(declared) .. ")",
    "onderaan staat " .. newest)
check(newest:match("^%d+ %a+ %d%d%d%d") ~= nil,
    "de onderste entry begint met een datum",
    "de alert-mod toont deze kop letterlijk: " .. newest)

--- Only the version out of "25 August 2026 - v3.3.4", or the dates would be
--- compared as if they were version numbers.
local function toNumbers(title)
    local parts = {}
    for piece in tostring(title):match("v([%d.]+)$"):gmatch("%d+") do
        table.insert(parts, tonumber(piece))
    end
    return parts
end

local ascending = true
for i = 2, #alerts do
    local previous, current = toNumbers(alerts[i-1].title), toNumbers(alerts[i].title)
    for slot = 1, math.max(#previous, #current) do
        local a, b = previous[slot] or 0, current[slot] or 0
        if a ~= b then
            if a > b then ascending = false end
            break
        end
    end
end
check(ascending, "de versies lopen op, oudste bovenaan",
    "de alert-mod zou dan de verkeerde entry als nieuw tonen")

check(config ~= nil, "er is een ALERT_CONFIG blok")
if config then
    local buttons = 0
    for key, title, url in string.gmatch(config, CONFIG) do
        buttons = buttons + 1
        check(url:match("^https://") ~= nil,
            "knop " .. key .. " (" .. title:gsub("%s+$", "") .. ") heeft een https-url", url)
    end
    check(buttons > 0, "de config levert minstens een knop op",
        "het patroon van de alert-mod herkent er geen")
end

check(not text:find("%["  .. "b%]"), "geen BBCode meer in de tekst",
    "de .txt-lezer strijkt die niet glad, alleen de .bbcode-lezer doet dat")

print(failures == 0 and "\nRESULT: alles ok" or ("\nRESULT: " .. failures .. " fout"))
os.exit(failures == 0 and 0 or 1)
