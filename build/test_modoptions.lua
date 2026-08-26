-- Self-check for the UI scale option and the migration of settings saved by
-- older versions. Run with: lua build/test_modoptions.lua
--
-- Stubs just enough of the game and PZAPI to load ModOptions.lua outside PZ.

local MOD_OPTIONS_PATH = "mod/EquipmentUI/42/media/lua/client/EquipmentUI/ModOptions.lua"
local SETTINGS_PATH = "mod/EquipmentUI/42/media/lua/client/EquipmentUI/Settings.lua"

-- The ini the stubbed getFileReader serves, set per test case
local iniLines = {}

_G.getText = function(key) return key end
_G.getActivatedMods = function() return { contains = function() return false end } end

-- The real settings module rather than a hand written double. ModOptions reads
-- the controller bind list straight out of it, and a fake of that list is
-- exactly the kind of second copy that drifts.
local settings = assert(loadfile(SETTINGS_PATH))()
_G.require = function() return settings end

_G.luautils = {
    split = function(str, sep)
        local out = {}
        for part in string.gmatch(str .. sep, "(.-)" .. sep) do table.insert(out, part) end
        return out
    end,
}

_G.getFileReader = function()
    local i = 0
    return {
        readLine = function() i = i + 1 return iniLines[i] end,
        close = function() end,
    }
end

local function makeOption(kind, value)
    local option = { type = kind, value = value, selected = 1, values = {} }
    option.addItem = function(self, name, isSelected)
        table.insert(self.values, name)
        if isSelected then self.selected = #self.values end
    end
    option.getValue = function(self)
        if kind == "combobox" then return self.selected end
        return self.value
    end
    option.setValue = function(self, v)
        if kind == "combobox" then self.selected = v else self.value = v end
    end
    return option
end

_G.PZAPI = { ModOptions = { Dict = {}, OtherOptions = {}, load = function() end } }
function PZAPI.ModOptions:create(id)
    local options = { dict = {} }
    options.getOption = function(self, key) return self.dict[key] end
    options.addTickBox = function(self, key, _name, value, tooltip)
        self.dict[key] = makeOption("tickbox", value)
        self.dict[key].tooltip = tooltip
        return self.dict[key]
    end
    options.addComboBox = function(self, key, _name, tooltip)
        self.dict[key] = makeOption("combobox")
        self.dict[key].tooltip = tooltip
        return self.dict[key]
    end
    -- A button has no value to read back, only a label, a tooltip and something
    -- to run. Kept so the click can be fired from here without a game.
    options.addButton = function(self, key, _name, tooltip, onclick)
        self.dict[key] = makeOption("button")
        self.dict[key].tooltip = tooltip
        self.dict[key].onclick = onclick
        return self.dict[key]
    end
    PZAPI.ModOptions.Dict[id] = options
    return options
end

local modOptions = dofile(MOD_OPTIONS_PATH)
local scaleOption = modOptions:getOption("EQUIPMENT_UI_SCALE")

