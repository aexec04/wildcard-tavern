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

return RecipeTray
