require ("ISUI/ISPanelJoypad")
require ("ISUI/ISUI3DModel")
local EquipmentSlot = require("EquipmentUI/UI/Slots/EquipmentSlot")
local EquipmentSuperSlot = require("EquipmentUI/UI/Slots/EquipmentSuperSlot")
local WeaponSlot = require("EquipmentUI/UI/Slots/WeaponSlot")
local HotbarSlot = require("EquipmentUI/UI/Slots/HotbarSlot")

local SUPER_SLOT_DEFS = require("EquipmentUI/Definitions/EquipmentSlotDefinitions")
local WEAPON_SLOT_DEFS = require("EquipmentUI/Definitions/WeaponSlotDefinitions")
local SETTINGS = require("EquipmentUI/Settings")
local Skin = require("EquipmentUI/UI/Skin")
local DragAndDrop = require("EquipmentUI/DragAndDrop")

local MALE_BODY_TEX = getTexture("media/ui/defense/male_base.png")
local FEMALE_BODY_TEX = getTexture("media/ui/defense/female_base.png")

-- Both the worn item rows and the hotbar wrap after five.
local HOTBAR_SLOTS_PER_ROW = 5

-- The doll box that both skins are laid out around lives in Settings, since the
-- offsets below it are derived from it. The modern skin puts the player's own 3D
-- character in that box instead of the outline. Vanilla frames a full body with
-- setZoom(-3) on a panel half as wide as it is tall (see
-- CharacterCreationAvatar:setFacePreview) and the doll box is narrower than
-- that, so the model gets its own width and is centred on the outline's axis.
-- These three are the tuning knobs: framing a 3D camera is a look-at-it-and-
-- nudge job, not something to derive.
local MODEL_ZOOM = -3
local MODEL_Y_OFFSET = 0
local MODEL_WIDTH = 151

-- Turning the doll uses the game's own arrows, on the bottom corners of the
-- model. They sit on top of it rather than under it: the panel has no vertical
-- room to give away, that is what the scrollbar at 1x was about.
local TURN_BUTTON_SIZE = 18
local ARROW_LEFT_TEX = getTexture("media/ui/ArrowLeft.png")
local ARROW_RIGHT_TEX = getTexture("media/ui/ArrowRight.png")

---@class BodySlotDisplay : ISPanelJoypad
---@field public inventoryPane ISInventoryPane
---@field public playerNum integer
---@field public char IsoPlayer
---@field public bodyOutline Texture
---@field public avatar ISUI3DModel
---@field public avatarSignature number what the model was last built for
---@field public turnLeftButton ISButton
---@field public turnRightButton ISButton
---@field public inspecting boolean slots stepped aside for a look at the outfit
---@field public posed boolean turned with the arrows and held there
---@field public wasPeeking boolean was the doll being dragged last frame
---@field public lastRenderMs number when this panel last drew a frame
---@field public hotbarScale number what the hotbar row was last laid out for
---@field public hotbarHidden boolean
---@field public hotbarCount number
---@field public hotbarBaseY number
---@field public dynamicEquipmentY number
---@field public dynamicSignature number what the worn item rows were last built for
---@field public dynamicSlotsByBodyLocation table<ItemBodyLocation, EquipmentSlot>
---@field public dynamicSlotPool EquipmentSlot[]
---@field public superSlotsByBodyLocation table<ItemBodyLocation, EquipmentSuperSlot[]>
---@field public primarySlot WeaponSlot
---@field public secondarySlot WeaponSlot
---@field public hotbarSlots HotbarSlot[]
---@field public hotbarSlotPool HotbarSlot[]
---@field public popup SuperSlotPopup
local BodySlotDisplay = ISPanelJoypad:derive("BodySlotDisplay");

---@param x number
---@param y number
---@param width number
---@param height number
---@param inventoryPane ISInventoryPane
---@param playerNum integer
---@param popup SuperSlotPopup
---@return BodySlotDisplay
function BodySlotDisplay:new(x, y, width, height, inventoryPane, playerNum, popup)
	---@type BodySlotDisplay
    local o = ISPanelJoypad:new(x, y, width, height);
	setmetatable(o, self);
    self.__index = self;

    o.inventoryPane = inventoryPane
    o.playerNum = playerNum

	o.char = getSpecificPlayer(playerNum);
	o.borderColor = {r=0.4, g=0.4, b=0.4, a=1};
	o.backgroundColor = {r=0, g=0, b=0, a=0.8};
	o.bodyOutline = o.char:isFemale() and FEMALE_BODY_TEX or MALE_BODY_TEX

    o.hotbarSlots = {}
    o.hotbarSlotPool = {}

    o.popup = popup
    o.dynamicEquipmentY = SETTINGS.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET

   return o;
