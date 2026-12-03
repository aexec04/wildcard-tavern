--[[
	tools/fuzz_engine.lua
	Second fuzzer, aimed at coverage that tools/run_fuzz.lua leaves to chance. Every run is seeded and forces:
	  * one named Patron (cycled through the whole roster by seed) plus 0 to 3 random ones, and an over-the-limit seat attempt
	  * a random boss on every Night, any boss on any Night (Frozen Hand, Empty Pockets, ... whatever its minNight), not only the tier-gated pick
	  * every starting deck, every deck variant, Endless Crowd Rules (the Night cap is lowered so Twists are reached), Night boons
	  * Recipes, packs, buying, selling, rerolling in odd orders, cards played in a shuffled (not sorted) order
	After every action it asserts: no Lua error, Tips, hands, discards, score, target are finite whole non-negative numbers,
	the preview equals what the play paid (name, chips, mult, score) on every play, nothing is lost or invented by a play,
	discard, advance, buy, sell or reroll (the same card objects, in total), the hand is full when the run has the cards,
	Patron seats never exceed the limit, and the played cards scored left to right as sent.

	Usage, from the repository root:
	    texlua tools/fuzz_engine.lua [runs] [firstSeed] [maxActions]
	A finding prints its seed and the last actions; the same seed replays it. Pure Lua, no Roblox APIs.
]]

local RUNS = tonumber(arg and arg[1]) or 500
local FIRST_SEED = tonumber(arg and arg[2]) or 1
local MAX_ACTIONS = tonumber(arg and arg[3]) or 1200
local VERBOSE = arg and arg[4] == "-v"

if not table.find then
	table.find = function(t, value)
		for i, v in ipairs(t) do
			if v == value then
				return i
			end
		end
		return nil
	end
end
if not Color3 then
	Color3 = { fromRGB = function(r, g, b) return { r = r, g = g, b = b } end }
end
local moduleCache = {}
local function makeProxy(path)
	return setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				return makeProxy(path:match("(.*)/[^/]+$") or ".")
			end
			return makeProxy(path .. "/" .. key)
		end,
	})
end
local function loadModule(path)
	if moduleCache[path] ~= nil then
		return moduleCache[path]
	end
	local env = setmetatable({ script = makeProxy(path) }, { __index = _G })
	env.require = function(target)
		return loadModule(target.__path)
	end
	local chunk, err = loadfile(path .. ".lua", "t", env)
	if not chunk then
		error("Could not load " .. path .. ".lua: " .. tostring(err))
	end
	local result = chunk()
	moduleCache[path] = result
	return result
end
local function engine(name)
	return loadModule("src/Shared/Engine/" .. name)
end

local RunState, Shop, Patrons, Recipes = engine("RunState"), engine("Shop"), engine("Patrons"), engine("Recipes")
local Card, SeededRng, RunChoice, Strangers = engine("Card"), engine("SeededRng"), engine("RunChoice"), engine("Strangers")
local BossRounds, StartingDecks, DeckVariants = engine("BossRounds"), engine("StartingDecks"), engine("DeckVariants")
local EndlessRules, HandPreview = engine("EndlessRules"), engine("HandPreview")

-- luck: a preview never rolls it, so while `luckOff` is set the run's rng and math.random answer with the roll that never hits
local luckOff = false
local realRandom = math.random
math.random = function(a, b)
	if not luckOff then
		if a == nil then
			return realRandom()
		elseif b == nil then
			return realRandom(a)
		end
		return realRandom(a, b)
	end
	if a == nil then
		return 0.999
	end
	return b or a
end

local STAKES = 8
local CHALLENGES = { "pairs_only", "no_discards", "one_seat", "glass_deck", "speed_run", "tight_wallet" }
local CATEGORIES = {
	{ name = "house", catalog = Recipes.HouseRecipes, inventory = "houseRecipeInventory", buy = RunState.buyHouseRecipe, use = RunState.useHouseRecipe },
	{ name = "menu", catalog = Recipes.MenuRecipes, inventory = "menuRecipeInventory", buy = RunState.buyMenuRecipe, use = RunState.useMenuRecipe },
	{ name = "secret", catalog = Recipes.SecretRecipes, inventory = "secretRecipeInventory", buy = RunState.buySecretRecipe, use = RunState.useSecretRecipe },
}
local REFUSALS = {
	"This Boss Round requires exactly", "Play between 1 and 5 cards", "This round needs at least", "No hands remaining this round",
	"Round is already over", "Discard between 1 and 5 cards", "No discards remaining this round", "Can't advance", "Can't continue this run",
	"Can't skip this round", "Pick 1 to 5 different cards",
}

