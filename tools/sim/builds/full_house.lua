-- Full House build: wins with Full House plays, with Three of a Kind and Pair as stepping stones.
-- Contract: tools/sim/builds/README.lua.

local FH_PATRONS = {
	second_course = 1.4, banquet_hall = 2.0,
	house_special = 2.5,     -- +22 Mult on a Full House
	kitchen_duo = 1.8,       -- +110 Chips on a Full House
	twin_spoons = 1.5,       -- +8 Mult and +9 per Full House Level on a Two Pair
	triple_scoop = 1.8,      -- +30 Mult on Three of a Kind or Full House
	threes_company = 1.0,    -- +18 Mult when the hand holds three of a rank
	regulars_round = 0.9,    -- +10 Mult with a Pair (a Full House holds one)
	big_portions = 0.8,      -- +25 Chips with a Pair
	lucky_dice = 0.7,        -- +15 Chips with a Pair
	pair_parade = 1.0,       -- +2 Mult per scoring card, a Full House scores 5
	steady_hand = 0.9,       -- +5 Mult on exactly 5 cards: every Full House
	lucky_penny_jar = 0.5,   -- a Tip per hand that holds a Pair
	pair_bonds = 0.2,        -- counts only Pair and Two Pair plays
	triple_treat = 0.3,      -- exactly Three of a Kind: a stepping stone only
	full_house_crowd = 0.5,  -- x1.13 per other Patron, fits a wide table
	fair_share = 0.5,        -- +4 Chips per scoring card, 5 on a Full House
}

-- Flat or scaling value for any build.
local GENERIC = {
	the_regular = 0.3, the_bard = 0.25, good_company = 0.3, night_owl = 0.15, regulars_chair = 0.2,
	rising_dough = 0.2, stack_of_plates = 0.15, bread_starter = 0.25, slow_cooker = 0.25, house_tab = 0.2,
	cobweb_shelf = 0.1, efficient_service = 0.2, early_bird = 0.1, final_bow = 0.3,
	curtain_call = 0.2, repeat_customer = 0.3, the_understudy = 0.2, the_apprentice = 0.2, second_opinion = 0.2,
	tab_regulars = 0.1, tip_jar = 0.2, discard_special = 0.3, spare_shuffle = 0.3,
	lighthouse_keeper = 0.3, extra_chair = 0.4, second_helpings = 0.5, boon_keeper = 0.1,
	lantern_lighter = 0.1, veterans_table = 0.1, tasting_menu = 0, overtime = 0.1,
	house_favorite = 0.1, jack_of_all_trades = 0.1, queens_gambit = 0.1, ace_of_the_house = 0.1,
}

-- Pay only for other hands, or for 3 or fewer cards, or for four of a kind.
local OTHER_HANDS = {
	double_down = true, all_hands_in = true, foursome_table = true,
	straight_shooter = true, long_road = true, stair_climber = true, ladder_builder = true, royal_road = true,
	all_matching = true, flush_fan = true, full_palette = true, full_suit_feast = true, color_matcher = true,
	sand_merchant = true, marsh_gardener = true, lone_wolf = true,
	small_plate = true, ferry_captain = true, suit_sampler = true,
}
local SUIT_ONLY = {
	suit_yourself = true, sparkling_service = true, rowdy_bunch = true, sharp_dressed = true, warm_hearth = true,
}

local function rankGroups(hand)
	local by, ranks = {}, {}
	for _, card in ipairs(hand) do
		if not by[card.rank] then by[card.rank] = {}; ranks[#ranks + 1] = card.rank end
		table.insert(by[card.rank], card)
	end
	-- biggest group first, then higher rank
	table.sort(ranks, function(a, b)
		if #by[a] ~= #by[b] then return #by[a] > #by[b] end
		return a > b
	end)
	return by, ranks
end

local PROFILE = {
	id = "full_house",
	label = "Full House build",
	hands = {
		["Full House"] = 1.5,
		["Four of a Kind"] = 0.6,   -- a happy accident, not the plan
		["Three of a Kind"] = 0.9,  -- stepping stone while no Full House shows
		["Pair"] = 0.2,
	},
	playBias = 0.0,
	recipeHand = "Full House",
	drawFirst = false,
	patronBonus = function(def, owned)
		local id = def.id
		if FH_PATRONS[id] then return FH_PATRONS[id] end
		if OTHER_HANDS[id] then return -1 end
		if SUIT_ONLY[id] then return -0.5 end
		return GENERIC[id] or 0
	end,
	keepRule = function(hand)
		local by, ranks = rankGroups(hand)
		local top = ranks[1] and by[ranks[1]]
		local keep = {}
		local function add(cards, n)
			for i = 1, math.min(n or #cards, #cards) do keep[#keep + 1] = cards[i] end
		end
		if top and #top >= 4 then
			add(top, 4)                      -- quad: keep it, a kicker pair is not worth tossing it
			return keep
		end
		if top and #top == 3 then
			add(top, 3)
			local second = ranks[2] and by[ranks[2]]
			if second and #second >= 2 then add(second, 2) end -- triple plus a pair: already a Full House
			return keep                      -- triple only: toss the rest to draw a pair
		end
		-- no triple: keep every pair (two pairs draw the third card of either), else the two highest cards
		local pairs_ = 0
		for _, r in ipairs(ranks) do
			if #by[r] >= 2 then add(by[r], 2); pairs_ = pairs_ + 1 end
		end
		if pairs_ > 0 then return keep end
		local sorted = {}
		for _, c in ipairs(hand) do sorted[#sorted + 1] = c end
		table.sort(sorted, function(a, b) return a.rank > b.rank end)
		add(sorted, 2)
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