end

function BodySlotDisplay:createChildren()
    ISPanelJoypad.createChildren(self);
    self:createAvatar();
    self:createEquipmentSlots();
    self:createWeaponSlots();
    -- Last, so the arrows sit above the slots as well as above the model.
    self:createTurnButtons();

    table.insert(SETTINGS.OnScaleChanged, function()
        -- Width first. Everything below lays itself out against it, and with
        -- setWidth last the hotbar was centred on the width belonging to the
        -- previous scale, which parked it off to one side.
        self:setWidth(SETTINGS.EQUIPMENT_WIDTH)

        local hotbar = getPlayerHotbar(self.playerNum)
        self:updateDynamicEquipmentSlots()
        self:updateHotbarSlots(hotbar)
        self:layoutAvatar()
    end)

    self:updateSlots()
    self:updateDynamicEquipmentSlots()
end

--- The player's own character, standing where the classic skin draws its
--- outline. Created before the slots so they render on top of it, and left
--- hidden until the modern skin asks for it.
---
--- Same call order as the vanilla character screen (ISCharacterScreen:create):
--- setVisible instantiates the java object, so nothing may be set on it before
--- that call.
---
--- The character is deliberately not handed over here. Giving a model a
--- character is what makes it a second live copy of the player: it takes the
--- character's own ItemVisual objects and builds a model instance for every
--- one of them. The game's own info tab already keeps one of those, and a
--- classic skin player has no use for a second. refreshAvatar hands it over
--- the first frame the modern skin is actually on.
function BodySlotDisplay:createAvatar()
    self.avatar = ISUI3DModel:new(0, 0, MODEL_WIDTH, SETTINGS.DOLL_HEIGHT);
    self.avatar:setVisible(false);
    self:addChild(self.avatar);
    self.avatar:setState("idle");
    self.avatar:setDirection(IsoDirections.S);
    self.avatar:setIsometric(false);
    self.avatar:setZoom(MODEL_ZOOM);
    self.avatar:setYOffset(MODEL_Y_OFFSET);


    self:layoutAvatar();
end

--- The pair of arrows that turn the doll, the same ones the game's character
--- screen uses. Eight steps of 45 degrees is all the engine has, which is
--- enough to walk around an outfit and see the back of it.
function BodySlotDisplay:createTurnButtons()
    self.turnLeftButton = self:createTurnButton(ARROW_LEFT_TEX, "left");
    self.turnRightButton = self:createTurnButton(ARROW_RIGHT_TEX, "right");
    self:layoutTurnButtons();
end

---@param texture Texture
---@param internal string which way this one turns
---@return ISButton
function BodySlotDisplay:createTurnButton(texture, internal)
    local button = ISButton:new(0, 0, TURN_BUTTON_SIZE, TURN_BUTTON_SIZE, "", self, self.onTurnCharacter);
    button.internal = internal;
    button:initialise();
    button:instantiate();
    button:setImage(texture);
    button.backgroundColor = {r=0, g=0, b=0, a=0};
    button.backgroundColorMouseOver = {r=1, g=1, b=1, a=0.15};
    button.borderColor = {r=0, g=0, b=0, a=0};
    self:addChild(button);
    return button;
end

--- The model owns which way it is facing, and nothing here keeps a second copy.
--- It is also turned by dragging it, which ISUI3DModel handles on its own and
--- says nothing about, so a copy here would go stale the moment anyone used the
--- mouse instead of these buttons.
---@param button ISButton
function BodySlotDisplay:onTurnCharacter(button)
    local direction = self.avatar:getDirection();
    if button.internal == "left" then
        direction = direction:RotLeft();
    else
        direction = direction:RotRight();
    end
    self.avatar:setDirection(direction);

    -- Turning with the arrows is deliberate, so the pose is held and the slots
    -- stay away until the doll faces front again.
    self.posed = direction ~= IsoDirections.S;
end

