-- Pair build: wins with Pair and Two Pair plays, levels them, and buys Patrons that pay on pairs.
-- Contract: tools/sim/builds/README.lua.

local PAIR_PATRONS = {
	matchmaker = 1.0, twin_tally = 0.8, double_feature = 0.9,
	lucky_dice = 0.9,        -- +15 Chips with a Pair
	regulars_round = 1.2,    -- +10 Mult with a Pair
	big_portions = 0.9,      -- +25 Chips with a Pair
	pair_parade = 1.0,       -- +2 Mult per scoring card with a Pair (a Pair has only 2, banned by one Boss)
	double_down = 0.9,       -- +10 Mult on exactly Two Pair
	twin_spoons = 0.9,       -- +10 Mult on Two Pair
	pair_bonds = 0.8,        -- grows with Pairs and Two Pairs played
	lucky_penny_jar = 0.6,   -- a Tip per Pair hand
	small_plate = 0.5,       -- +8 Mult with 3 or fewer cards: a Pair play is 2 cards
	ferry_captain = 0.1,     -- exactly 3 cards, rarely
}

-- Hand-agnostic flat or scaling value: fine for any build, mildly welcome.
local GENERIC = {
	the_regular = 0.3, the_bard = 0.1, good_company = 0.2, night_owl = 0.15, regulars_chair = 0.2,
	rising_dough = 0.2, stack_of_plates = 0.15, bread_starter = 0.25, slow_cooker = 0.25, house_tab = 0.2,
	cobweb_shelf = 0.1, fair_share = 0.1, efficient_service = 0.2, early_bird = 0.1, final_bow = 0.25,
	curtain_call = 0.15, repeat_customer = 0.3, the_understudy = 0.2, the_apprentice = 0.2, second_opinion = 0.2,
	full_house_crowd = 0.2, tab_regulars = 0.1, tip_jar = 0.2, discard_special = 0.2, spare_shuffle = 0.2,
	lighthouse_keeper = 0.2, extra_chair = 0.2, second_helpings = 0.3, boon_keeper = 0.1,
	house_favorite = 0.1, veterans_table = 0.1, tasting_menu = 0,
	jack_of_all_trades = 0.1, queens_gambit = 0.1, perfect_ten = 0.05, ace_of_the_house = 0.1,
}

-- Pay only for other hand types (or need 4/5 distinct cards): dead weight for a pair deck.
local OTHER_HANDS = {
	threes_company = true, all_hands_in = true, straight_shooter = true, all_matching = true, house_special = true,
	steady_hand = true, ladder_builder = true, long_road = true, royal_road = true, stair_climber = true,
	flush_fan = true, full_palette = true, full_suit_feast = true, color_matcher = true, kitchen_duo = true,
	triple_treat = true, foursome_table = true, triple_scoop = true, lone_wolf = true, sand_merchant = true,
	suit_sampler = true, marsh_gardener = true, tasting_menu = true, overtime = true,
}
-- Suit patrons: a Pair brings only 2 scoring cards, so these pay half as often.
local SUIT_ONLY = {
	suit_yourself = true, sparkling_service = true, rowdy_bunch = true, sharp_dressed = true,
	warm_hearth = true, meadow_bee = false, even_keel = false,
}

local function rankCounts(hand)
	local counts, order = {}, {}
	for _, card in ipairs(hand) do
		if not counts[card.rank] then
			counts[card.rank] = 0
			order[#order + 1] = card.rank
		end
		counts[card.rank] = counts[card.rank] + 1
	end
	return counts, order
end

local PROFILE = {
	id = "pair",
	label = "Pair build",
	hands = {
		["Pair"] = 1.0,
		["Two Pair"] = 1.1,
		["Three of a Kind"] = 1.0, -- trips still count as "contains a Pair" for most Pair Patrons
		["Full House"] = 1.0,
		["Four of a Kind"] = 1.0,
	},
	playBias = 0.0,
	drawFirst = false,
	recipeHand = "Pair",
	patronBonus = function(def, owned)
		local id = def.id
		if PAIR_PATRONS[id] then
			return PAIR_PATRONS[id]
		end
		if OTHER_HANDS[id] then
			return -0.7
		end
		if SUIT_ONLY[id] then
			return -0.3
		end
		return GENERIC[id] or 0
	end,
	keepRule = function(hand)
		local counts = rankCounts(hand)
		local keep, kept = {}, 0
		for _, card in ipairs(hand) do
			if counts[card.rank] >= 2 then
				keep[#keep + 1] = card
			end
		end
		if #keep > 0 then
			return keep -- every pair, trip and quad stays, the rest is tossed to draw a second pair
		end
		-- no pair yet: hold the two highest cards, hoping to pair them
		local sorted = {}
		for _, card in ipairs(hand) do
			sorted[#sorted + 1] = card
		end
		table.sort(sorted, function(a, b) return a.rank > b.rank end)
		for i = 1, math.min(2, #sorted) do
			keep[#keep + 1] = sorted[i]
			kept = kept + 1
		end
		return keep
	end,
}

-- Commitment: a build Patron (bonus 0.8 or more) is worth three times what the neutral probe says, like a player who chases the build.
local innerBonus = PROFILE.patronBonus
PROFILE.patronBonus = function(def, owned)
	local b = innerBonus(def, owned)
	if b < 0 then return b * 0.25 end -- a Patron for another hand is a small loss, not a ban: the build still plays other hands half the time
	if b >= 0.8 then return b * 3 end
	return b
end
return PROFILE