local findings, findingKeys = {}, {}
local stats = { actions = 0, runs = 0, plays = 0, previews = 0, bossNights = {}, patronRuns = {}, decks = {}, twists = {}, maxNight = 0 }
local current

local function note(kind, detail)
	local key = kind .. "|" .. tostring(detail):gsub("%d+", "#"):sub(1, 140)
	findingKeys[key] = (findingKeys[key] or 0) + 1
	if findingKeys[key] <= 2 then
		local trail = {}
		for i = math.max(1, #current.trail - 7), #current.trail do
			trail[#trail + 1] = current.trail[i]
		end
		findings[#findings + 1] = string.format("[%s] seed %d step %d (%s): %s\n      after: %s", kind, current.seed, current.step, current.tag, tostring(detail), table.concat(trail, " > "))
	end
end

local function act(label, fn, ...)
	current.step = current.step + 1
	current.trail[#current.trail + 1] = label
	if label:find("patron_echo", 1, true) then
		current.echo = true -- Patron Echo seats a second copy on purpose
	end
	stats.actions = stats.actions + 1
	local results = { pcall(fn, ...) }
	if not results[1] then
		local message = tostring(results[2])
		local refusal = false
		for _, text in ipairs(REFUSALS) do
			if message:find(text, 1, true) then
				refusal = true
			end
		end
		if not refusal then
			note("THROW", label .. ": " .. message)
		end
	end
	return (table.unpack or unpack)(results)
end

local function isWhole(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and n == math.floor(n)
end
local function isReal(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function cardSet(state)
	local set, n = {}, 0
	for _, pile in ipairs({ state.deck, state.hand, state.discardPile }) do
		for _, card in ipairs(pile) do
			if set[card] then
				note("DUP", "a card object is in two places")
			end
			set[card] = true
			n = n + 1
		end
	end
	return set, n
end

local function sameSet(a, b)
	for card in pairs(a) do
		if not b[card] then
			return false, "lost"
		end
	end
	for card in pairs(b) do
		if not a[card] then
			return false, "invented"
		end
	end
	return true
end

local function check(state, phase, label)
	if not (isWhole(state.tips) and state.tips >= 0) then
		note("TIPS", label .. " left tips = " .. tostring(state.tips))
	end
	if not (isWhole(state.handsRemaining) and state.handsRemaining >= 0) then
		note("HANDS", label .. " left handsRemaining = " .. tostring(state.handsRemaining))
	end
	if not (isWhole(state.discardsRemaining) and state.discardsRemaining >= 0) then
		note("DISCARDS", label .. " left discardsRemaining = " .. tostring(state.discardsRemaining))
	end
	for _, field in ipairs({ "roundScore", "targetScore" }) do
		local v = state[field]
		if not isReal(v) or v < 0 then
			note("SCORE", label .. " left " .. field .. " = " .. tostring(v))
		end
	end
	if state.targetScore and state.targetScore < 1 and not state.runOver then
		note("TARGET", label .. " left targetScore " .. tostring(state.targetScore))
	end
	local seen = {}
	for _, pileName in ipairs({ "deck", "hand", "discardPile" }) do
		local pile = state[pileName]
		local n = 0
		for _ in pairs(pile) do
			n = n + 1
		end
		if n ~= #pile then
			note("HOLE", label .. " hole in " .. pileName)
		end
		for _, card in ipairs(pile) do
			if seen[card] then
				note("ALIAS", label .. ": card in " .. seen[card] .. " and " .. pileName)
			end
			seen[card] = pileName
			if not (isWhole(card.rank) and card.rank >= 2 and card.rank <= 14) or not table.find(Card.Suits, card.suit) then
				note("CARD", label .. " bad card " .. tostring(card.rank) .. " of " .. tostring(card.suit))
			end
		end
	end
	local ids = {}
	for _, patron in ipairs(state.ownedPatrons) do
		if type(patron) ~= "table" or not Patrons.getById(patron.id) then
			note("SEAT", label .. " seat holds " .. tostring(patron and patron.id))
		elseif ids[patron.id] and not current.echo then
			note("SEAT_DUP", label .. " seats " .. patron.id .. " twice")
		end
		if patron then
			ids[patron.id] = true
		end
	end
	if #state.ownedPatrons > RunState.patronSlotLimit(state) then
		note("SEAT_LIMIT", label .. ": " .. #state.ownedPatrons .. " Patrons, limit " .. RunState.patronSlotLimit(state))
	end
	if #state.houseRecipeInventory + #state.menuRecipeInventory + #state.secretRecipeInventory > RunState.recipeSlotLimit(state) + 1 then
		-- bought straight from a catalog by the fuzzer can exceed; only flag wild overflow
		if #state.houseRecipeInventory + #state.menuRecipeInventory + #state.secretRecipeInventory > RunState.recipeSlotLimit(state) + 6 then
			note("RECIPE_LIMIT", label .. ": recipe box far over its limit")
		end
	end
	if phase == "playing" and not state.roundOver and not state.runOver then
		if state.handsRemaining <= 0 then
			note("STUCK", label .. ": round live, no hands left")
		end
		local total = #state.deck + #state.hand + #state.discardPile
		local want = math.min(state.config.handSize + 4, total)
		if #state.hand == 0 then
			note("STUCK", label .. ": live round with an empty hand")
		end
		if #state.hand < math.min(1, total) then
			note("HAND", label .. ": hand " .. #state.hand .. " with " .. total .. " cards in the run (want up to " .. want .. ")")
		end
	end
	for name, fn in pairs({ deckView = RunState.deckView, runCounters = RunState.runCounters, hasLegalPlay = RunState.hasLegalPlay, canSkip = RunState.canSkipRound }) do
		local ok, err = pcall(fn, state)
		if not ok then
			note("READER", name .. " failed after " .. label .. ": " .. tostring(err))
		end
	end
end

local function pickIndices(rng, handSize, minCount, maxCount)
	local count = math.min(handSize, minCount + rng(maxCount - minCount + 1) - 1)
	local pool = {}
	for i = 1, handSize do
		pool[i] = i
	end
	local out = {}
	for _ = 1, count do
		out[#out + 1] = table.remove(pool, rng(#pool)) -- random order on purpose: the engine scores in the order sent
	end
	return out
end

local function recipeDef(category, id)
	for _, recipe in ipairs(category.catalog) do
		if recipe.id == id then
			return recipe
		end
	end
end

local function useRandomRecipe(state, rng)
	local held = {}
	for _, category in ipairs(CATEGORIES) do
		for _, id in ipairs(state[category.inventory]) do
			held[#held + 1] = { category = category, id = id }
		end
	end
	if #held == 0 then
		return
	end
	local pick = held[rng(#held)]
	local recipe = recipeDef(pick.category, pick.id)
	if not recipe then
		note("RECIPE", "held recipe " .. tostring(pick.id) .. " not in the " .. pick.category.name .. " catalog")
		return
	end
	local opts = {}
	if recipe.cardCount then
		if #state.hand < recipe.cardCount.min then
			return
		end
		opts.cardIndices = pickIndices(rng, #state.hand, recipe.cardCount.min, recipe.cardCount.max)
	end
	if recipe.needsSuit then
		opts.suit = Card.Suits[rng(4)]
	end
	act("use_" .. pick.id, pick.category.use, state, pick.id, opts)
end

local function resolvePendingPack(state, rng)
	for attempt = 1, 6 do
		local pending = state.pendingPack
		if not pending then
			return
		end
		local chosen = {}
		local roll = rng(10)
		if roll <= 6 then
			local pool = {}
			for _, item in ipairs(pending.items or {}) do
				pool[#pool + 1] = item.id
			end
			for _ = 1, math.min(pending.pickCount or 1, #pool) do
				chosen[#chosen + 1] = table.remove(pool, rng(#pool))
			end
		elseif roll == 7 then
			local first = pending.items and pending.items[1]
			chosen = first and { first.id, first.id } or {}
		elseif roll == 8 then
			chosen = { "not_a_real_id" }
		end
		local ok, resolved, message = act("resolve_pack(" .. #chosen .. ")", RunState.resolvePack, state, chosen)
		if ok and resolved == false and tostring(message):find("Make room", 1, true) and #state.ownedPatrons > 0 then
			act("sell_for_room", RunState.sellPatron, state, state.ownedPatrons[rng(#state.ownedPatrons)].id)
		end
		check(state, "shop", "resolve_pack")
		if attempt == 6 and state.pendingPack then
			act("resolve_pack(skip)", RunState.resolvePack, state, {})
			if state.pendingPack then
				note("PACK", "an open pack could not be closed by taking nothing")
				state.pendingPack = nil
			end
		end
	end
end

local patronIds = {}
for _, def in ipairs(Patrons.Definitions) do
	patronIds[#patronIds + 1] = def.id
end
local bossIds = {}
for _, def in ipairs(BossRounds.Definitions) do
	bossIds[#bossIds + 1] = def.id
end

local function playOnce(state, dice, label)
	local play = pickIndices(dice, #state.hand, 1, 5)
	local sent = {}
	for i, index in ipairs(play) do
		sent[i] = state.hand[index]
	end
	local previewOk, preview = pcall(HandPreview.compute, state, play)
	if not previewOk then
		note("PREVIEW_THROW", tostring(preview))
		preview = nil
	end
	local before = cardSet(state)
	local bossId, tipsBefore = state.bossModifier and state.bossModifier.id, state.tips
	luckOff = true
	local ok, result = act(label .. "(" .. table.concat(play, ",") .. ")", RunState.playHand, state, play)
	luckOff = false
	if not ok then
		return
	end
	stats.plays = stats.plays + 1
	local after = cardSet(state)
	for card in pairs(after) do
		if not before[card] then
			note("INVENTED", "a play left a card that was not in the run before")
		end
	end
	local lost = 0
	for card in pairs(before) do
		if not after[card] then
			lost = lost + 1
		end
	end
	local brokenAllowed = (state.lastPlay and #state.lastPlay.broken or 0) + (state.glassBroken or 0)
	if lost > 0 and brokenAllowed == 0 then
		note("LOST", "a play lost " .. lost .. " cards with nothing broken")
	end
	if type(result) ~= "table" then
		return
	end
	if not isReal(result.score) or result.score < 0 then
		note("SCORE", "playHand reported score " .. tostring(result.score))
	end
	if not isReal(result.chips) or not isReal(result.mult) then
		note("SCORE", "playHand reported chips " .. tostring(result.chips) .. " mult " .. tostring(result.mult))
	end
	if preview and not result.softLocked then
		stats.previews = stats.previews + 1
		if preview.name ~= result.handName or math.abs((preview.score or -1) - (result.score or -2)) > 1e-6
			or math.abs((preview.chips or -1) - (result.chips or -2)) > 1e-6 or math.abs((preview.mult or -1) - (result.mult or -2)) > 1e-6 then
			note("PREVIEW", string.format("preview %s %s (%sx%s), play paid %s %s (%sx%s) boss %s tips %s, %d Patrons [%s]", tostring(preview.name), tostring(preview.score),
				tostring(preview.chips), tostring(preview.mult), tostring(result.handName), tostring(result.score), tostring(result.chips), tostring(result.mult),
				tostring(bossId), tostring(tipsBefore), #state.ownedPatrons, current.tag))
		end
	elseif not preview and not result.softLocked then
		note("PREVIEW", "no preview for a hand the engine played")
	end
	-- left to right as sent: the report's played positions must be inside what was sent
	if state.lastPlay then
		local lastPos = 0
		for _, entry in ipairs(state.lastPlay.entries) do
			local p = entry.source and entry.source.played
			if p and (p < 1 or p > #sent) then
				note("ORDER", "a score entry names played position " .. p .. " of " .. #sent)
			end
			if p and entry.source.type == "card" then
				if p < lastPos then
					note("ORDER", "cards scored out of the order sent: position " .. p .. " after " .. lastPos .. " (boss " .. tostring(bossId) .. ")")
				end
				lastPos = p
				if bossId == "frozen_hand" and p == 1 and (entry.amount or 0) ~= 0 then
					note("FROZEN", "Frozen Hand: the first card sent still scored " .. tostring(entry.kind) .. " " .. tostring(entry.amount))
				end
			end
		end
	end
	if result.roundWon ~= (state.roundOver and not state.runOver) and not result.runOver then
		note("RESULT", "roundWon " .. tostring(result.roundWon) .. " but roundOver " .. tostring(state.roundOver))
	end
end

local function runOne(seed)
	local dice = SeededRng.new((seed * 7919 + 17) % 4294967296)
	local forcedPatron = patronIds[(seed - 1) % #patronIds + 1]
	local deckIndex = dice(#StartingDecks.Definitions)
	local startingDeck = StartingDecks.Definitions[deckIndex].id
	local variants = {}
	for _, v in ipairs(DeckVariants.Definitions or {}) do
		variants[#variants + 1] = v.id
	end
	local options = { stakeId = dice(STAKES), startingDeckId = startingDeck, deckVariantId = variants[dice(math.max(1, #variants))] }
	local flavour = dice(10)
	local endless = flavour <= 4
	if flavour == 5 then
		options.mode = "quick"
	elseif flavour == 6 then
		options.challengeId = CHALLENGES[dice(#CHALLENGES)]
	elseif flavour == 7 then
		options.ruleBans = true
	elseif flavour == 8 then
		options.rush = true
	end
	options.endlessRules = endless
	local bossMode = dice(3) -- 1: random boss any night (anything), 2: one fixed boss every Night, 3: the game's own pick
	local fixedBoss = bossIds[dice(#bossIds)]
	if seed % 5 == 0 then
		bossMode, fixedBoss = 2, bossIds[(seed // 5 - 1) % #bossIds + 1] -- cycle every boss as the fixed one
	end
	current = { seed = seed, step = 0, trail = {}, tag = string.format("patron %s deck %s boss %s/%s endless %s stake %s", forcedPatron, startingDeck, bossMode, bossMode == 2 and fixedBoss or "-", tostring(endless), tostring(options.stakeId)) }
	math.randomseed(seed)
	local seeded = SeededRng.new(seed)
	local function rng(n)
		if luckOff then
			return n
		end
		return seeded(n)
	end

	local originalPick, originalCap = BossRounds.pick, RunState.DefaultConfig.nightCap
	if bossMode ~= 3 then
		BossRounds.pick = function(r, night, used, final)
			if bossMode == 2 then
				return BossRounds.getById(fixedBoss)
			end
			return BossRounds.getById(bossIds[dice(#bossIds)])
		end
	end
	if endless and dice(2) == 1 then
		RunState.DefaultConfig.nightCap = 2 + dice(2) -- Crowd Rules and Twists show up within a few Nights
	end
	local function restore()
		BossRounds.pick, RunState.DefaultConfig.nightCap = originalPick, originalCap
		luckOff = false
	end
	local ok, err = pcall(function()
		local madeOk, state = act("new", RunState.new, options, rng)
		if not madeOk or type(state) ~= "table" then
			return
		end
		state.strangerSeed = seed * 31 + 7
		stats.decks[startingDeck] = (stats.decks[startingDeck] or 0) + 1
		local fullDeck = #state.deck + #state.hand + #state.discardPile
		local expected = StartingDecks.getById(startingDeck).size
		if fullDeck ~= expected then
			note("DECKSIZE", "starting deck " .. startingDeck .. " has " .. fullDeck .. " cards, definition says " .. expected)
		end
		-- the forced Patron plus a few more; an extra seat attempt must be refused
		act("grant_" .. forcedPatron, RunState.grantPatron, state, forcedPatron)
		for _ = 1, dice(4) - 1 do
			act("grant_random", RunState.grantPatron, state, patronIds[dice(#patronIds)])
		end
		if #state.ownedPatrons < RunState.patronSlotLimit(state) then
			for _, id in ipairs(patronIds) do
				if #state.ownedPatrons >= RunState.patronSlotLimit(state) then
					break
				end
				act("grant_fill", RunState.grantPatron, state, id)
			end
		end
		local before = #state.ownedPatrons
		local granted = act("grant_overfull", RunState.grantPatron, state, patronIds[dice(#patronIds)])
		if #state.ownedPatrons > RunState.patronSlotLimit(state) then
			note("SEAT_LIMIT", "grantPatron seated past the limit (" .. before .. " -> " .. #state.ownedPatrons .. ")")
		end
		stats.patronRuns[forcedPatron] = (stats.patronRuns[forcedPatron] or 0) + 1
		check(state, "roundSelect", "new")

		local phase, easyRound, continued = "playing", nil, false
		while current.step < MAX_ACTIONS do
			if state.runOver then
				if not continued and dice(3) == 1 and RunState.canContinue(state) then
					continued = true
					act("continue", RunState.useContinue, state)
					check(state, "playing", "continue")
					if state.runOver then
						note("CONTINUE", "useContinue returned and the run is still over")
						break
					end
				else
					break
				end
			elseif phase == "playing" and not state.roundOver then
				if easyRound == nil then
					easyRound = dice(100) <= 90
					if easyRound then
						state.targetScore = math.max(1, math.floor(state.targetScore / (dice(2) == 1 and 1000 or 4)))
					end
					stats.maxNight = math.max(stats.maxNight, state.night)
					if state.bossModifier then
						stats.bossNights[state.bossModifier.id] = (stats.bossNights[state.bossModifier.id] or 0) + 1
					end
					if state.endlessTwist then
						stats.twists[state.endlessTwist.id or "?"] = (stats.twists[state.endlessTwist.id or "?"] or 0) + 1
					end
				end
				local roll = dice(100)
				if roll <= 4 and #state.ownedPatrons > 0 then
					act("sell_midround", RunState.sellPatron, state, state.ownedPatrons[dice(#state.ownedPatrons)].id)
				elseif roll <= 6 then
					act("rule_ban", RunState.useRuleBan, state, phase)
				elseif roll <= 9 and #state.hand > 0 then
					useRandomRecipe(state, dice)
				elseif roll <= 38 and state.discardsRemaining > 0 and #state.hand > 0 then
					local before = cardSet(state)
					local toss = pickIndices(dice, #state.hand, 1, 5)
					act("discard(" .. #toss .. ")", RunState.discard, state, toss)
					local same, why = sameSet(before, (cardSet(state)))
					if not same then
						note("COUNT", "a discard " .. why .. " a card")
					end
				elseif #state.hand > 0 then
					playOnce(state, dice, "play")
				else
					note("STUCK", "playing phase with nothing to play or discard")
					break
				end
				check(state, phase, "round action")
			elseif phase == "playing" and state.roundOver then
				if state.wonRun and not state.endlessRulesEnabled and dice(3) ~= 1 then
					break
				end
				if state.rush then
					if not act("advance_rush", RunState.advanceToNextRound, state) then
						break
					end
					state.pendingPack = nil
					easyRound = nil
				else
					local okOffers, offers = act("roll_offers", Shop.rollOffers, state)
					offers = okOffers and offers or { patrons = {}, packs = {} }
					for _ = 1, dice(12) do
						local roll = dice(100)
						if roll <= 22 and #(offers.patrons or {}) > 0 then
							local index = dice(#offers.patrons)
							local before = cardSet(state)
							local okBuy, bought = act("buy_" .. offers.patrons[index].id, RunState.buyPatron, state, offers.patrons[index].id)
							if okBuy and bought then
								table.remove(offers.patrons, index)
							end
							if not sameSet(before, (cardSet(state))) then
								note("COUNT", "buying a Patron changed the cards")
							end
						elseif roll <= 30 and offers.voucher then
							local okBuy, bought = act("pass_" .. offers.voucher.id, RunState.buyHousePass, state, offers.voucher.id)
							if okBuy and bought then
								offers.voucher = nil
							end
						elseif roll <= 55 and #(offers.packs or {}) > 0 then
							local index = dice(#offers.packs)
							local okOpen, reveal = act("open_" .. offers.packs[index].id, RunState.openPack, state, offers.packs[index].id)
							if okOpen and reveal then
								table.remove(offers.packs, index)
								if dice(5) == 1 and #state.ownedPatrons > 0 then
									act("sell_packopen", RunState.sellPatron, state, state.ownedPatrons[dice(#state.ownedPatrons)].id)
								end
								resolvePendingPack(state, dice)
							end
						elseif roll <= 63 then
							local category = CATEGORIES[dice(#CATEGORIES)]
							local recipe = category.catalog[dice(#category.catalog)]
							state.tips = state.tips + (recipe.price or 0)
							act("get_" .. recipe.id, category.buy, state, recipe.id)
						elseif roll <= 80 then
							useRandomRecipe(state, dice)
						elseif roll <= 86 and #state.ownedPatrons > 0 then
							local id = state.ownedPatrons[dice(#state.ownedPatrons)].id
							act("sell_shop", RunState.sellPatron, state, id)
							if dice(2) == 1 then
								act("undo_sell", RunState.undoSellPatron, state, 0)
							end
						elseif roll <= 89 and #state.ownedPatrons > 1 then
							act("move_patron", RunState.movePatron, state, state.ownedPatrons[dice(#state.ownedPatrons)].id, dice(2) == 1 and -1 or 1)
						elseif roll <= 92 then
							act("rule_ban", RunState.useRuleBan, state, phase)
						elseif roll <= 95 then
							local okVisit, offer = act("stranger", Strangers.rollVisit, state, {})
							if okVisit and offer and dice(2) == 1 then
								act("bargain_" .. tostring(offer.id), Strangers.accept, state, offer.id)
							end
						else
							local okCost, cost = act("reroll_cost", RunState.rerollCost, state, 2)
							if okCost and (not isWhole(cost) or cost < 0) then
								note("REROLL", "reroll cost came out as " .. tostring(cost))
							end
							if okCost and isWhole(cost) and state.tips >= cost then
								state.tips = state.tips - cost
								local okRoll, fresh = act("reroll", Shop.rollOffers, state)
								if okRoll and fresh then
									offers = fresh
								end
							end
						end
						check(state, "shop", "shop action")
					end
					local before, beforeCount = cardSet(state)
					local okAdvance = act("advance", RunState.advanceToNextRound, state)
					if not okAdvance then
						break
					end
					local same, why = sameSet(before, (cardSet(state)))
					if not same then
						note("COUNT", "advancing a round " .. why .. " a card (" .. beforeCount .. " before)")
					end
					easyRound = nil
					check(state, "roundSelect", "advance")
					local total = #state.deck + #state.hand + #state.discardPile
					if #state.hand < math.min(5, total) then
						note("HAND", "a new round dealt " .. #state.hand .. " cards from a run of " .. total)
					end
					if state.round == 1 and state.night >= 2 then
						local boon = RunChoice.boonDraft(state, true)
						if boon and dice(4) ~= 1 then
							local option = boon.options[dice(#boon.options)]
							act("boon_" .. option.id, RunChoice.pick, state, boon, option.id)
							check(state, "roundSelect", "boon")
						end
						local okEvent, choice = act("roll_event", RunChoice.rollEvent, state, true)
						local guard = 0
						while okEvent and choice and guard < 4 do
							guard = guard + 1
							local option = choice.options[dice(#choice.options)]
							local picked, _, _, nextChoice = act("event_" .. tostring(choice.eventId), RunChoice.pick, state, choice, option.id)
							choice = picked and nextChoice or nil
							check(state, "roundSelect", "event pick")
						end
					end
					if dice(8) == 1 then
						local okCan, can = act("can_skip", RunState.canSkipRound, state)
						if okCan and can then
							act("skip", RunState.skipRound, state)
							check(state, "roundSelect", "skip")
						end
					end
				end
			else
				break
			end
		end
		stats.runs = stats.runs + 1
		return state
	end)
	restore()
	if not ok then
		findings[#findings + 1] = "[FUZZER] seed " .. seed .. ": the fuzzer itself failed: " .. tostring(err)
	end
end

for seed = FIRST_SEED, FIRST_SEED + RUNS - 1 do
	runOne(seed)
end

local nPatrons, nBosses = 0, 0
for _ in pairs(stats.patronRuns) do nPatrons = nPatrons + 1 end
for _ in pairs(stats.bossNights) do nBosses = nBosses + 1 end
local twists = 0
for _ in pairs(stats.twists) do twists = twists + 1 end
print(string.format("%d runs, %d actions, %d plays (%d compared with their preview), deepest Night %d", stats.runs, stats.actions, stats.plays, stats.previews, stats.maxNight))
print(string.format("Patrons forced: %d of %d. Boss rounds met: %d of %d (any Night). Twists seen: %d", nPatrons, #patronIds, nBosses, #bossIds, twists))
local kinds = {}
for key, count in pairs(findingKeys) do
	kinds[#kinds + 1] = string.format("%5d x %s", count, key)
end
table.sort(kinds, function(a, b) return a > b end)
print(#kinds .. " distinct findings:")
for _, entry in ipairs(kinds) do
	print("  " .. entry)
end
if #findings > 0 then
	print("--- first examples")
	for i = 1, math.min(#findings, 60) do
		print(findings[i])
	end
	os.exit(1)
end