--- Bottom corners of the doll box, clear of the feet slot between them.
function BodySlotDisplay:layoutTurnButtons()
    if not self.turnLeftButton then
        return
    end
    local scale = SETTINGS.SCALE
    local size = TURN_BUTTON_SIZE * scale
    local top = SETTINGS.EQUIPMENT_UI_Y_OFFSET + (SETTINGS.DOLL_HEIGHT * scale) - size

    self.turnLeftButton:setX(SETTINGS.EQUIPMENT_UI_X_OFFSET);
    self.turnRightButton:setX(SETTINGS.EQUIPMENT_UI_X_OFFSET + (SETTINGS.DOLL_WIDTH * scale) - size);
    for _, button in ipairs({ self.turnLeftButton, self.turnRightButton }) do
        button:setY(top);
        button:setWidth(size);
        button:setHeight(size);
    end
end

--- Works out whether the player is looking at the outfit rather than managing
--- it, and leaves the answer in self.inspecting for the slots to draw with.
---
--- Call this exactly once a frame, from prerender, and never as a question:
--- it watches for edges (a drag being released, the window coming back) and a
--- second call in the same frame would swallow them.
---
--- The two ways of turning the doll mean different things, so they clear
--- differently. Dragging it with the mouse is a peek: the slots are away while
--- you hold it and back the moment you let go, wherever it ended up. The arrows
--- are a pose: the slots stay away until it faces front again. Whichever you
--- used last is the one that counts, so letting go of a drag also drops a pose.
---
--- Whether the doll is being dragged is read off the model itself, which is the
--- only thing that knows: ISUI3DModel handles that drag internally.
function BodySlotDisplay:updateInspecting()
    -- This runs every frame the panel is on screen and not once while it is
    -- away, so a gap in it means the inventory was closed and opened again. A
    -- pose belongs to the look you are having now, so a fresh window starts
    -- facing front with everything back. A long enough stall does the same,
    -- which is a fair reading of "you have been away".
    local now = getTimestampMs()
    if self.lastRenderMs and now - self.lastRenderMs > 500 then
        self.posed = false
        self.avatar:setDirection(IsoDirections.S)
    end
    self.lastRenderMs = now

    local peeking = self.avatar.mouseDown == true
    if self.wasPeeking and not peeking then
        self.posed = false
    end
    self.wasPeeking = peeking

    -- Something in hand needs somewhere to go, so the grid comes back for as
    -- long as that drag lasts, however the doll is standing.
    local turned = self.posed == true and self.avatar:getDirection() ~= IsoDirections.S
    self.inspecting = SETTINGS.MODERN_SKIN
        and not DragAndDrop.isDragging()
        and (peeking or turned)
end

--- Keeps the model box centred on the outline it replaces, at any ui scale.
function BodySlotDisplay:layoutAvatar()
    if not self.avatar then
        return
    end
    local scale = SETTINGS.SCALE
    local width = MODEL_WIDTH * scale
    self.avatar:setX(SETTINGS.EQUIPMENT_UI_X_OFFSET + (SETTINGS.DOLL_WIDTH * scale - width) / 2);
    self.avatar:setY(SETTINGS.EQUIPMENT_UI_Y_OFFSET);
    self.avatar:setWidth(width);
    self.avatar:setHeight(SETTINGS.DOLL_HEIGHT * scale);
    self:layoutTurnButtons();
end

function BodySlotDisplay:createEquipmentSlots()
    self.dynamicSlotPool = {}
    self.dynamicSlotsByBodyLocation = {};
    self.superSlots = {}
    self.superSlotsByBodyLocation = {};

    for _, superSlotDef in pairs(SUPER_SLOT_DEFS) do
        local superslot = EquipmentSuperSlot:new(superSlotDef, self, self.inventoryPane, self.playerNum, self.popup);
        superslot:initialise();
        superslot.moveWithMouse = false
        self:addChild(superslot);
        table.insert(self.superSlots, superslot)

        for _, bodyLocation in pairs(superslot.slotDefinition.bodyLocations) do
            local list = self.superSlotsByBodyLocation[bodyLocation]
            if not list then
                list = {}
                self.superSlotsByBodyLocation[bodyLocation] = list;
            end
            table.insert(list, superslot);
        end
    end
end

