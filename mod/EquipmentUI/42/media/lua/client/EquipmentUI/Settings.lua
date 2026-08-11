local function isModPresent(modId)
    return getActivatedMods():contains(modId) or getActivatedMods():contains("\\"..modId)
end

---@class EquipmentUISettings
---@field public GOOD_COLOR table
---@field public MIDDLE_COLOR table
---@field public BAD_COLOR table
---@field public DOLL_WIDTH number
---@field public DOLL_HEIGHT number
---@field public HEADER_LINE_Y number
---@field public EQUIPMENT_WIDTH number
---@field public EQUIPMENT_UI_X_OFFSET number
---@field public EQUIPMENT_UI_Y_OFFSET number
---@field public EQUIPMENT_UI_BOTTOM_PADDING number
---@field public EQUIPMENT_DYNAMIC_SLOT_MARGIN number
---@field public EQUIPMENT_DYNAMIC_SLOT_X_OFFSET number
---@field public EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET number
---@field public SLOT_SIZE number
---@field public SUPER_SLOT_SIZE number
---@field public SUPER_SLOT_VERTICAL_OFFSET number
---@field public SUPER_SLOT_SUB_ITEM_WIDTH number
---@field public SUB_SLOT_THING number
---@field public WEAPON_SLOT_SIZE number
---@field public WEAPON_SLOT_PRIMARY_SIZE number
---@field public WEAPON_SLOT_SECONDARY_SIZE number
---@field public WEAPON_SLOT_PRIMARY_OFFSET number
---@field public WEAPON_SLOT_SECONDARY_X_OFFSET number
---@field public WEAPON_SLOT_SECONDARY_Y_OFFSET number
---@field public HOTBAR_SLOT_Y_OFFSET number
---@field public HOTBAR_SLOT_MARGIN number
---@field public SCALE number
---@field public HIDE_EQUIPPED_ITEMS boolean
---@field public HIDE_HOTBAR boolean
---@field public MODERN_SKIN boolean
---@field public TOGGLE_UI_CONTROLLER_BIND number
---@field public InventoryTetris any is Inventory Tetris installed?
---@field public OnScaleChanged fun(scale: number)[]
---@field public applyScale fun(self: EquipmentUISettings, scale: number)
---@field public applyHideEquippedItems fun(self: EquipmentUISettings, hide: boolean)
---@field public applyHideHotbar fun(self: EquipmentUISettings, hide: boolean)
---@field public applyModernSkin fun(self: EquipmentUISettings, modern: boolean)
---@field public applyToggleUiControllerBind fun(self: EquipmentUISettings, bindIndex: number)


---@diagnostic disable-next-line: missing-fields
---@type EquipmentUISettings
local EQUIPMENT_UI_SETTINGS = {}

-- The doll art is 123x302 at 1x and every slot is placed against it.
EQUIPMENT_UI_SETTINGS.DOLL_WIDTH = 123
EQUIPMENT_UI_SETTINGS.DOLL_HEIGHT = 302

-- Where a section header draws its line, in unscaled pixels.
EQUIPMENT_UI_SETTINGS.HEADER_LINE_Y = 12

--- Bottom edge of a header's text, plus room to breathe.
---
--- The game's font is a fixed pixel size at any ui scale, so anything that has
--- to clear a header has to ask the font instead of multiplying a constant by
--- the scale. Below 1x that is exactly what went wrong: the layout shrank, the
--- text did not, and the headers ended up sitting on the slots.
---
--- Guarded because applyScale also runs while the game is still starting, when
--- there is no text manager yet. 14 is the usual small font height.
---@return number
local function headerClearance()
    local ok, height = pcall(function()
        return getTextManager():getFontHeight(UIFont.Small)
    end)
    return EQUIPMENT_UI_SETTINGS.HEADER_LINE_Y + ((ok and height or 14) / 2) + 6
end

EQUIPMENT_UI_SETTINGS.GOOD_COLOR = {r=0.0, g=1.0, b=0.0, a=1.0}
EQUIPMENT_UI_SETTINGS.MIDDLE_COLOR = {r=1.0, g=1.0, b=0.0, a=1.0}
EQUIPMENT_UI_SETTINGS.BAD_COLOR = {r=1.0, g=0.0, b=0.0, a=1.0}

local tetrisPresent = isModPresent("INVENTORY_TETRIS")
if tetrisPresent then
    EQUIPMENT_UI_SETTINGS.InventoryTetris = require("InventoryTetris/InventoryTetris") or tetrisPresent
end

-- Doubles as code to initialize the settings at default values
--

