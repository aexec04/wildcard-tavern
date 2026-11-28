--[[
	Engine/Gameplay2Tray.lua
	Gameplay v2: the consumables tray. Recipes (House, Menu, Secret) are the run's consumables; up to two show in a small tray in the
	top left under Mute and Calm. Pure and tested; Client/Gameplay2Tray draws it with TavernKit on Gameplay2Layout rects.

	held(state)                 -> { slots = { slot1, slot2 }, more = n }   slot = { empty = true } or
	                               { category, id, name, label, tier, need = { min, max } or nil, needsSuit, sell, text }
	flow(slot, selectedCount, suit, picked) -> { phase, prompt, useText, canUse }
	    phase "empty" | "idle" (nothing picked) | "pick" (needs hand cards) | "ready" ; picked = this slot is the armed one
	useArgs(slot, indices, suit) -> category, id, indices or nil, suit or nil    what the UseRecipe remote takes
	nextSuit(suit)              -> the next suit in the cycle (used by the suit plate)
	lines(text, width)          -> number of lines a name needs at 14 px (7 px per character, greedy word wrap)
	Rule: a recipe is used from the shop or while playing a round (RunState.phaseAllowsRecipeUse); Calm mode draws no tween.
]]

local Recipes = require(script.Parent:WaitForChild("Recipes"))
local PackRoom = require(script.Parent:WaitForChild("PackRoom"))

local M = {}

M.SLOTS = 2
M.HEADING = "Recipes" -- the plate above the slots, so a new player knows what these are
M.EMPTY_TEXT = "Empty slot"
M.ICON_SIZE = 26 -- px, the Recipe icon of the compact (short window) card, drawn left of the name
M.TEXT = 15 -- px, every word on the shelf, the cards, the plates and the tooltip card (serif title font for names, never Gotham body)
M.SHELF_TITLE = "Recipe Shelf" -- the plate heading; the tray still says Recipes on the compact button
M.COMPACT_TEXT = "Recipes" -- the small button that opens the same cards in a modal when the shelf does not fit
M.SELL_COIN = "o" -- stand-in glyph, the client draws a gold coin Frame instead

-- Plate fills and text colours (RGB). Every text/fill pair is at least 4.5 to 1 (tested with TavernStyle.contrast).
M.LOOK = {
	panel = { 58, 40, 26 },
	slotFill = { 238, 222, 184 },   -- a parchment recipe card on the dark wood shelf
	slotText = { 52, 32, 18 },      -- dark brown names on parchment
	armedFill = { 250, 236, 196 },  -- the selected card: brighter parchment, lifted and glowing gold
	armedText = { 52, 32, 18 },
	sealFill = { 150, 36, 36 },     -- the wax seal (broken on use)
	gold = { 222, 182, 104 },
	useReadyFill = { 38, 128, 60 }, -- Use once its cards are picked: a bright green button
	useReadyText = { 255, 255, 255 },
	useWaitFill = { 96, 66, 40 },   -- armed but still needs cards
	useWaitText = { 255, 244, 220 },
	sellFill = { 214, 164, 64 },    -- Sell when armed: a gold plate with a coin
	sellText = { 44, 26, 10 },
	promptFill = { 244, 230, 196 }, -- the tooltip card: parchment, dark text
	promptText = { 52, 32, 18 },
}
M.PICK_RECIPE = "Pick a Recipe" -- the Use plate until a Recipe is armed
M.FIRST_TIME = "Recipes are one use helpers: tap one, pick the cards it needs, then press Use" -- Hints first_recipe says it in 12 words
M.CHAR_W = 6.6 -- px per character at 15 px (the serif face averages about 6.6)
M.SUITS = { "Spades", "Hearts", "Clubs", "Diamonds" }
M.TIERS = { house = "Common", menu = "Uncommon", secret = "Rare" } -- the tier word on each card, never colour alone

local CATEGORIES = {
	{ key = "house", inventory = "houseRecipeInventory", find = Recipes.getHouseRecipeById },
	{ key = "menu", inventory = "menuRecipeInventory", find = Recipes.getMenuRecipeById },
	{ key = "secret", inventory = "secretRecipeInventory", find = Recipes.getSecretRecipeById },
}

-- the plate drops a trailing "Recipe" (every plate here is one), so "Double Trouble Recipe" reads "Double Trouble"
function M.label(name)
	local short = tostring(name):gsub("%s+Recipe$", "")
	return short ~= "" and short or tostring(name)
end

