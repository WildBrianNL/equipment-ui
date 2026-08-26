---@diagnostic disable: need-check-nil, param-type-mismatch

local EQUIPMENT_UI_SETTINGS = require ("EquipmentUI/Settings")

local MOD_ID = "EquipmentUI_B42"
local SCALE_KEY = "EQUIPMENT_UI_SCALE"
local LEGACY_SCALE_KEY = "EQUIPMENT_UI_SCALE_INDEX" -- fixed 0.5x steps, up to v3.0.0

local SCALE_MIN = 0.5
local SCALE_MAX = 4.0
local SCALE_STEP = 0.25
local DEFAULT_SCALE = 1.0

-- Explicit list, so the dropdown index is never used as a scale multiplier again
local SCALES = {}
for i = 0, math.floor((SCALE_MAX - SCALE_MIN) / SCALE_STEP + 0.5) do
    table.insert(SCALES, SCALE_MIN + i * SCALE_STEP)
end

---@param scale number
---@return string
local function scaleLabel(scale)
    if scale == math.floor(scale) then
        return string.format("%dx", scale)
    end
    return (string.format("%.2f", scale):gsub("0$", "")) .. "x"
end

---@param scale number
---@return number index into SCALES, clamped
local function scaleToIndex(scale)
    local index = math.floor((scale - SCALE_MIN) / SCALE_STEP + 0.5) + 1
    return math.max(1, math.min(#SCALES, index))
end

--- Puts every side panel back where it started: docked to the inventory, open,
--- and following it again.
---
--- This exists because of a bug report that ended with the words "is there a
--- way to force them to re-sync?", from someone who had already been through
--- the mod settings looking for one. A panel that has been popped out is a
--- window of its own by design, and the button that attaches it again is on the
--- panel itself, which is no help at all if you did not know it was popped out.
--- So the answer lives where the question was asked.
---
--- Does nothing from the main menu, there is no character to reset yet.
local function resetPanelLayout()
    for playerNum = 0, 3 do
        local player = getSpecificPlayer(playerNum)
        if player then
            -- Both records: the game keeps a separate layout for controllers.
            for _, postfix in ipairs({ "", "_controller" }) do
                local stored = player:getModData()["EquipmentUILayout" .. postfix]
                if stored then
                    stored.isDocked = true
                    stored.isClosed = false
                end
            end

            local page = getPlayerInventory(playerNum)
            local manager = page and page.notlocSidePanelManager
            if manager then
                for _, pair in ipairs(manager.sidePanelData) do
                    local panel = pair.sidePanel
                    -- onPopoutOrAttach toggles, so only when it is out.
                    if not panel.isDocked then
                        panel:onPopoutOrAttach()
                    end
                    panel.isClosed = false
                    panel:setVisible(page:isVisible())
                end
            end
        end
    end
end

local EquipmentUIModOptions = PZAPI.ModOptions:create(MOD_ID, getText("UI_optionscreen_binding_EquipmentUI"))

local hideEquippedItemsTickBox = EquipmentUIModOptions:addTickBox("HIDE_EQUIPPED_ITEMS", getText("UI_equipment_options_hide_equipped_items"), false, getText("UI_equipment_options_hide_equipped_items_tooltip"))
local hideHotbarTickBox = EquipmentUIModOptions:addTickBox("HIDE_HOTBAR", getText("UI_equipment_options_hide_hotbar"), false, getText("UI_equipment_options_hide_hotbar_tooltip"))
local modernSkinTickBox = EquipmentUIModOptions:addTickBox("MODERN_SKIN", getText("UI_equipment_options_modern_skin"), false, getText("UI_equipment_options_modern_skin_tooltip"))
local colorblindPaletteTickBox = EquipmentUIModOptions:addTickBox("COLORBLIND_PALETTE", getText("UI_equipment_options_colorblind_palette"), false, getText("UI_equipment_options_colorblind_palette_tooltip"))

EquipmentUIModOptions:addButton("RESET_PANEL_LAYOUT", getText("UI_equipment_options_reset_layout"), getText("UI_equipment_options_reset_layout_tooltip"), function()
    pcall(resetPanelLayout)
end)

local uiScaleDropdown = EquipmentUIModOptions:addComboBox(SCALE_KEY, getText("UI_equipment_options_scale"), getText("UI_equipment_options_scale_tooltip"))
for _, scale in ipairs(SCALES) do
    uiScaleDropdown:addItem(scaleLabel(scale), scale == DEFAULT_SCALE)
end

-- Built from the bind list itself, so the position the option saves always
-- means the button on the same row. Two hand-kept lists is how the toggle came
-- to be bound to something else entirely.
local toggleUiControllerBindDropdown = EquipmentUIModOptions:addComboBox("TOGGLE_UI_CONTROLLER_BIND_INDEX", getText("UI_equipment_options_toggle_ui_controller_bind"), getText("UI_equipment_options_toggle_ui_controller_bind_tooltip"))
for index, bind in ipairs(EQUIPMENT_UI_SETTINGS.CONTROLLER_BINDS) do
    toggleUiControllerBindDropdown:addItem(bind.label, index == EQUIPMENT_UI_SETTINGS.DEFAULT_CONTROLLER_BIND)
end

function EquipmentUIModOptions:apply()
    -- Order matters. applyScale is the one that fires OnScaleChanged, and that
    -- callback rebuilds the hotbar and the slot rows, so every flag it reads
    -- has to be set before it runs. With applyScale first, turning the hotbar
    -- back on rebuilt it while HIDE_HOTBAR was still true and the slots stayed
    -- gone until the next option change.
    local hideEquippedItems = self:getOption("HIDE_EQUIPPED_ITEMS"):getValue()
    EQUIPMENT_UI_SETTINGS:applyHideEquippedItems(hideEquippedItems)

    EQUIPMENT_UI_SETTINGS:applyHideHotbar(self:getOption("HIDE_HOTBAR"):getValue())
    EQUIPMENT_UI_SETTINGS:applyModernSkin(self:getOption("MODERN_SKIN"):getValue())
    EQUIPMENT_UI_SETTINGS:applyColorblindPalette(self:getOption("COLORBLIND_PALETTE"):getValue())

    local scale = SCALES[self:getOption(SCALE_KEY):getValue()] or DEFAULT_SCALE
    EQUIPMENT_UI_SETTINGS:applyScale(scale)

    local toggleUiControllerBindIndex = self:getOption("TOGGLE_UI_CONTROLLER_BIND_INDEX"):getValue()
    EQUIPMENT_UI_SETTINGS:applyToggleUiControllerBind(toggleUiControllerBindIndex)
end

--- Reads a value straight out of ModOptions.ini, so we can tell a saved setting
--- apart from a default. PZAPI only hands us the merged result.
---@param optionId string
---@return number|nil
local function readSavedValue(optionId)
    local reader = getFileReader("ModOptions.ini", true)
    if not reader then return nil end

    local value = nil
    while true do
        local line = reader:readLine()
        if line == nil then break end
        local parts = luautils.split(line, "|")
        if parts[2] == MOD_ID and parts[3] == optionId then
            value = tonumber(parts[4])
        end
    end
    reader:close()

    return value
end

--- Players updating from an older version have their scale stored as an index
--- into the old 0.5x-step dropdown. Convert it once, then forget about it.
local function migrateLegacyScale()
    if readSavedValue(SCALE_KEY) then
        return -- already saved with the new option
    end

    local legacyIndex = readSavedValue(LEGACY_SCALE_KEY)
    if not legacyIndex then
        return -- fresh install, the default stands
    end

    uiScaleDropdown:setValue(scaleToIndex(legacyIndex * 0.5))

    -- Drop the old line, PZAPI writes unknown options back out on save
    for i = #PZAPI.ModOptions.OtherOptions, 1, -1 do
        if string.find(PZAPI.ModOptions.OtherOptions[i], "|" .. MOD_ID .. "|" .. LEGACY_SCALE_KEY .. "|", 1, true) then
            table.remove(PZAPI.ModOptions.OtherOptions, i)
        end
    end
end

-- I don't remember why I had to do it this way
local og_load = PZAPI.ModOptions.load
function PZAPI.ModOptions:load()
    og_load(self)
    pcall(migrateLegacyScale)
    pcall(function ()
        EquipmentUIModOptions:apply()
    end)
end

return EquipmentUIModOptions
