local SETTINGS = require ("EquipmentUI/Settings")

-- Hiding worn and held items from the inventory list.
--
-- The pane is left alone and the list it draws from is swapped for a filtered
-- one just for the duration of the draw, then put straight back. There is no
-- second copy kept anywhere, and that is the point.
--
-- It used to keep two: one of the full list and one of the filtered list, both
-- rebuilt in refreshContainer. The game does not only build itemslist there, so
-- the moment it built a new one by another route the saved copy was a list that
-- no longer existed, and the draw put that stale list back afterwards. One frame
-- showed what you have, the next showed what you had. Drinking is what made
-- people notice, because a bottle emptying rebuilds the list several times a
-- second, but nothing about it was specific to drinking.
--
-- Filtering per draw costs one pass over a list of a few dozen entries, into a
-- table that is reused rather than allocated. Cheaper than being wrong.

local events_hooked = false
Events.OnGameStart.Add(function()
	if events_hooked then return end

	local og_renderdetails = ISInventoryPane.renderdetails
	function ISInventoryPane:renderdetails(doDragged)
		---@cast self.parent ISInventoryPage
		local inventoryPage = self.parent

		if not inventoryPage
			or not inventoryPage.onCharacter
			or not SETTINGS.HIDE_EQUIPPED_ITEMS
			or SETTINGS.InventoryTetris
			or not self.itemslist then
			og_renderdetails(self, doDragged)
			return
		end

		local full = self.itemslist

		self.notlocVisibleItems = self.notlocVisibleItems or {}
		local visible = self.notlocVisibleItems
		table.wipe(visible)
		for i = 1, #full do
			local entry = full[i]
			if entry and not (entry.equipped or entry.inHotbar) then
				visible[#visible+1] = entry
			end
		end

		self.itemslist = visible
		og_renderdetails(self, doDragged)
		-- Back to the exact table we took, not to one remembered earlier.
		self.itemslist = full
	end

	events_hooked = true
end)