--- Body locations are strings and this hash runs every frame, so each one is
--- given a number the first time it is seen and looked up by identity after.
local locationNumbers = {}
local locationCount = 0
---@param location ItemBodyLocation
---@return number
local function locationNumber(location)
    local number = locationNumbers[location]
    if not number then
        locationCount = locationCount + 1
        number = locationCount
        locationNumbers[location] = number
    end
    return number
end

function BodySlotDisplay:updateDynamicEquipmentSlots()
    local player = getSpecificPlayer(self.playerNum)
    if not player then
        -- Dead, respawning, or not spawned yet. The rows keep whatever they had
        -- until there is a character to read again; throwing here would kill
        -- prerender and freeze the whole panel.
        return
    end
    local wornItems = player:getWornItems()

    -- Everything these rows are built from, stamped the same cheap way
    -- refreshAvatar stamps the model. This is called from prerender, so without
    -- it every frame pooled and rebuilt every worn item slot. Item, location and
    -- hidden state decide which slots exist; scale decides where they go.
    local signature = math.floor(SETTINGS.SCALE * 100)
    for i = 1, wornItems:size() do
        local wornItem = wornItems:get(i-1)
        local item = wornItem:getItem()
        signature = (signature * 31 + (item and item:getID() or 0)) % 1000000007
        signature = (signature * 31 + locationNumber(wornItem:getLocation())) % 1000000007
        signature = (signature * 31 + ((item and item:isHidden()) and 1 or 0)) % 1000000007
    end

    if signature == self.dynamicSignature then
        return
    end
    self.dynamicSignature = signature

    for key, slot in pairs(self.dynamicSlotsByBodyLocation) do
        slot:setVisible(false)
        table.insert(self.dynamicSlotPool, slot)
        self.dynamicSlotsByBodyLocation[key] = nil
    end

    local MAX_COLUMN = 5

    local column = 0
    local row = 0
    for i = 1, wornItems:size() do
        local wornItem = wornItems:get(i-1)
        if not wornItem:getItem():isHidden() then
            local bodyLocation = wornItem:getLocation()
            if not self.superSlotsByBodyLocation[bodyLocation] then
                if column >= MAX_COLUMN then
                    column = 0
                    row = row + 1
                end

                local slot = self:createDynamicEquipmentSlot(bodyLocation)
                slot:setX(SETTINGS.EQUIPMENT_DYNAMIC_SLOT_X_OFFSET + (column * (SETTINGS.SLOT_SIZE + SETTINGS.EQUIPMENT_DYNAMIC_SLOT_MARGIN)));
                slot:setY(SETTINGS.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET + (row * (SETTINGS.SLOT_SIZE + SETTINGS.EQUIPMENT_DYNAMIC_SLOT_MARGIN)));
                slot:setItem(wornItem:getItem())
                self.dynamicSlotsByBodyLocation[bodyLocation] = slot

                column = column + 1
            end
        end
    end

    if column > 0 then
        row = row + 1
    end

    self.dynamicEquipmentY = SETTINGS.EQUIPMENT_DYNAMIC_SLOT_Y_OFFSET + ((row) * (SETTINGS.SLOT_SIZE + 4)) + 8
end