local function slotFor(category, id, def)
	return {
		category = category,
		id = id,
		name = def.name or id,
		icon = def.icon or "",
		label = M.label(def.name or id),
		tier = M.TIERS[category],
		need = def.cardCount and { min = def.cardCount.min, max = def.cardCount.max } or nil,
		needsSuit = def.needsSuit == true,
		sell = PackRoom.sellValue("recipe", id),
		price = def.price or 0,
		text = def.description or "",
	}
end

function M.held(state)
	local all = {}
	for _, c in ipairs(CATEGORIES) do
		for _, id in ipairs((state and state[c.inventory]) or {}) do
			local def = c.find(id)
			if def then all[#all + 1] = slotFor(c.key, id, def) end
		end
	end
	local out = { slots = {}, more = math.max(0, #all - M.SLOTS) }
	for i = 1, M.SLOTS do out.slots[i] = all[i] or { empty = true } end
	return out
end

-- the tooltip card's cost line, from the engine numbers: what it cost and what selling it returns
function M.costLine(slot)
	if not slot or slot.empty then return "" end
	local buy = math.floor(tonumber(slot.price) or 0)
	local back = math.floor(tonumber(slot.sell) or 0)
	if buy > 0 then return string.format("Cost %d Tips. Sells for +%d", buy, back) end
	return string.format("Sells for +%d", back)
end

-- the tooltip card's one plain sentence: the engine description without its bracketed asides, so it fits three 15 px lines
function M.tipText(text)
	text = tostring(text or "")
	local plain = text:gsub("%s*%b()", ""):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	if plain == "" then return text end
	if not plain:find("[%.!?]$") then plain = plain .. "." end
	return plain
end

function M.sellText(slot)
	return string.format("Sell +%d", math.floor(tonumber(slot and slot.sell) or 0))
end

function M.nextSuit(suit)
	for i, s in ipairs(M.SUITS) do
		if s == suit then return M.SUITS[i % #M.SUITS + 1] end
	end
	return M.SUITS[1]
end

local function plural(n, word) return n == 1 and ("1 " .. word) or (n .. " " .. word .. "s") end

function M.flow(slot, selectedCount, suit, picked)
	if not slot or slot.empty then
		return { phase = "empty", prompt = "", info = "", useText = M.PICK_RECIPE, canUse = false }
	end
	if not picked then
		return { phase = "idle", prompt = "", info = "", useText = M.PICK_RECIPE, canUse = false }
	end
	local n = selectedCount or 0
	local need = slot.need
	if not need then
		return { phase = "ready", prompt = slot.name, info = slot.text, useText = "Use", canUse = true }
	end
	local want = need.min == need.max and plural(need.min, "card") or (need.min .. " to " .. plural(need.max, "card"))
	if n < need.min or n > need.max then
		return { phase = "pick", prompt = "Pick " .. want, info = slot.text, useText = "Pick " .. want, canUse = false, reason = "Pick " .. want .. " first" }
	end
	if slot.needsSuit then
		return { phase = "ready", prompt = "Suit: " .. (suit or M.SUITS[1]) .. ". Tap to change", info = slot.text, useText = "Use " .. (suit or M.SUITS[1]), canUse = true }
	end
	return { phase = "ready", prompt = slot.name, info = slot.text, useText = "Use", canUse = true }
end

-- What the prompt plate says: the armed Recipe's own description (what it does) while the player is still picking, the suit
-- line when a suit is asked for, else the description again. Empty when nothing is armed.
function M.promptLine(flow, slot)
	if not slot or slot.empty or not flow then return "" end
	if slot.needsSuit and flow.phase == "ready" then return flow.prompt end
	return flow.info ~= "" and flow.info or flow.prompt
end

-- The slot plate: icon and name (the tier is the rim colour and the Tier attribute), or "Empty slot".
function M.slotName(slot) -- the name alone, for the slot whose icon is its own 26 px label
	if not slot or slot.empty then return M.EMPTY_TEXT end
	return slot.label
end

function M.slotText(slot)
	if not slot or slot.empty then return M.EMPTY_TEXT end
	return (slot.icon ~= "" and (slot.icon .. " ") or "") .. slot.label
end

function M.useArgs(slot, indices, suit)
	if not slot or slot.empty then return nil end
	local idx = slot.need and indices or nil
	return slot.category, slot.id, idx, slot.needsSuit and (suit or M.SUITS[1]) or nil
end

function M.lines(text, width)
	local per = math.max(1, math.floor(width / M.CHAR_W))
	local lines, cur = 1, 0
	for word in tostring(text):gmatch("%S+") do
		local len = #word
		if cur == 0 then
			cur = len
		elseif cur + 1 + len <= per then
			cur = cur + 1 + len
		else
			lines, cur = lines + 1, len
		end
		if len > per then lines = lines + math.ceil(len / per) - 1 end
	end
	return lines
end

return M
