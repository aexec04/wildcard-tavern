--[[
	Shared/Tests/FuzzRegressionTests.lua
	One test per engine bug that tools/fuzz_engine.lua found. Registered by one line at the end of BalanceRulesTests.lua.
	Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local RunState = require(Engine.RunState)
local Recipes = require(Engine.Recipes)
local NightBoons = require(Engine.NightBoons)

local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local function recipeById(id)
	for _, list in ipairs({ Recipes.HouseRecipes, Recipes.MenuRecipes, Recipes.SecretRecipes }) do
		for _, recipe in ipairs(list) do
			if recipe.id == id then
				return recipe
			end
		end
	end
	error("no recipe " .. id)
end

-- fuzz seed 725 (tools/fuzz_engine.lua): a Special written over a Reserved Special took its seat away and left more Patrons than seats
table.insert(tests, {
	name = "Fuzz regression: Special recipes never overwrite a Reserved seat",
	fn = function()
		for _, id in ipairs({ "star_treatment", "patron_of_the_month", "everybodys_favorite" }) do
			local state = RunState.new({}, function(n) return 1 end)
			RunState.grantPatron(state, "the_regular")
			RunState.grantPatron(state, "bread_starter")
			local reservedId = state.ownedPatrons[1].id
			state.ownedPatronSpecials[reservedId] = "reserved"
			local limit = RunState.patronSlotLimit(state)
			recipeById(id).apply(state, { rng = function(n) return 1 end })
			eq(state.ownedPatronSpecials[reservedId], "reserved", id .. " kept the Reserved Special")
			eq(RunState.patronSlotLimit(state), limit, id .. " kept the seat limit")
		end
		-- every Patron reserved: the picking recipes say no instead of overwriting
		local state = RunState.new({}, function(n) return 1 end)
		RunState.grantPatron(state, "the_regular")
		state.ownedPatronSpecials.the_regular = "reserved"
		local usedOk = recipeById("star_treatment").apply(state, { rng = function(n) return 1 end })
		eq(usedOk, false, "star_treatment refuses when every Patron is Reserved")
		eq(state.ownedPatronSpecials.the_regular, "reserved")
	end,
})

-- fuzz seed 9013 (tools/fuzz_engine.lua): Patron Shuffle could swap out the Patron holding a Reserved seat, leaving more Patrons than seats
table.insert(tests, {
	name = "Fuzz regression: Patron Shuffle never swaps out a Reserved Patron",
	fn = function()
		local Patrons = require(Engine.Patrons)
		local state = RunState.new({}, function(n) return 1 end)
		RunState.grantPatron(state, "the_regular")
		RunState.grantPatron(state, "bread_starter")
		state.ownedPatronSpecials.the_regular = "reserved"
		state.tips = 10
		local seat = state.ownedPatrons[1].id
		for _ = 1, 3 do
			state.ownedPatrons[2] = Patrons.getById("bread_starter")
			state.tips = 10
			recipeById("patron_shuffle").apply(state, { rng = function(n) return 1 end }, { Patrons = Patrons })
			eq(state.ownedPatrons[1].id, seat, "the Reserved Patron stays")
		end
		state.ownedPatronSpecials.bread_starter = "reserved"
		state.ownedPatrons[2] = Patrons.getById("bread_starter")
		state.tips = 10
		eq((recipeById("patron_shuffle").apply(state, { rng = function(n) return 1 end }, { Patrons = Patrons })), false, "refuses when every Patron is Reserved")
		eq(state.tips, 10, "no Tips taken for a refused swap")
	end,
})

-- fuzz seed 35 (tools/fuzz_engine.lua): Wider Grip (1 less Discard) on a round with no Discards left took it to -1
table.insert(tests, {
	name = "Fuzz regression: a Night boon that costs a Discard never goes below zero",
	fn = function()
		local state = RunState.new({}, function(n) return 1 end)
		state.night = 2
		state.discardsRemaining = 0
		state.roundStartDiscards = 0
		local applied = NightBoons.apply(state, "wider_grip")
		ok(applied, "boon applies")
		eq(state.discardsRemaining, 0, "no negative Discards")
		ok(state.roundStartDiscards >= 0, "no negative start Discards")
	end,
})

return tests
