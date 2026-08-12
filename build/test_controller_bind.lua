-- Self-check for the controller toggle bind. Run with: lua build/test_controller_bind.lua
--
-- Build 42 turned the joypad constants into enum values, and this option kept
-- handing the comparison a number. A number never equals an enum value, so the
-- toggle did nothing for every controller player, on every button, and said
-- nothing about it. What is pinned here is that the option resolves to the
-- button on its own row and that it never hands back a number again.

local SETTINGS_PATH = "mod/EquipmentUI/42/media/lua/client/EquipmentUI/Settings.lua"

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

-- Stand-ins for the game's enum values: distinct objects, never numbers, which
-- is the whole point.
local NAMES = { "AButton", "BButton", "XButton", "YButton", "LBumper",
                "RBumper", "Back", "Start", "LStickButton", "RStickButton" }

check(Settings:getToggleUiControllerButton() == nil,
    "geen Joypad-tabel: geeft nil, geen fout")

Joypad = {}
for _, name in ipairs(NAMES) do
    Joypad[name] = setmetatable({}, { __tostring = function() return name end })
end

check(#Settings.CONTROLLER_BINDS == #NAMES,
    "de bindlijst heeft " .. #NAMES .. " knoppen", #Settings.CONTROLLER_BINDS)

for index, name in ipairs(NAMES) do
    Settings:applyToggleUiControllerBind(index)
    local button = Settings:getToggleUiControllerButton()
    check(button == Joypad[name],
        string.format("keuze %d levert %s", index, name), tostring(button))
    check(type(button) ~= "number",
        string.format("keuze %d is geen getal", index), type(button))
end

-- The one from the bug report.
Settings:applyToggleUiControllerBind(10)
check(Settings:getToggleUiControllerButton() == Joypad.RStickButton,
    "R3 uit het bugrapport komt uit op RStickButton")

-- A saved value from a future version with more buttons must not brick the bind.
Settings:applyToggleUiControllerBind(99)
check(Settings:getToggleUiControllerButton() ~= nil,
    "een keuze buiten de lijst valt terug op de standaard")

print(failures == 0 and "\nRESULT: alles ok" or ("\nRESULT: " .. failures .. " fout"))
os.exit(failures == 0 and 0 or 1)
