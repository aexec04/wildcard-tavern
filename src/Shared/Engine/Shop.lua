--[[
	Shop.lua
	Pure shop-offer generation: what's on sale for one shop visit. No Roblox
	APIs, so the server and the headless simulator (tools/sim) roll offers
	through this exact same code.

	Layout: 2 Patron offers + 2 Pack offers every visit, plus an occasional
	single Voucher (House Pass) offer -- see Shop.VOUCHER_CHANCE. Reroll cost
	climbs by REROLL_COST_STEP each reroll within a single shop visit, then
	resets to REROLL_BASE_COST next visit. Purchases themselves live in
	RunState (buyPatron/openPack/buyHousePass).

	Every roll goes through `state.rng or math.random`, so a seeded run
	(Daily/Weekly/Seed Code -- see SeededRng.lua) gets seeded shop offers and
	a normal run stays random.
]]

local Patrons = require(script.Parent.Patrons)
local Packs = require(script.Parent.Packs)
local HousePasses = require(script.Parent.HousePasses)
local Unlocks = require(script.Parent.Unlocks) -- the unlock drip filters the Patron pool
local Marks = require(script.Parent.Marks) -- the Mark pack offer
local RunState = require(script.Parent.RunState) -- prices and seat limit for the affordable offer rule
local HandEvaluator = require(script.Parent.HandEvaluator)

local Shop = {}

Shop.OFFER_COUNT = 2
Shop.PACK_OFFER_COUNT = 2
Shop.VOUCHER_CHANCE = 0.35
Shop.REROLL_BASE_COST = 5
Shop.REROLL_COST_STEP = 2
Shop.PACK_WEIGHTS = {}
Shop.BUILD_PATRONS = {} -- id = bag weight: Patrons that should show up more often (empty: every Patron weighs 1)
Shop.TAG_WEIGHT_MAX = 0 -- most extra bag entries a Patron gets for sharing tags with seated Patrons -- offer weight per pack category (others 1): Menu Recipes level a build hand