-- EQUIPMENT UI
EQUIPMENT_UI_SETTINGS.applyScale = function(self, scale)
    local clearance = headerClearance()

    self.EQUIPMENT_WIDTH = 220 * scale
    self.EQUIPMENT_UI_X_OFFSET = 44 * scale
    -- The doll and every slot on it hang off this one offset. The head slot
    -- sits 4 above the doll, so this is what keeps the "Equipment" header off
    -- the top row. At 1x and above the original 24 wins and nothing moves.
    self.EQUIPMENT_UI_Y_OFFSET = math.max(24 * scale, clearance - 4 * scale)
    self.EQUIPMENT_UI_BOTTOM_PADDING = 8 * scale

    self.EQUIPMENT_DYNAMIC_SLOT_MARGIN = 4 * scale
    self.EQUIPMENT_DYNAMIC_SLOT_X_OFFSET = 16 * scale
    -- Right below the doll, wherever the doll ended up. Everything under the
    -- doll hangs off this, so it also decides the panel height and with it
    -- whether the side panel needs a scrollbar. At 1x this lands on 332, which
    -- clears both the feet of the outline and the lowest slot.
    self.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET = self.EQUIPMENT_UI_Y_OFFSET + (self.DOLL_HEIGHT + 6) * scale

    self.SLOT_SIZE = 34 * scale
    self.SUPER_SLOT_SIZE = 38 * scale
    self.SUPER_SLOT_VERTICAL_OFFSET = 10 * scale
    self.SUPER_SLOT_SUB_ITEM_WIDTH = 12 * scale
    self.SUB_SLOT_THING = 5 * scale -- This is why I should take care of magic numbers before I forget what they are for

    self.WEAPON_SLOT_SIZE = 46 * scale
    self.WEAPON_SLOT_PRIMARY_SIZE = 32 * scale
    self.WEAPON_SLOT_SECONDARY_SIZE = 24 * scale

    self.WEAPON_SLOT_PRIMARY_OFFSET = 22 * scale
    self.WEAPON_SLOT_SECONDARY_X_OFFSET = 25 * scale
    self.WEAPON_SLOT_SECONDARY_Y_OFFSET = 17 * scale

    -- Same story as the doll offset: far enough under the "Hotbar" header for
    -- the text to fit at any scale, and unchanged at 1x and above.
    self.HOTBAR_SLOT_Y_OFFSET = math.max(26 * scale, clearance)
    self.HOTBAR_SLOT_MARGIN = 4 * scale

    self.SCALE = scale

    -- Walk a copy, never the live list.
    --
    -- These callbacks build things. The panel refills its dynamic rows and its
    -- hotbar from their pools, and every slot that gets created subscribes to
    -- this same list from its initialise. Inserting into a table that pairs()
    -- is walking is undefined in Lua: entries get skipped. That is why a scale
    -- change sometimes moved half the panel and left the rest, usually the
    -- hotbar, sitting at the previous scale until another option was touched.
    local callbacks = {}
    for i = 1, #self.OnScaleChanged do
        callbacks[i] = self.OnScaleChanged[i]
    end
    for _, callback in ipairs(callbacks) do
        callback(scale)
    end
end

EQUIPMENT_UI_SETTINGS.OnScaleChanged = {}
EQUIPMENT_UI_SETTINGS:applyScale(1)

-- HIDING EQUIPPED ITEMS
EQUIPMENT_UI_SETTINGS.applyHideEquippedItems = function(self, hide)
    self.HIDE_EQUIPPED_ITEMS = hide
end
EQUIPMENT_UI_SETTINGS:applyHideEquippedItems(false)

-- HIDING THE HOTBAR SECTION
EQUIPMENT_UI_SETTINGS.applyHideHotbar = function(self, hide)
    self.HIDE_HOTBAR = hide
end
EQUIPMENT_UI_SETTINGS:applyHideHotbar(false)

-- SKIN
EQUIPMENT_UI_SETTINGS.applyModernSkin = function(self, modern)
    self.MODERN_SKIN = modern
end
EQUIPMENT_UI_SETTINGS:applyModernSkin(false)

-- TOGGLE UI CONTROLLER BIND
local DEFAULT_CONTROLLER_BIND = isModPresent("WookieeGamepadSupport") and 9 or 7

EQUIPMENT_UI_SETTINGS.applyToggleUiControllerBind = function(self, bindIndex)
    self.TOGGLE_UI_CONTROLLER_BIND = bindIndex - 1 
end

EQUIPMENT_UI_SETTINGS:applyToggleUiControllerBind(DEFAULT_CONTROLLER_BIND)

return EQUIPMENT_UI_SETTINGS
