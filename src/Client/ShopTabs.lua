--[[
	Client/ShopTabs.lua
	The Counter's tab switch (Shop / My Patrons / My Recipes) and the art its three tabs need, kept free of Roblox calls that yield so the
	plain Lua runner can prove them (Tests/EngineTests "ShopTabs: ...").

	THE RULE: a tab click never builds anything and never waits. All three tab lists are built when the shop state changes
	(init.client.lua pushes rebuildShop, rebuildMyPatronsTab and rebuildMyRecipesTab on every shop state), so a click only flips Visible on
	the same frame, plus an optional scale pop that starts at 0.97 and never goes lower, with nothing transparent (Calm mode and Reduce
	motion: no pop at all).

	switch(frames, key, opts) -> shown
	  frames  { [tabKey] = GuiObject }
	  opts    { popScale = function(instance, fromScale, duration), motionAllowed = boolean (default true) }
	  Sets Visible on every frame (the key's frame true, the others false) with no yield; pops only a frame that was hidden.
	artItems(state) -> { { category, id }, ... }
	  The pictures the three tabs show for this state (offers, owned Patrons, House Passes), for ContentArt.preload when the shop state
	  arrives, so no tab opens onto an empty portrait.
]]

local ShopTabs = {}

ShopTabs.MIN_POP = 0.97 -- the lowest scale a tab ever pops from
ShopTabs.POP_TIME = 0.16

function ShopTabs.switch(frames, key, opts)
	opts = opts or {}
	local pop = opts.popScale
	local motion = opts.motionAllowed ~= false
	local shown
	for tabKey, frame in pairs(frames) do
		local on = tabKey == key
		local was = frame.Visible
		frame.Visible = on
		if on then
			shown = frame
			if not was and pop and motion then pop(frame, ShopTabs.MIN_POP, ShopTabs.POP_TIME) end
		end
	end
	return shown
end

function ShopTabs.artItems(state)
	local items, seen = {}, {}
	if type(state) ~= "table" then return items end
	local function add(category, id)
		if id == nil then return end
		local k = category .. ":" .. tostring(id)
		if seen[k] then return end
		seen[k] = true
		items[#items + 1] = { category, id }
	end
	for _, offer in ipairs(state.shopOffers or {}) do add("patrons", offer.id) end
	if state.voucherOffer then add("house_passes", state.voucherOffer.id) end
	for _, owned in ipairs(state.ownedPatrons or {}) do add("patrons", owned.id) end
	for _, passId in ipairs(state.housePassIds or {}) do add("house_passes", passId) end
	return items
end

return ShopTabs
