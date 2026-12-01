--[[
	Shared/Engine/RecipeTray.lua
	The Recipes tray that opens from the pack screen (and the "last used" line on My Recipes). Pure (tested).

	  RecipeTray.rows(state)          the Recipes the player holds: { category, kindWord, id, name, description, icon }, House then Menu then Secret
	  RecipeTray.boxLine(state)       "Recipe box: 2/5" (and " (full)")
	  RecipeTray.lastUsed(runState)   server side: { category, id, name } of the last Recipe used this run, or nil (read from the run's lastRecipeUsed* fields)
	  RecipeTray.lastUsedLine(last)   "Last used: Sugar Rush (House Recipe). Second Helping would copy it."
	  RecipeTray.emptyLine            what the tray says with nothing held
	state is the serialized state the client gets: houseRecipeInventory, menuRecipeInventory, secretRecipeInventory, recipeSlotLimit,
	lastRecipeUsed = RecipeTray.lastUsed(...). No dashes in any line.
]]

local Recipes = require(script.Parent.Recipes)
local PackRoom = require(script.Parent.PackRoom)

local RecipeTray = {}

RecipeTray.KIND_WORD = { house = "House Recipe", menu = "Menu Recipe", secret = "Secret Recipe" }
RecipeTray.BUTTON = { x = 6, y = 6, w = 88, h = 44 } -- the Recipes plate on the pack screen, top left of the panel
RecipeTray.emptyLine = "You hold no Recipes yet. Packs are where Recipes come from."
RecipeTray.LAST_NONE = "No Recipe used yet. Second Helping copies the last House or Menu Recipe you use."

local LOOKUP = { house = "getHouseRecipeById", menu = "getMenuRecipeById", secret = "getSecretRecipeById" }
local INVENTORY = { house = "houseRecipeInventory", menu = "menuRecipeInventory", secret = "secretRecipeInventory" }
RecipeTray.ORDER = { "house", "menu", "secret" }

local function def(category, id)
	local fn = LOOKUP[category]
	return fn and Recipes[fn](id) or nil
end

function RecipeTray.rows(state)
	local out = {}
	for _, category in ipairs(RecipeTray.ORDER) do
		for _, id in ipairs(state and state[INVENTORY[category]] or {}) do
			local r = def(category, id)
			if r then
				out[#out + 1] = { category = category, kindWord = RecipeTray.KIND_WORD[category], id = id, name = r.name, description = r.description, icon = r.icon }
			end
		end
	end
	return out
end

function RecipeTray.boxLine(state)
	local held = 0
	for _, category in ipairs(RecipeTray.ORDER) do held = held + #(state and state[INVENTORY[category]] or {}) end
	local limit = state and state.recipeSlotLimit or held
	return string.format("Recipe box: %d/%d%s", held, limit, held >= limit and " (full)" or "")
end

function RecipeTray.lastUsed(runState)
	if type(runState) ~= "table" or not runState.lastRecipeUsedId then return nil end
	local category = runState.lastRecipeUsedCategory
	local r = def(category, runState.lastRecipeUsedId)
	if not r then return nil end
	return { category = category, id = runState.lastRecipeUsedId, name = r.name }
end

function RecipeTray.lastUsedLine(last)
	if type(last) ~= "table" or not last.name then return RecipeTray.LAST_NONE end
	local kind = RecipeTray.KIND_WORD[last.category] or "Recipe"
	if last.category == "secret" then
		return string.format("Last used: %s (%s). Second Helping cannot copy a Secret Recipe.", last.name, kind)
	end
	return string.format("Last used: %s (%s). Second Helping would copy it.", last.name, kind)
end

-- ---------------------------------------------------------------------------------------------------------------------------------
-- THE RECIPE CARDS (Client/RecipeCards draws them in My Recipes and on the pack screen). One clear card per Recipe: icon, name, kind and tier,
-- the plain effect with its exact numbers (the Recipe's own description), then a Use and a Sell button, each 44 px. A button that cannot be
-- pressed says WHY on itself ("Pick 2 cards first", "Finish the pack first"), never just goes grey.
--   RecipeTray.title(state)     "Recipes 2/2": what you hold over how many the box takes
--   RecipeTray.WHAT_ARE         the short "what are Recipes" line under the title
--   RecipeTray.view(state, ctx) -> { title, explain, last, empty, cards = { card... } }
--       ctx = { mode = "shop" (My Recipes, a Recipe that needs cards opens the card picker) | "pack" (a pack is open),
--               selected = number of hand cards picked, if the Recipe is used on the table }
--       card = { category, id, icon, name, kindWord, tier, effect, need = { min, max } or nil, sell = Tips,
--                use = { enabled, text, reason }, sellBtn = { enabled, text } }
--   RecipeTray.LOOK             fills and text colours (RGB), every pair at least 4.5 to 1 (tested)
RecipeTray.WHAT_ARE = "Recipes are one use helpers. Use one on your cards, or sell it for Tips."
RecipeTray.TIERS = { house = "Common", menu = "Uncommon", secret = "Rare" }
RecipeTray.MIN_TEXT, RecipeTray.BUTTON_H = 14, 44
RecipeTray.LOOK = {
	panel = { 58, 40, 26 }, panelText = { 255, 244, 220 },
	card = { 88, 60, 36 }, cardText = { 255, 244, 220 }, cardDim = { 236, 214, 170 },
	useFill = { 38, 128, 60 }, useText = { 255, 255, 255 },
	waitFill = { 74, 56, 40 }, waitText = { 255, 244, 220 },
	sellFill = { 120, 56, 40 }, sellText = { 255, 244, 220 },
}

function RecipeTray.title(state)
	local held = 0
	for _, category in ipairs(RecipeTray.ORDER) do held = held + #(state and state[INVENTORY[category]] or {}) end
	return string.format("Recipes %d/%d", held, state and state.recipeSlotLimit or held)
end

local function plural(n, word) return n == 1 and ("1 " .. word) or (n .. " " .. word .. "s") end

function RecipeTray.cardsWord(need)
	if not need then return nil end
	if need.min == need.max then return plural(need.min, "card") end
	return need.min .. " to " .. plural(need.max, "card")
end

local function useState(def, ctx)
	if ctx and ctx.mode == "pack" then
		return { enabled = false, text = "Finish the pack first", reason = "Finish the pack first" }
	end
	local need = def.cardCount
	if ctx and ctx.selected ~= nil and need then -- used on the table with hand cards picked
		if ctx.selected < need.min or ctx.selected > need.max then
			local word = "Pick " .. RecipeTray.cardsWord(need) .. " first"
			return { enabled = false, text = word, reason = word }
		end
	end
	if need and not (ctx and ctx.selected ~= nil) then
		return { enabled = true, text = "Choose " .. RecipeTray.cardsWord(need), reason = nil } -- the card picker opens
	end
	return { enabled = true, text = "Use", reason = nil }
end

function RecipeTray.view(state, ctx)
	local cards = {}
	for _, category in ipairs(RecipeTray.ORDER) do
		for _, id in ipairs(state and state[INVENTORY[category]] or {}) do
			local def = Recipes[LOOKUP[category]](id)
			if def then
				local refund = PackRoom.sellValue("recipe", id)
				local packOpen = ctx and ctx.mode == "pack"
				cards[#cards + 1] = {
					category = category, id = id, icon = def.icon or "", name = def.name, kindWord = RecipeTray.KIND_WORD[category],
					tier = RecipeTray.TIERS[category], effect = def.description or "",
					need = def.cardCount and { min = def.cardCount.min, max = def.cardCount.max } or nil, needsSuit = def.needsSuit == true,
					sell = refund, use = useState(def, ctx),
					sellBtn = packOpen and { enabled = false, text = "Sell after the pack", reason = "Finish the pack first" }
						or { enabled = true, text = refund == 1 and "Sell for 1 Tip" or ("Sell for " .. refund .. " Tips"), reason = nil },
				}
			end
		end
	end
	return {
		title = RecipeTray.title(state), explain = RecipeTray.WHAT_ARE,
		last = RecipeTray.lastUsedLine(state and state.lastRecipeUsed),
		empty = #cards == 0 and RecipeTray.emptyLine or nil, cards = cards,
	}
end

-- One card's layout in its own pixels for a list `W` px wide (a window from 188 px, a phone beside Marlo, up to the full panel). Icon 44 px
-- top left; name and kind on two 14 px or bigger lines and the effect (14 px, wrapped) to its right; under them the Use and Sell buttons,
-- each 44 px tall (side by side when the card is 300 px or wider, else stacked). The card is at most CARD_MAX_W wide.
RecipeTray.CARD_MAX_W, RecipeTray.PAD, RecipeTray.ICON = 560, 8, 44
RecipeTray.LINE_H, RecipeTray.CHAR_W = 18, 7 -- a 14 px line, and the width of one character (a little generous)
function RecipeTray.cardLayout(W, effect)
	local pad, icon, line = RecipeTray.PAD, RecipeTray.ICON, RecipeTray.LINE_H
	local w = math.min(math.max(W, 188), RecipeTray.CARD_MAX_W)
	local textX = pad + icon + pad
	local textW = w - textX - pad
	-- greedy word wrap at CHAR_W px a character
	local per, n, cur = math.max(1, math.floor(textW / RecipeTray.CHAR_W)), 1, 0
	for word in tostring(effect or ""):gmatch("%S+") do
		local len = #word
		if cur == 0 then cur = len elseif cur + 1 + len <= per then cur = cur + 1 + len else n, cur = n + 1, len end
		if len > per then n = n + math.ceil(len / per) - 1 end
	end
	local nameY = pad
	local kindY = nameY + 20
	local effectY = kindY + line + 2
	local effectH = n * line
	local textBottom = effectY + effectH
	local bottomOfIcon = pad + icon
	local btnY = math.max(textBottom, bottomOfIcon) + 6
	local H = RecipeTray.BUTTON_H
	local side = w >= 300
	local useW, sellW, use, sell
	if side then
		local inner = w - 2 * pad - 8
		useW = math.floor(inner * 0.55)
		sellW = inner - useW
		use = { x = pad, y = btnY, w = useW, h = H }
		sell = { x = pad + useW + 8, y = btnY, w = sellW, h = H }
	else
		use = { x = pad, y = btnY, w = w - 2 * pad, h = H }
		sell = { x = pad, y = btnY + H + 6, w = w - 2 * pad, h = H }
	end
	local bottom = sell.y + sell.h
	return {
		w = w, h = bottom + pad, lines = n,
		icon = { x = pad, y = pad, w = icon, h = icon },
		name = { x = textX, y = nameY, w = textW, h = 20 },
		kind = { x = textX, y = kindY, w = textW, h = line },
		effect = { x = textX, y = effectY, w = textW, h = effectH },
		use = use, sell = sell,
	}
end

-- ---------------------------------------------------------------------------------------------------------------------------------
-- THE INFO PANEL above the cards (Client/RecipeCards draws it; Engine/RecipesTabLayout places it). Padded 12 px, text 15 px or more, and the
-- empty line sits INSIDE the panel. One function sizes it for the live UI and for the layout tests.
--   RecipeTray.headerRows(view, w) -> { w, h, title, explain, last, empty } rects (empty only when view.empty) inside a panel w px wide
RecipeTray.HEAD_TEXT, RecipeTray.HEAD_LINE_H, RecipeTray.HEAD_CHAR_W = 15, 20, 8.5
RecipeTray.HEAD_TITLE_SIZE, RecipeTray.HEAD_TITLE_H, RecipeTray.HEAD_PAD = 18, 26, 12

-- number of lines `text` takes in a column w px wide (greedy word wrap at HEAD_CHAR_W px a character)
function RecipeTray.wrapLines(text, w)
	local per, n, cur = math.max(1, math.floor(w / RecipeTray.HEAD_CHAR_W)), 1, 0
	for word in tostring(text or ""):gmatch("%S+") do
		local len = #word
		if cur == 0 then cur = len elseif cur + 1 + len <= per then cur = cur + 1 + len else n, cur = n + 1, len end
		if len > per then n = n + math.ceil(len / per) - 1 end
	end
	return n
end

function RecipeTray.headerRows(view, w)
	local pad, gap, lineH = RecipeTray.HEAD_PAD, 6, RecipeTray.HEAD_LINE_H
	local inner = math.max(w - 2 * pad, 60)
	local y = pad
	local rows = { title = { x = pad, y = y, w = inner, h = RecipeTray.HEAD_TITLE_H } }
	y = y + RecipeTray.HEAD_TITLE_H + gap
	rows.explain = { x = pad, y = y, w = inner, h = RecipeTray.wrapLines(view.explain, inner) * lineH }
	y = y + rows.explain.h + gap
	rows.last = { x = pad, y = y, w = inner, h = RecipeTray.wrapLines(view.last, inner) * lineH }
	y = y + rows.last.h
	if view.empty then
		y = y + gap + 4
		rows.empty = { x = pad, y = y, w = inner, h = RecipeTray.wrapLines(view.empty, inner) * lineH }
		y = y + rows.empty.h
	end
	rows.w, rows.h = w, y + pad
	return rows
end

return RecipeTray
