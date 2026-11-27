-- HIGH CARD build: play single strong cards (a High Card scores only its top card), pile flat Mult on
-- Lone Wolf and friends, keep Aces and Kings, discard the rest. Modelled on a tester who nearly won this way.
local FAVOURED = {
	solo_act = 2.5,
	-- name = bonus (fraction on top of the probe gain)
	lone_wolf = 3.0, idle_hands = 2.0, repeat_customer = 1.2, house_favorite = 1.5, final_bow = 1.0, lantern_lighter = 1.0,
	the_regular = 1.0, the_bard = 0.9, ace_of_the_house = 1.0, vip_table = 0.8, summit_guide = 0.8,
	small_plate = 0.8, discard_special = 0.7, lighthouse_keeper = 0.7, spare_shuffle = 0.7,
	curtain_call = 0.6, early_bird = 0.6, efficient_service = 0.5, second_helpings = 0.6, overtime = 0.6,
	extra_chair = 0.5, good_company = 0.5, full_house_crowd = 0.6, bread_starter = 0.6, slow_cooker = 0.5,
	rising_dough = 0.5, night_owl = 0.5, house_tab = 0.5, stack_of_plates = 0.4, regulars_chair = 0.4,
	cobweb_shelf = 0.4, veterans_table = 0.4, boon_keeper = 0.4, jack_of_all_trades = 0.5, queens_gambit = 0.5,
	perfect_ten = 0.3, color_matcher = 0.5, even_keel = 0.4, odd_duck = 0.4, marsh_gardener = 0.3,
	meadow_bee = 0.2, warm_hearth = 0.3, ferry_captain = 0.2, fair_share = 0.1,
	suit_yourself = 0.25, sparkling_service = 0.25, rowdy_bunch = 0.25, sharp_dressed = 0.25,
	the_understudy = 0.3, second_opinion = 0.3, the_apprentice = 0.3, duke_goldleaf = 0.2, clover_queen = 0.2, jolly_jester = 0.2,
	-- economy keeps the run alive
	tip_jar = 0.3, spare_change = 0.3, rainy_day_fund = 0.2, big_spender = 0.2, boss_bane = 0.3, savings_club = 0.2,
	nest_egg = 0.2, tab_regulars = 0.1, quick_service = 0.1,
}
local DEAD = { -- pay only for other hands
	lucky_dice = true, regulars_round = true, threes_company = true, all_hands_in = true, straight_shooter = true,
	all_matching = true, big_portions = true, double_down = true, house_special = true, steady_hand = true,
	flush_fan = true, suit_sampler = true, full_suit_feast = true, twin_spoons = true, triple_treat = true,
	foursome_table = true, kitchen_duo = true, pair_parade = true, stair_climber = true, long_road = true,
	ladder_builder = true, royal_road = true, lucky_penny_jar = true, full_palette = true, triple_scoop = true,
	pair_bonds = true, tasting_menu = true, estate_sale = true, sand_merchant = true, penny_pincher = true,
}

local PROFILE = {
	id = "high_card",
	label = "High Card build",
	hands = { ["High Card"] = 1.0 },
	playBias = 0.0,
	recipeHand = "High Card",
	patronBonus = function(def, owned)
		if DEAD[def.id] then return -0.9 end
		return FAVOURED[def.id] or 0
	end,
	keepRule = function(hand)
		-- keep the best two high cards (Aces and Kings first); a single pair is not worth chasing
		local sorted = {}
		for i, c in ipairs(hand) do sorted[i] = c end
		table.sort(sorted, function(a, b) return a.rank > b.rank end)
		local keep = {}
		for i = 1, math.min(3, #sorted) do
			if sorted[i].rank >= 11 or i == 1 then keep[#keep + 1] = sorted[i] end
		end
		return keep
	end,
	reroll = true,
}

-- Commitment: a build Patron (bonus 1.4 or more) is worth three times what the neutral probe says, like a player who chases the build.
local innerBonus = PROFILE.patronBonus
PROFILE.patronBonus = function(def, owned)
	local b = innerBonus(def, owned)
	if b < 0 then return b * 0.25 end -- a Patron for another hand is a small loss, not a ban: the build still plays other hands half the time
	if b >= 1.4 then return b * 3 end
	return b
end
return PROFILE