-- The dropdown covers 0.5x to 4.0x in 0.25x steps
assert(#scaleOption.values == 15, "expected 15 scale options, got " .. #scaleOption.values)
assert(scaleOption.values[1] == "0.5x", scaleOption.values[1])
assert(scaleOption.values[2] == "0.75x", scaleOption.values[2])
assert(scaleOption.values[3] == "1x", scaleOption.values[3])
assert(scaleOption.values[4] == "1.25x", scaleOption.values[4])
assert(scaleOption.values[5] == "1.5x", scaleOption.values[5])
assert(scaleOption.values[15] == "4x", scaleOption.values[15])
assert(scaleOption.selected == 3, "1x should be the default")

-- The controller dropdown is generated from the bind list, so the position the
-- option saves is always the button on that same row.
local bindOption = modOptions:getOption("TOGGLE_UI_CONTROLLER_BIND_INDEX")
assert(#bindOption.values == #settings.CONTROLLER_BINDS,
       "expected " .. #settings.CONTROLLER_BINDS .. " buttons, got " .. #bindOption.values)
assert(bindOption.values[10] == settings.CONTROLLER_BINDS[10].label, bindOption.values[10])
assert(bindOption.selected == settings.DEFAULT_CONTROLLER_BIND,
       "default bind should be selected, got " .. bindOption.selected)

local function loadWith(lines)
    iniLines = lines
    PZAPI.ModOptions.OtherOptions = {}
    for _, line in ipairs(lines) do table.insert(PZAPI.ModOptions.OtherOptions, line) end
    PZAPI.ModOptions:load()
    return settings.SCALE
end

-- Fresh install: nothing saved, default scale
assert(loadWith({}) == 1.0, "fresh install should be 1x, got " .. tostring(settings.SCALE))

-- Updating from the old 0.5x-step dropdown, where the index was the scale * 2
local legacy = "combobox|EquipmentUI_B42|EQUIPMENT_UI_SCALE_INDEX|"
assert(loadWith({legacy .. "1"}) == 0.5, "legacy 1 should stay 0.5x")
assert(loadWith({legacy .. "2"}) == 1.0, "legacy 2 should stay 1x")
assert(loadWith({legacy .. "3"}) == 1.5, "legacy 3 should stay 1.5x")
assert(loadWith({legacy .. "8"}) == 4.0, "legacy 8 should stay 4x")

-- The stale legacy line must not be written back out
assert(#PZAPI.ModOptions.OtherOptions == 0, "legacy option line should be dropped")

-- Once saved under the new key, that value wins and no migration happens
scaleOption.selected = 7 -- 2x
assert(loadWith({"combobox|EquipmentUI_B42|EQUIPMENT_UI_SCALE|7", legacy .. "1"}) == 2.0,
       "a saved new-style scale should not be overwritten by the legacy one")

-- Every option's tooltip has to come from a translation key. The literal
-- placeholder "tooltip" shipped once, on all five of them at the same time, and
-- the option screen dutifully showed it.
for key, option in pairs(modOptions.dict) do
    assert(type(option.tooltip) == "string" and option.tooltip:match("^UI_"),
           key .. " has no translated tooltip, got " .. tostring(option.tooltip))
end

-- The colourblind palette swaps the three drag colours and nothing else. Green
-- against red is the one pair red-green colour blindness cannot separate.
local colorblindOption = modOptions:getOption("COLORBLIND_PALETTE")
assert(colorblindOption, "the colourblind palette option should exist")
assert(settings.GOOD_COLOR.g == 1.0 and settings.BAD_COLOR.r == 1.0, "default palette is green and red")

colorblindOption:setValue(true)
modOptions:apply()
assert(settings.COLORBLIND_PALETTE == true, "the flag should follow the option")
assert(settings.GOOD_COLOR.b > settings.GOOD_COLOR.g, "good should be blue, not green")
assert(settings.BAD_COLOR.r ~= settings.MIDDLE_COLOR.r or settings.BAD_COLOR.g ~= settings.MIDDLE_COLOR.g,
       "the three drag colours must stay distinct")

colorblindOption:setValue(false)
modOptions:apply()
assert(settings.GOOD_COLOR.g == 1.0, "turning it back off restores the original green")

-- The reset button is the answer to "how do I get my panel back", so it has to
-- exist, explain itself, and survive being pressed from the main menu, where
-- there is no character to reset.
local resetButton = modOptions:getOption("RESET_PANEL_LAYOUT")
assert(resetButton, "expected a RESET_PANEL_LAYOUT button")
assert(type(resetButton.onclick) == "function", "the reset button does nothing")
assert(resetButton.tooltip and resetButton.tooltip:match("^UI_"),
    "the reset button needs a translated tooltip, got " .. tostring(resetButton.tooltip))
_G.getSpecificPlayer = function() return nil end
assert(pcall(resetButton.onclick), "pressing reset without a character threw")

print("ok: scale options, legacy migration, tooltips, colourblind palette and reset button")