-- A reroll never shows an item the last roll already showed: `avoid` is a set of ids to leave out. It is only applied while
-- enough other items remain, so a small pool still fills the shelf. No `avoid` leaves every draw exactly as it was.
local function withoutAvoided(list, avoid, needed)
	if not avoid then
		return list
	end
	local kept = {}
	for _, entry in ipairs(list) do
		if not avoid[entry.id] then
			kept[#kept + 1] = entry
		end
	end
	if #kept >= needed then
		return kept
	end
	return list
end

local function idSet(list)
	local set = {}
	for _, entry in ipairs(list or {}) do
		set[entry.id] = true
	end
	return set
end

-- SPECIALIST OFFER: once a hand type has been played SPECIALIST_MIN_PLAYS times, one of the two Patron offers of every roll is a
-- Patron made for the hand played most this run (when one is still unseated). It replaces a random offer, so the shelf never
-- grows and prices stay the same. Fixed boards (Daily, Weekly, Seed) skip it so everyone still sees the same shop.
Shop.SPECIALIST_MIN_PLAYS = 3
Shop.SPECIALIST_SLOTS = 1
-- High Card is what every hand falls back to, so it takes longer to count as a build than a hand you have to chase.
Shop.SPECIALIST_MIN_PLAYS_BY_HAND = { ["High Card"] = 8 }
Shop.SPECIALISTS = {
	["High Card"] = { "lone_wolf", "idle_hands" },
	["Three of a Kind"] = { "threes_company", "triple_treat", "triple_scoop", "all_hands_in", "trio_tally", "triple_crown" },
	["Straight"] = { "straight_shooter", "stair_climber", "long_road", "ladder_builder", "trail_boss", "express_line" },
	["Flush"] = { "flush_fan", "all_matching", "full_suit_feast", "full_palette", "color_matcher", "pantry_shelf", "grand_larder" },
	["Full House"] = { "twin_spoons", "kitchen_duo", "house_special", "triple_scoop", "second_course", "banquet_hall" },
	["Four of a Kind"] = { "foursome_table", "triple_scoop", "kitchen_duo" },
	["Straight Flush"] = { "royal_road", "ladder_builder", "flush_fan", "full_palette" },
}

-- The hand type the player is building: the hand with the most Levels (at least 2, from Recipes), else the hand played most
-- this run (ties go to the rarer hand). nil before either reaches its minimum.
function Shop.mostPlayedHand(state)
	local leveled, leveledAt
	for _, name in ipairs(HandEvaluator.HandOrder) do
		local level = (state.handLevels and state.handLevels[name]) or 0
		if level >= 2 and (not leveled or level >= leveledAt) then
			leveled, leveledAt = name, level
		end
	end
	if leveled then
		return leveled
	end
	local best, bestCount
	for _, name in ipairs(HandEvaluator.HandOrder) do
		local count = (state.handStats and state.handStats[name]) or 0
		if count >= (Shop.SPECIALIST_MIN_PLAYS_BY_HAND[name] or Shop.SPECIALIST_MIN_PLAYS) and (not best or count >= bestCount) then
			best, bestCount = name, count
		end
	end
	return best
end

local function applySpecialist(state, offers, available)
	if state.worldPlan ~= nil or #offers == 0 then
		return
	end
	local hand = Shop.mostPlayedHand(state)
	local ids = hand and Shop.SPECIALISTS[hand]
	if not ids then
		return
	end
	local seen = {}
	for _, patron in ipairs(offers) do
		seen[patron.id] = true
	end
	local options = {}
	for _, id in ipairs(ids) do
		if not seen[id] then
			for i, patron in ipairs(available) do
				if patron.id == id then
					options[#options + 1] = i
				end
			end
		end
	end
	-- the shelf shows up to SPECIALIST_SLOTS of them: a build for a rare hand needs its Patrons to turn up
	local shown, isSpecialist = 0, {}
	for _, id in ipairs(ids) do
		isSpecialist[id] = true
		if seen[id] then
			shown = shown + 1
		end
	end
	if shown >= math.min(Shop.SPECIALIST_SLOTS, #offers) or #options == 0 then
		return
	end
	local rng = state.rng or math.random
	local pick = options[rng(#options)]
	local open = {}
	for i, patron in ipairs(offers) do
		if not isSpecialist[patron.id] then
			open[#open + 1] = i
		end
	end
	if #open == 0 then
		return
	end
	offers[open[rng(#open)]] = table.remove(available, pick)
end

local function rollPatronOffers(state, avoid, noSpecialist)
	local rng = state.rng or math.random

	local available = {}
	for _, patron in ipairs(Unlocks.filter(state, "patron", Patrons.Definitions)) do
		local alreadyOwned = false
		for _, owned in ipairs(state.ownedPatrons) do
			if owned.id == patron.id then
				alreadyOwned = true
				break
			end
		end
		if (patron.minNight or 1) > (state.night or 1) then alreadyOwned = true end -- late Patrons wait for their Night
		if not alreadyOwned then
			table.insert(available, patron)
		end
	end

	available = withoutAvoided(available, avoid, Shop.OFFER_COUNT)
	-- Build supply: a Patron that shares a synergy tag with a Patron you already seat sits in the draw bag more often (once more
	-- per shared tag Patron, up to Shop.TAG_WEIGHT_MAX extra), so a table that commits to a build keeps being offered its partners.
	local ownedTags = {}
	for _, owned in ipairs(state.ownedPatrons) do
		for _, tag in ipairs(owned.tags or {}) do
			if tag ~= "flat" then ownedTags[tag] = (ownedTags[tag] or 0) + 1 end
		end
	end
	local offers = {}
	for _ = 1, math.min(Shop.OFFER_COUNT, #available) do
		local bag = {}
		for index, patron in ipairs(available) do
			local weight = Shop.BUILD_PATRONS[patron.id] or 1
			for _, tag in ipairs(patron.tags or {}) do
				if tag ~= "flat" and ownedTags[tag] then weight = weight + ownedTags[tag] end
			end
			for _ = 1, math.min(weight, math.max(Shop.BUILD_PATRONS[patron.id] or 1, 1 + Shop.TAG_WEIGHT_MAX)) do
				bag[#bag + 1] = index
			end
		end
		local i = bag[rng(#bag)]
		table.insert(offers, table.remove(available, i))
	end
	if not noSpecialist then
		for _ = 1, Shop.SPECIALIST_SLOTS do
			applySpecialist(state, offers, available)
		end
	end
	-- Never a dead pick: if nothing offered fits the Tips on hand but some other Patron does, the last offer becomes one
	-- that does (a free seat only; a full table has nothing to buy anyway). Price still decides, nothing is hidden or paid for.
	-- (Daily, Weekly and Seed runs walk a fixed board, state.worldPlan: every player sees the same shop, so Tips never change it)
	if #offers > 0 and state.worldPlan == nil and #state.ownedPatrons < RunState.patronSlotLimit(state) then
		local tips = state.tips or 0
		local fits = false
		for _, patron in ipairs(offers) do
			if RunState.patronPrice(state, patron) <= tips then fits = true end
		end
		if not fits then
			local cheap = {}
			for _, patron in ipairs(available) do
				if RunState.patronPrice(state, patron) <= tips then table.insert(cheap, patron) end
			end
			if #cheap > 0 then
				offers[#offers] = cheap[rng(#cheap)]
			end
		end
	end
	return offers
end

local function rollPackOffers(state, avoid)
	local rng = state.rng or math.random

	local pool = {}
	for _, pack in ipairs(Packs.Definitions) do
		table.insert(pool, pack)
	end
	pool = withoutAvoided(pool, avoid, Shop.PACK_OFFER_COUNT)
	-- Build supply: Menu Recipe packs (which level the hand a build is built on) and Patron packs show up more often. A pack with
	-- weight w sits w times in the draw bag; a drawn pack leaves the bag whole, so the two offers are never the same pack.
	local offers = {}
	for _ = 1, math.min(Shop.PACK_OFFER_COUNT, #pool) do
		local bag = {}
		for _, pack in ipairs(pool) do
			for _ = 1, Shop.PACK_WEIGHTS[pack.category] or 1 do
				bag[#bag + 1] = pack
			end
		end
		local pick = bag[rng(#bag)]
		for i, pack in ipairs(pool) do
			if pack == pick then
				table.remove(pool, i)
				break
			end
		end
		table.insert(offers, pick)
	end
	return offers
end

-- Only offers a House Pass the player doesn't already own, and only some of
-- the time. `rng(n)` only supports integer picks in [1, n], not a float roll
-- like `math.random()`'s no-arg form -- rolling a 1-in-10000 draw against a
-- scaled integer threshold gets the same probability out of the same
-- integer-only contract every other rng() call site uses.
local function rollVoucherOffer(state)
	local rng = state.rng or math.random
	local roll
	if state.rng then
		roll = rng(10000) <= math.floor(Shop.VOUCHER_CHANCE * 10000)
	else
		roll = math.random() <= Shop.VOUCHER_CHANCE
	end
	if not roll then
		return nil
	end
	local available = {}
	for _, pass in ipairs(Unlocks.filter(state, "housePass", HousePasses.Definitions)) do
		if not state.housePasses[pass.id] then
			table.insert(available, pass)
		end
	end
	if #available == 0 then
		return nil
	end
	return available[rng(#available)]
end

-- Rolls one full set of offers. Used for a fresh shop visit and for a reroll
-- alike; tracking the climbing reroll cost is the caller's job.
-- `previous` (a reroll only) = the offers on the shelf now, { patrons = {...}, packs = {...} }: none of them comes back.
function Shop.rollOffers(state, previous)
	local patrons = rollPatronOffers(state, previous and idSet(previous.patrons) or nil, previous ~= nil and not Shop.SPECIALIST_ON_REROLL)
	local packs = rollPackOffers(state, previous and idSet(previous.packs) or nil)
	local voucher = rollVoucherOffer(state)
	-- rolled last, so the other offers of a seeded board stay exactly as they were
	return { patrons = patrons, packs = packs, voucher = voucher, mark = Marks.rollOffer(state) }
end

return Shop
