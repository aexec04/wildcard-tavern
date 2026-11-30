--[[
	three_kind.lua: the Three of a Kind build (Three and Four of a Kind plays). Contract in README.lua.
	Direct payers: Triple Treat, Triple Scoop, Three's Company, Foursome Table, All Hands In. Generic pair Patrons
	(Lucky Dice, Regulars' Round, Big Portions, Pair Parade, Lucky Penny Jar) also fire on trips and quads.
	Small Plate and Ferry Captain pay for the three-card play a trips hand makes. Menu Recipes: Triple Threat,
	Fourth Round, Row Platter (with Straight) and Feast Platter (with Full House). Twin Card and Copy the Order
	build extra copies of a rank. Patrons that only pay for Two Pair, Straight, Flush or High Card are penalised.
]]

local DIRECT = {
	trio_tally = 1.4, triple_crown = 1.8,
	triple_scoop = 1.3,    -- +30 Mult on Three of a Kind or Full House
	threes_company = 1.2,  -- +18 Mult on trips, Full House, quads
	triple_treat = 0.6,    -- +12 Mult on exactly Three of a Kind
	foursome_table = 0.5,  -- x2 Mult on Four of a Kind (rare, but huge)
	all_hands_in = 0.2,    -- +25 Mult on Four of a Kind
	lucky_dice = 0.2,      -- +15 Chips on any pair-like hand, trips included
	regulars_round = 0.3,  -- +10 Mult on any pair-like hand
	big_portions = 0.2,    -- +25 Chips on any pair-like hand
	pair_parade = 0.2,     -- +2 Mult per scoring card with a Pair inside
	lucky_penny_jar = 0.1, -- Tips on any hand with a Pair
	small_plate = 0.6,     -- +8 Mult for 3 or fewer cards: the bot can play bare trips
	ferry_captain = 0.6,   -- +10 Chips for exactly 3 cards
	repeat_customer = 0.4, -- x2.5 when the hand type was already played this round: trips repeats a lot
	house_special = 0.2,   -- Full House is an accepted fallback shape
	kitchen_duo = 0.2,
	full_house_crowd = 0.1,
}

-- Pay for any hand, and more discards help dig for a third card.
local HELPFUL = {
	second_helpings = 0.6, spare_shuffle = 0.5, lighthouse_keeper = 0.4, discard_special = 0.4,
	extra_chair = 0.5, efficient_service = 0.2, lantern_lighter = 0.2, final_bow = 0.2, early_bird = 0.2,
	house_tab = 0.2, slow_cooker = 0.2, rising_dough = 0.2, bread_starter = 0.2, stack_of_plates = 0.2,
	regulars_chair = 0.1, night_owl = 0.1, good_company = 0.1, curtain_call = 0.1,
	the_understudy = 0.1, second_opinion = 0.1, the_apprentice = 0.1, boss_bane = 0.1,
	-- rank Patrons on a rank the trips hold: three scoring cards of one rank make these fire three times over
	ace_of_the_house = 0.3, jack_of_all_trades = 0.3, queens_gambit = 0.3, perfect_ten = 0.3,
	summit_guide = 0.25, meadow_bee = 0.2, odd_duck = 0.2, even_keel = 0.2, vip_table = 0.2,
	fair_share = 0.15,
	-- Overtime draws one fewer card: harms finding a third of a rank
	overtime = -0.1,
}

-- Pay only for hands trips are not.
local DEAD = {
	twin_spoons = -0.8, double_down = -0.8, pair_bonds = -0.5,
	straight_shooter = -0.9, stair_climber = -0.9, long_road = -0.9, ladder_builder = -0.9, royal_road = -0.9,
	steady_hand = -0.6,
	all_matching = -0.9, flush_fan = -0.9, full_palette = -0.9, full_suit_feast = -0.8, color_matcher = -0.4,
	suit_yourself = -0.4, sparkling_service = -0.4, rowdy_bunch = -0.4, sharp_dressed = -0.4, suit_sampler = -0.5,
	sand_merchant = -0.8, marsh_gardener = -0.4, warm_hearth = -0.3,
	lone_wolf = -0.9,
}

local PROFILE = {
	id = "three_kind",
	label = "Three of a Kind build",
	hands = {
		["Three of a Kind"] = 1.0,
		["Four of a Kind"] = 1.3,
		["Full House"] = 0.7, -- holds trips, so Three's Company and Triple Scoop still fire
	},
	playBias = 0.0,
	recipeHand = "Three of a Kind",
	drawFirst = false,

	patronBonus = function(def, owned)
		local id = def.id
		if DIRECT[id] then return DIRECT[id] end
		if DEAD[id] then return DEAD[id] end
		if HELPFUL[id] then return HELPFUL[id] end
		local tags = def.tags
		if tags then
			for _, t in ipairs(tags) do
				if t == "pairs" then return 0.1 end
			end
			for _, t in ipairs(tags) do
				if t == "straight" then return -0.7 end
			end
			for _, t in ipairs(tags) do
				if t == "flush" then return -0.3 end
			end
		end
		return 0
	end,

	-- Keep the biggest rank group (quads, trips, then a pair, higher rank first). With two pair keep the higher one only:
	-- redrawing three cards finds a third of a kind more often than one card finds a Full House.
	keepRule = function(hand)
		local groups = {}
		for _, card in ipairs(hand) do
			local g = groups[card.rank]
			if not g then g = {}; groups[card.rank] = g end
			g[#g + 1] = card
		end
		local best
		for rank, g in pairs(groups) do
			if #g >= 2 then
				if not best or #g > #groups[best] or (#g == #groups[best] and rank > best) then
					best = rank
				end
			end
		end
		if not best then return nil end -- no pair yet: let the bot's default draw decide
		local keep = {}
		for _, card in ipairs(groups[best]) do keep[#keep + 1] = card end
		-- trips already: also keep a second pair for a Full House
		if #groups[best] == 3 then
			for rank, g in pairs(groups) do
				if rank ~= best and #g == 2 then
					for _, card in ipairs(g) do keep[#keep + 1] = card end
				end
			end
		end
		return keep
	end,

	reroll = true,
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
