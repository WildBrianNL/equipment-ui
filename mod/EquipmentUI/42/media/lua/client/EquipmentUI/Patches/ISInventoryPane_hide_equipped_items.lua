local SETTINGS = require ("EquipmentUI/Settings")

-- Hiding worn and held items from the inventory list.
--
-- Filtered where the list is built, not where it is drawn. That distinction is
-- the whole history of this file.
--
-- Swapping the list around the draw looks tempting and is wrong, because the
-- game rebuilds the list from inside the draw:
--
--     if self.inventory:isDrawDirty() then self:refreshContainer() end
--
-- So a draw-time swap has two ways to go bad. Put back a list you captured
-- before that call and you throw the rebuild away, which is an eaten item
-- lingering at zero weight until something else forces a refresh. Put back
-- nothing and the rest of that same draw runs on the unfiltered list, which is
-- worn items flashing into the list while a bottle empties.
--
-- Filtering in refreshContainer has neither problem. Whoever rebuilds the list,
-- from wherever, it is filtered by the time anything reads it, and there is no
-- copy of anything to go stale.

local events_hooked = false
Events.OnGameStart.Add(function()
	if events_hooked then return end

	local og_refreshContainer = ISInventoryPane.refreshContainer
	function ISInventoryPane:refreshContainer()
		-- Vanilla first: it sorts, inserts the stack headers and restores the
		-- selection, and all of that wants the complete list.
		og_refreshContainer(self)

		---@cast self.parent ISInventoryPage
		local inventoryPage = self.parent
		if not inventoryPage
			or not inventoryPage.onCharacter
			or SETTINGS.InventoryTetris
			or not SETTINGS.HIDE_EQUIPPED_ITEMS
			or not self.itemslist then
			return
		end

		local visible = {}
		for i = 1, #self.itemslist do
			local entry = self.itemslist[i]
			if entry and not (entry.equipped or entry.inHotbar) then
				visible[#visible+1] = entry
			end
		end
		self.itemslist = visible

		-- Sized on the full list a moment ago, and the rows just got shorter.
		self:updateScrollbars()
	end

	local og_renderdetails = ISInventoryPane.renderdetails
	function ISInventoryPane:renderdetails(doDragged)
		-- The only thing left to do at draw time: the option can be switched
		-- while the window is open, and nothing else would rebuild the list.
		if self.doHideEquipped ~= SETTINGS.HIDE_EQUIPPED_ITEMS then
			self.doHideEquipped = SETTINGS.HIDE_EQUIPPED_ITEMS
			self:refreshContainer()
		end
		og_renderdetails(self, doDragged)
	end

	events_hooked = true
end)