---@param bodyLocation ItemBodyLocation
---@return EquipmentSlot
function BodySlotDisplay:createDynamicEquipmentSlot(bodyLocation)
    if #self.dynamicSlotPool > 0 then
        local slot = self.dynamicSlotPool[#self.dynamicSlotPool]  
        if slot then
            table.remove(self.dynamicSlotPool, #self.dynamicSlotPool)
            slot.bodyLocation = bodyLocation
            slot:setVisible(true)
            slot:setItem(nil)
            return slot
        end
    end

    local slot = EquipmentSlot:new(50, 50, bodyLocation, self, self.inventoryPane, self.playerNum);
    slot.borderColor = {r=1, g=1, b=1, a=1};
    slot:initialise();
    self:addChild(slot);
    return slot
end

function BodySlotDisplay:createWeaponSlots()
    self.primarySlot = WeaponSlot:new(WEAPON_SLOT_DEFS.primary, self, self.inventoryPane, self.playerNum, false);
    self.primarySlot:initialise();
    self:addChild(self.primarySlot);

    self.secondarySlot = WeaponSlot:new(WEAPON_SLOT_DEFS.secondary, self, self.inventoryPane, self.playerNum, true);
    self.secondarySlot:initialise();
    self:addChild(self.secondarySlot);
end

function BodySlotDisplay:updateSlots()
    for _, slot in pairs(self.dynamicSlotsByBodyLocation) do
        slot.item = nil
    end

    for _, superSlot in ipairs(self.superSlots) do
        for _, slot in ipairs(superSlot.slots) do
            slot.item = nil
        end
    end

    local wornItems = self.char:getWornItems()
    local signature = 0
    for i=1,wornItems:size() do
        local wornItem = wornItems:get(i-1)
        local bodyLocation = wornItem:getLocation()
        local item = wornItem:getItem()
        -- Hidden items still count here. They are worn, they show on the 3D
        -- model, and the signature is what tells the model to rebuild.
        signature = (signature * 31 + (item and item:getID() or 0)) % 1000000007

        -- They just do not belong in a slot. Every vanilla item flagged hidden
        -- is a body state rather than a thing you wear: make-up, bandages,
        -- wounds, zombie damage. All 198 of them ship without an icon, so a
        -- slot holding one drew the game's missing-texture question mark. The
        -- dynamic rows have skipped hidden items all along, the fixed slots
        -- did not, which is why make-up on the face slot was the one that
        -- showed. Read off the item rather than off a list of locations, so
        -- modded body states are covered too.
        if item and not item:isHidden() then
            local slotList = self.superSlotsByBodyLocation[bodyLocation]
            if slotList then
                for _, slot in pairs(slotList) do
                    slot:setItem(item, bodyLocation)
                end
            end

            if self.dynamicSlotsByBodyLocation[bodyLocation] then
                self.dynamicSlotsByBodyLocation[bodyLocation]:setItem(item)
            end
        end
    end

    -- Held items show on the model too, so a weapon swap counts as a change.
    local primary = self.char:getPrimaryHandItem()
    local secondary = self.char:getSecondaryHandItem()
    signature = (signature * 31 + (primary and primary:getID() or 0)) % 1000000007
    signature = (signature * 31 + (secondary and secondary:getID() or 0)) % 1000000007

    -- So does anything slung on the body: a rifle across the back, a pistol in
    -- a holster. Those are attached items, which are neither worn nor held, so
    -- none of the above notices them. Drop the last of your gear and the worn
    -- and hand parts of this signature both settle on empty, and without these
    -- lines nothing changes, so the model keeps a shotgun on an otherwise bare
    -- back until something else happens to move.
    local attached = self.char:getAttachedItems()
    if attached then
        for i = 1, attached:size() do
            local item = attached:getItemByIndex(i-1)
            signature = (signature * 31 + (item and item:getID() or 0)) % 1000000007
        end
    end

    self:refreshAvatar(signature)
end

--- The 3D model keeps wearing whatever it was handed, so it has to be told the
--- character changed clothes. This runs every frame, hence the cheap integer
--- signature: only a real change pays for the rebuild.
---
--- Handing the model to the character is not free and not local: it fills the
--- model's list with the character's own ItemVisual objects and rebuilds every
--- model instance under it. Do it as rarely as the picture allows.
---@param signature number
function BodySlotDisplay:refreshAvatar(signature)
    if not self.avatar then
        return
    end

    -- The classic skin never draws the model, so rebuilding it there is work
    -- nobody can see. Clearing the signature instead of storing it leaves one
    -- rebuild owed, which is paid the first frame the modern skin comes back.
    if not SETTINGS.MODERN_SKIN then
        self.avatarSignature = nil
        return
    end

    if signature == self.avatarSignature then
        return
    end
    self.avatarSignature = signature

    -- setCharacter already clears what the model was wearing and reads the
    -- character again, so this one call is the whole rebuild. It used to be
    -- given nil first to force that, which only ran the clearing half of the
    -- same method and left the model briefly holding a character it had just
    -- emptied.
    --
    -- A rebuilt model faces south again. Without putting the direction back,
    -- taking a jacket off while looking at your own back spins you to the front.
    local direction = self.avatar:getDirection();
    self.avatar:setCharacter(self.char);
    self.avatar:setDirection(direction);
end

function BodySlotDisplay:updateHotbarSlots(hotbar)
    if not hotbar then
        return
    end

    -- Everything this layout depends on, stamped so prerender can tell when it
    -- has gone stale. See the note there.
    self.hotbarScale = SETTINGS.SCALE
    self.hotbarHidden = SETTINGS.HIDE_HOTBAR
    self.hotbarCount = #hotbar.availableSlot
    self.hotbarBaseY = self.dynamicEquipmentY

    self:disableHotbarSlots()

    if SETTINGS.HIDE_HOTBAR then
        self:setHeight(self.dynamicEquipmentY + SETTINGS.EQUIPMENT_UI_BOTTOM_PADDING)
        return
    end

    local y = self.dynamicEquipmentY + SETTINGS.HOTBAR_SLOT_Y_OFFSET

    local slots = hotbar.availableSlot
    local total = #slots
    local step = SETTINGS.SUPER_SLOT_SIZE + SETTINGS.HOTBAR_SLOT_MARGIN

    local row = 0
    local column = 0
    for i, slot in ipairs(slots) do
        if column >= HOTBAR_SLOTS_PER_ROW then
            column = 0
            row = row + 1
        end

        -- Centre every row under the doll. A fixed left offset only lined up
        -- with a full row of five, so the usual three or four sat well to the
        -- left of everything above them.
        local inThisRow = math.min(HOTBAR_SLOTS_PER_ROW, total - row * HOTBAR_SLOTS_PER_ROW)
        local rowWidth = (inThisRow * SETTINGS.SUPER_SLOT_SIZE) + ((inThisRow - 1) * SETTINGS.HOTBAR_SLOT_MARGIN)

        local newSlot = self:createHotbarSlot(hotbar)
        newSlot:setX(((SETTINGS.EQUIPMENT_WIDTH - rowWidth) / 2) + (column * step));
        newSlot:setY(y + (row * step));

        newSlot.index = i

        column = column + 1
    end

    local newHeight = y + ((row + 1) * step) + SETTINGS.EQUIPMENT_UI_BOTTOM_PADDING
    self:setHeight(newHeight)
end

function BodySlotDisplay:createHotbarSlot(hotbar)
    local newSlot = nil
    if #self.hotbarSlotPool > 0 then -- Used to remove from the end, but we do the front now for controller support
        newSlot = self.hotbarSlotPool[1] -- Kind of a lazy fix, but we refresh these every frame so they can't be changing order
        table.remove(self.hotbarSlotPool, 1) -- Eventually need to rewrite this to only update the slots that changed
        newSlot:setVisible(true)
        
    else
        newSlot = HotbarSlot:new(hotbar, self, self.inventoryPane, self.playerNum);
        newSlot:initialise();
        self:addChild(newSlot);
    end

    table.insert(self.hotbarSlots, newSlot)
    return newSlot
end

function BodySlotDisplay:disableHotbarSlots()
    for _, slot in pairs(self.hotbarSlots) do
        slot:setVisible(false)
        slot.index = nil
        table.insert(self.hotbarSlotPool, slot) 
    end
    table.wipe(self.hotbarSlots)
end

function BodySlotDisplay:prerender()
    self:renderHeaderCentered(getText("UI_equipment_equipment"), SETTINGS.HEADER_LINE_Y)
    if not SETTINGS.HIDE_HOTBAR then
        self:renderHeaderCentered(getText("UI_equipment_hotbar"), self.dynamicEquipmentY + SETTINGS.HEADER_LINE_Y)
    end
    -- One doll, two skins: the modern one shows the character itself, the
    -- classic one the flat outline. Checked every frame because the option can
    -- be toggled while the panel is open.
    local modern = SETTINGS.MODERN_SKIN
    self.avatar:setVisible(modern);
    self.turnLeftButton:setVisible(modern);
    self.turnRightButton:setVisible(modern);

    -- Once a frame, here, before any slot draws itself with the answer.
    self:updateInspecting();

    if not modern then
        self:drawTextureScaledUniform(self.bodyOutline, SETTINGS.EQUIPMENT_UI_X_OFFSET, SETTINGS.EQUIPMENT_UI_Y_OFFSET, SETTINGS.SCALE, 1, 1, 1, 1);
    end

    -- Refresh equipped item info each frame
    -- OnClothingUpdated doesn't always fire when expected
    self:updateSlots()
    self:updateDynamicEquipmentSlots()

    -- Without the hotbar there is nothing below the equipment, so the panel has
    -- to follow the worn item rows itself
    if SETTINGS.HIDE_HOTBAR then
        self:setHeight(self.dynamicEquipmentY + SETTINGS.EQUIPMENT_UI_BOTTOM_PADDING)
    end

    local hotbar = getPlayerHotbar(self.playerNum)
    if hotbar then
        -- Take the refresh hook over rather than leaving it with whoever got
        -- there first. A rebuilt inventory page makes a second panel, and the
        -- old one kept the hook, so the live panel never heard about item
        -- changes at all.
        if hotbar.notloc_onRefreshOwner ~= self then
            hotbar.notloc_onRefreshOwner = self
            hotbar.notloc_onRefresh = function(hb)
                self:updateHotbarSlots(hb)
            end
        end

        -- Lay the row out whenever anything it sits on has moved, instead of
        -- waiting for an event. The rest of this panel is rebuilt every frame;
        -- the hotbar was the one part that was not, and it is the one part that
        -- kept ending up at the previous scale, off centre, or missing. These
        -- four comparisons are the whole reason it cannot happen again.
        if self.hotbarScale ~= SETTINGS.SCALE
                or self.hotbarHidden ~= SETTINGS.HIDE_HOTBAR
                or self.hotbarCount ~= #hotbar.availableSlot
                or self.hotbarBaseY ~= self.dynamicEquipmentY then
            self:updateHotbarSlots(hotbar)
        end
    end
end

function BodySlotDisplay:renderHeaderCentered(text, height)
    local hotbarTextW = getTextManager():MeasureStringX(UIFont.Small, text);
    local hotbarTextH = getTextManager():getFontHeight(UIFont.Small);
    local lineAlpha = Skin.get().headerLineAlpha
    -- Centred on the content width rather than on self.width, which is a frame
    -- behind after a scale change and 12 wider while a scrollbar is up.
    local center = SETTINGS.EQUIPMENT_WIDTH / 2
    self:drawText(text, center - hotbarTextW/2, height - hotbarTextH/2, 1, 1, 1, 1, UIFont.Small);
    -- two borders, one on each side
    self:drawRectBorder(12, height, center - hotbarTextW/2 - 18, 1, lineAlpha, 1, 1, 1);
    self:drawRectBorder(center + hotbarTextW/2 + 6, height, center - hotbarTextW/2 - 18, 1, lineAlpha, 1, 1, 1);
end

function BodySlotDisplay:onMouseDown(x, y)
    ---@diagnostic disable-next-line: redundant-return-value, return-type-mismatch
    return false
end

function BodySlotDisplay:doTooltipForItem(owner, item)
    self.tooltipOwner = owner
    self.inventoryPane:doTooltipForItem(item)
end

local function tableContains(haystack, needle)
    for _, v in pairs(haystack) do
        if v == needle then
            return true
        end
    end
    return false
end

function BodySlotDisplay:updateTooltip()
    if not self.inventoryPane.toolRender then
        return
    end

    local owner = nil
    for _, child in pairs(self.children) do
        if child:isMouseOver() or (child.controllerNode and child.controllerNode.isFocused) then
            owner = child
        end
    end

    if not owner and (self.popup:isMouseOver() or self.popup.controllerNode.isFocused) then
        owner = self.popup
    end

    if not owner or (self.tooltipOwner ~= owner and (not owner.children or not tableContains(owner.children, self.tooltipOwner))) then
        self:closeTooltip()
    end
end

function BodySlotDisplay:bringTooltipToTop()
    if self.inventoryPane.toolRender then
        self.inventoryPane.toolRender:bringToTop()
    end
end

function BodySlotDisplay:closeTooltip()
    if self.inventoryPane.toolRender then
        self.inventoryPane.toolRender:removeFromUIManager()
        self.inventoryPane.toolRender:setVisible(false)
        self.tooltipOwner = nil
    end
end

function BodySlotDisplay:getControllerNodes()
    local nodes = {}
    for _, slot in pairs(self.dynamicSlotsByBodyLocation) do
        table.insert(nodes, slot.controllerNode)
    end
    for _, slots in pairs(self.superSlotsByBodyLocation) do
        for _, slot in pairs(slots) do
            table.insert(nodes, slot.controllerNode)
        end
    end
    for _, slot in pairs(self.hotbarSlots) do
        table.insert(nodes, slot.controllerNode)
    end
    table.insert(nodes, self.primarySlot.controllerNode)
    table.insert(nodes, self.secondarySlot.controllerNode)
    return nodes
end

return BodySlotDisplay