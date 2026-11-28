-- The Recipe Shelf (Client/Gameplay2Tray, Client/RecipeFlourish, Engine/Gameplay2Tray, Engine/Gameplay2Layout): the shelf rects the live screen
-- uses clear the Patron row, the Target plate and the hand at the main window sizes, every Use and Sell plate is a 44 px target, the tooltip
-- card says the exact engine numbers, a Recipe that needs cards says why Use waits, and the flourish is gated by Calm mode and Reduce motion.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local E = script.Parent.Parent.Engine

local function hit(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

table.insert(tests, { name = "Recipe shelf layout: cards, plates and tooltip clear the Patron row, Target plate and hand at 1920x1080, 1280x720 and compact", fn = function()
	local L = require(E.Gameplay2Layout)
	local shelves = 0
	for _, sz in ipairs({ { 1920, 1080 }, { 1920, 957 }, { 1506, 751 }, { 1280, 720 }, { 1024, 768 }, { 1024, 600 }, { 844, 390 } }) do
		local w, h = sz[1], sz[2]
		local r = L.rects(w, h)
		local tag = w .. "x" .. h
		if r.traySlot1 then
			shelves = shelves + 1
			expectTrue(r.traySlot1.h >= L.RECIPE_CARD_MIN_H, tag .. " card is a real card (tall enough)")
			expectTrue(r.traySlot1.w >= 44 and r.traySlot1.h >= 44, tag .. " card is a 44 px target")
			if r.traySlot1.h >= 90 then expectTrue(r.traySlot1.h > r.traySlot1.w, tag .. " cards are vertical") end
			expectTrue(r.trayUse.h >= 44 and r.trayUse.w >= 44 and r.traySell.h >= 44 and r.traySell.w >= 44, tag .. " Use and Sell are 44 px plates")
			expectTrue(r.trayUse.y >= r.traySlot1.y + r.traySlot1.h + L.SHELF_H, tag .. " the plates sit under the shelf board")
			local parts = { r.traySlot1, r.traySlot2, r.trayUse, r.traySell, r.trayPrompt }
			local panel = L.trayPanel(r)
			for _, p in ipairs(parts) do
				expectTrue(p.x >= panel.x and p.y >= panel.y and p.x + p.w <= panel.x + panel.w and p.y + p.h <= panel.y + panel.h, tag .. " inside the shelf panel")
				for i, s in ipairs(r.slots) do expectTrue(not hit(p, s.card) and not hit(p, s.label) and not hit(p, s.pill), tag .. " clear of Patron seat " .. i) end
				expectTrue(not hit(p, r.target) and not hit(p, r.hand) and not hit(p, r.sortRank) and not hit(p, r.sortSuit) and not hit(p, r.play) and not hit(p, r.discard), tag .. " clear of the Target plate, hand and buttons")
			end
			expectTrue(panel.x >= 0 and panel.y >= 0 and panel.x + panel.w <= w and panel.y + panel.h <= h, tag .. " on screen")
			-- a selected card lifts 8 px into the heading row, which is tall enough to hold it
			if r.trayHeading then expectTrue(r.trayHeading.h >= 24, tag .. " heading row has room for the lift") end
			expectTrue(#L.overlaps(r) == 0, tag .. " no overlaps: " .. table.concat(L.overlaps(r), ","))
		else
			expectTrue(r.trayCollapsed == nil or (r.trayCollapsed.h >= 44 and r.trayCollapsed.w >= 44), tag .. " the small Recipes button is a 44 px target")
			if r.trayCollapsed then
				for i, s in ipairs(r.slots) do expectTrue(not hit(r.trayCollapsed, s.card), tag .. " Recipes button clear of Patron seat " .. i) end
				expectTrue(not hit(r.trayCollapsed, r.hand) and not hit(r.trayCollapsed, r.target), tag .. " Recipes button clear of the hand and Target plate")
			end
		end
	end
	expectTrue(shelves >= 4, "the shelf shows at the main sizes (" .. shelves .. ")")
	expectTrue(L.RECIPE_CARD_W / 1 >= 90, "cards are about 0.6 of a Patron card wide")
end })

table.insert(tests, { name = "Recipe shelf rules: every Recipe has a one sentence tooltip that fits, a cost line with the engine numbers, and a one line reason while it needs cards", fn = function()
	local T, Recipes, L = require(E.Gameplay2Tray), require(E.Recipes), require(E.Gameplay2Layout)
	local tipW = 240 - 12 - 8
	local seen = 0
	for _, list in ipairs({ Recipes.HouseRecipes, Recipes.MenuRecipes, Recipes.SecretRecipes }) do
		for _, def in ipairs(list) do
			local key = list == Recipes.HouseRecipes and "houseRecipeInventory" or (list == Recipes.MenuRecipes and "menuRecipeInventory" or "secretRecipeInventory")
			local slot = T.held({ [key] = { def.id } }).slots[1]
			seen = seen + 1
			local plain = T.tipText(slot.text)
			expectTrue(T.lines(plain, tipW) <= 3 and plain:find("[%.!?]$") ~= nil, def.id .. " tooltip sentence fits three lines: " .. plain)
			expectTrue(plain:find("%(") == nil, def.id .. " tooltip sentence has no bracketed aside")
			local cost = T.costLine(slot)
			expectTrue(cost:find(tostring(slot.sell), 1, true) ~= nil, def.id .. " cost line carries the engine sell value: " .. cost)
			if (slot.price or 0) > 0 then expectTrue(cost:find(tostring(slot.price), 1, true) ~= nil, def.id .. " cost line carries the price") end
			expectTrue(T.sellText(slot) == "Sell +" .. slot.sell, def.id .. " Sell plate says the value")
			local f = T.flow(slot, 0, "Spades", true)
			if slot.need then
				expectTrue(f.reason ~= nil and f.reason:find("^Pick ") and f.reason:find(" first$"), def.id .. " says why Use waits: " .. tostring(f.reason))
				expectTrue(not f.canUse, def.id .. " Use is disabled until the hand selection is valid")
				expectTrue(f.reason:find("\n") == nil and #f.reason <= 30, def.id .. " the reason is one short line")
				local ok = T.flow(slot, slot.need.min, "Spades", true)
				expectTrue(ok.canUse and ok.reason == nil, def.id .. " Use enables once a valid selection is picked")
			else
				expectTrue(f.canUse, def.id .. " needs no cards, Use is on")
			end
			expectTrue(not (cost .. T.sellText(slot)):find("\226\128\148"), def.id .. " no dashes")
		end
	end
	expectTrue(seen >= 10, "walked every Recipe (" .. seen .. ")")
	expectTrue(T.TEXT >= 15, "text is 15 px or larger")
	expectTrue(T.flow({ empty = true }, 0, nil, false).reason == nil, "an empty slot has no reason")
	expectTrue(L.TIP_H >= 96, "the tooltip card is tall enough for a name, three lines and the cost")
end })

table.insert(tests, { name = "Recipe shelf client: serif plates, dashed free slots, no Empty slot words, flourish gated by Calm mode and Reduce motion", fn = function()
	if not (io and io.open) then return end
	local function read(path) local f = io.open(path, "r"); if not f then return nil end local t = f:read("*a"); f:close(); return t end
	local tray, fl = read("src/Client/Gameplay2Tray.lua"), read("src/Client/RecipeFlourish.lua")
	expectTrue(tray and fl, "sources readable")
	if not (tray and fl) then return end
	expectTrue(not tray:find("TweenService", 1, true) and not tray:find(":Tween", 1, true), "the shelf itself never tweens")
	expectTrue(select(2, tray:gsub("Enum.Font.Gotham", "")) <= 2, "no Gotham plates (only the serif fallback and the emoji icon label)")
	expectTrue(tray:find("Dash", 1, true) and tray:find("Rules.EMPTY_TEXT", 1, true) == nil, "a free slot is a dashed outline, not words")
	expectTrue(tray:find("LIFT = 8", 1, true) and tray:find("Seal", 1, true) and tray:find("SellCoin", 1, true) and tray:find("TrayCollapsed", 1, true), "lift, seal, coin and the compact button exist")
	expectTrue(tray:find("ModalStage", 1, true), "the compact modal mounts on ModalStage")
	expectTrue(fl:find('ClientSettings.get("reduceShake")', 1, true) and fl:find("return false", 1, true), "the flourish plays nothing in Calm mode or Reduce motion")
	for _, src in ipairs({ tray, fl, read("src/Shared/Engine/Gameplay2Tray.lua") }) do
		expectTrue(not src:find("\u{2014}", 1, true) and not src:find("%-%-%-") and not src:lower():find("balatro", 1, true), "no em dash, no reference game name")
	end
end })

return tests
