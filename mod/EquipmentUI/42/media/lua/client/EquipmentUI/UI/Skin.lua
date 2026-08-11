local Settings = require("EquipmentUI/Settings")

local BG_TEXTURE = getTexture("media/ui/equipmentui/ItemSlot.png")

---@class EquipmentUISkin
local Skin = {}

-- Classic is the original look, kept exactly as it was.
-- Modern softens the hard white borders, dims empty slots so worn gear reads
-- first, and adds a hover highlight.
local CLASSIC = {
    fillAlphaOccupied = 0.85,
    fillAlphaEmpty = 0.65,
    borderR = 1, borderG = 1, borderB = 1, borderA = 1,
    borderAOccupied = 1,
    tintOccupied = 1, tintEmpty = 1,
    headerLineAlpha = 1,
    hoverAlpha = 0,
    emptySlotBackgroundAlpha = 0.95,
}

local MODERN = {
    fillAlphaOccupied = 0.55,
    fillAlphaEmpty = 0.8,
    -- Empty slots sink into the panel, worn gear sits on a lighter plate with a
    -- brighter edge. That contrast is the whole point of the skin.
    borderR = 0.45, borderG = 0.48, borderB = 0.52, borderA = 0.55,
    borderAOccupied = 0.95,
    tintOccupied = 1.55, tintEmpty = 0.45,
    headerLineAlpha = 0.3,
    hoverAlpha = 0.18,
    emptySlotBackgroundAlpha = 0.75,
}

---@return table
function Skin.get()
    return Settings.MODERN_SKIN and MODERN or CLASSIC
end

---@param ui ISUIElement
---@param width number
---@param height number
---@param fillAlpha number
---@param tint table
---@param hovered boolean|nil
local function drawFrame(ui, width, height, occupied, fillAlpha, tint, hovered)
    local s = Skin.get()
    local t = occupied and s.tintOccupied or s.tintEmpty
    ui:drawRect(0, 0, width, height, fillAlpha, 0, 0, 0)
    ui:drawTextureScaled(BG_TEXTURE, 0, 0, width, height, 1,
        math.min(1, tint.r * t), math.min(1, tint.g * t), math.min(1, tint.b * t))
    if hovered and s.hoverAlpha > 0 then
        ui:drawRect(1, 1, width - 2, height - 2, s.hoverAlpha, 1, 1, 1)
    end
    local borderAlpha = occupied and s.borderAOccupied or s.borderA
    ui:drawRectBorder(0, 0, width, height, borderAlpha, s.borderR, s.borderG, s.borderB)
end

--- The dark fill, slot texture and border that every equipment slot draws.
---@param ui ISUIElement
---@param width number
---@param height number
---@param occupied boolean
---@param tint table color to tint the slot texture with
---@param hovered boolean|nil
function Skin.drawSlot(ui, width, height, occupied, tint, hovered)
    local s = Skin.get()
    drawFrame(ui, width, height, occupied, occupied and s.fillAlphaOccupied or s.fillAlphaEmpty, tint, hovered)
end

--- Hotbar slots always used the empty fill in the classic look, occupied or
--- not. Only the modern skin tells the two apart.
---@param ui ISUIElement
---@param size number
---@param occupied boolean
---@param tint table
---@param hovered boolean|nil
function Skin.drawHotbarSlot(ui, size, occupied, tint, hovered)
    local s = Skin.get()
    local modern = Settings.MODERN_SKIN
    local fill = (modern and occupied) and s.fillAlphaOccupied or s.fillAlphaEmpty
    drawFrame(ui, size, size, modern and occupied, fill, tint, hovered)
end

return Skin
