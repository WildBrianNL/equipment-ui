local Settings = require("EquipmentUI/Settings")
local DragAndDrop = require("EquipmentUI/DragAndDrop")

local BG_TEXTURE = getTexture("media/ui/equipmentui/ItemSlot.png")

---@class EquipmentUISkin
local Skin = {}

-- Classic is the original look, kept exactly as it was.
local CLASSIC = {
    fillAlphaOccupied = 0.85,
    fillAlphaEmpty = 0.65,
    texAlphaOccupied = 1,
    texAlphaEmpty = 1,
    borderR = 1, borderG = 1, borderB = 1, borderA = 1,
    borderAOccupied = 1,
    tintOccupied = 1, tintEmpty = 1,
    headerLineAlpha = 1,
    hoverAlpha = 0,
    emptySlotBackgroundAlpha = 0.95,
}

-- Modern gets out of the way of the character. An empty slot is a hint of an
-- edge and nothing else, so what you see is the survivor and the gear actually
-- on them. Worn items keep a plate dark enough to read their icon against.
local MODERN = {
    fillAlphaOccupied = 0.5,
    fillAlphaEmpty = 0,
    texAlphaOccupied = 1,
    texAlphaEmpty = 0.12,
    borderR = 0.62, borderG = 0.65, borderB = 0.7, borderA = 0.14,
    borderAOccupied = 0.9,
    tintOccupied = 1.55, tintEmpty = 0.45,
    headerLineAlpha = 0.3,
    hoverAlpha = 0.22,
    emptySlotBackgroundAlpha = 0,
}

-- Invisible is only pleasant until you need to put something somewhere. The
-- moment an item is picked up, or the mouse or the controller lands on a slot,
-- the whole grid comes back so it stays obvious where things go. The colour
-- coding for a valid target and for a conflict is drawn by the slots on top of
-- this, and is untouched by the skin.
local MODERN_REVEALED = {}
for key, value in pairs(MODERN) do
    MODERN_REVEALED[key] = value
end
MODERN_REVEALED.fillAlphaEmpty = 0.35
MODERN_REVEALED.texAlphaEmpty = 0.75
MODERN_REVEALED.borderA = 0.65
MODERN_REVEALED.emptySlotBackgroundAlpha = 0.5

---@return table the values that apply to headers and other non-slot drawing
function Skin.get()
    return Settings.MODERN_SKIN and MODERN or CLASSIC
end

--- The values one slot should draw itself with.
---@param occupied boolean does the slot hold an item
---@param revealed boolean|nil hovered, controller-focused, or otherwise asked for
---@param keepVisible boolean|nil slot that never fades out (the hotbar row)
---@return table
function Skin.forSlot(occupied, revealed, keepVisible)
    if not Settings.MODERN_SKIN then
        return CLASSIC
    end
    if occupied then
        return MODERN
    end
    if revealed or keepVisible or DragAndDrop.isDragging() then
        return MODERN_REVEALED
    end
    return MODERN
end

---@param ui ISUIElement
---@param width number
---@param height number
---@param occupied boolean
---@param tint table
---@param hovered boolean|nil
---@param keepVisible boolean|nil
local function drawFrame(ui, width, height, occupied, tint, hovered, keepVisible)
    local s = Skin.forSlot(occupied, hovered, keepVisible)
    local t = occupied and s.tintOccupied or s.tintEmpty
    local fillAlpha = occupied and s.fillAlphaOccupied or s.fillAlphaEmpty
    local texAlpha = occupied and s.texAlphaOccupied or s.texAlphaEmpty

    if fillAlpha > 0 then
        ui:drawRect(0, 0, width, height, fillAlpha, 0, 0, 0)
    end
    if texAlpha > 0 then
        ui:drawTextureScaled(BG_TEXTURE, 0, 0, width, height, texAlpha,
            math.min(1, tint.r * t), math.min(1, tint.g * t), math.min(1, tint.b * t))
    end
    if hovered and s.hoverAlpha > 0 then
        ui:drawRect(1, 1, width - 2, height - 2, s.hoverAlpha, 1, 1, 1)
    end

    local borderAlpha = occupied and s.borderAOccupied or s.borderA
    if borderAlpha > 0 then
        ui:drawRectBorder(0, 0, width, height, borderAlpha, s.borderR, s.borderG, s.borderB)
    end
end

--- The fill, slot texture and border that every equipment slot draws.
---@param ui ISUIElement
---@param width number
---@param height number
---@param occupied boolean
---@param tint table color to tint the slot texture with
---@param hovered boolean|nil
function Skin.drawSlot(ui, width, height, occupied, tint, hovered)
    drawFrame(ui, width, height, occupied, tint, hovered)
end

--- Hotbar slots always used the empty fill in the classic look, occupied or
--- not. Only the modern skin tells the two apart. They sit below the doll on
--- bare panel, not over the character, so they never fade out: an empty row
--- under the "Hotbar" header would just read as broken.
---@param ui ISUIElement
---@param size number
---@param occupied boolean
---@param tint table
---@param hovered boolean|nil
function Skin.drawHotbarSlot(ui, size, occupied, tint, hovered)
    drawFrame(ui, size, size, Settings.MODERN_SKIN and occupied, tint, hovered, true)
end

return Skin
