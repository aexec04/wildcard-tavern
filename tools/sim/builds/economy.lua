-- Tips economy build: bank Tips for interest (1 per 5 held, cap 5, 10 with Nest Egg, +3 Savings Account), buy Patrons that
-- scale over a run early, sell the Tip-only earners once the table fills, spend big late. The banking floor itself is set with
-- the run option --bank N (the contract has no field for it); see economy_notes.md.
local EARNERS = { -- pay Tips, little score: good early, first to sell once the table is full
	tip_jar = true, big_spender = true, spare_change = true, rainy_day_fund = true, boss_bane = true,
	savings_club = true, quick_service = true, lucky_penny_jar = true, sand_merchant = true,
}
local HELD = { tab_regulars = true, penny_pincher = true } -- score off held Tips: pay off while banking
local SCALERS = { -- grow over Nights and rounds
	slow_cooker = true, house_tab = true, regulars_chair = true, rising_dough = true, stack_of_plates = true,
	bread_starter = true, night_owl = true, veterans_table = true, cobweb_shelf = true, tasting_menu = true,
	estate_sale = true, pair_bonds = true, boon_keeper = true,
}

return {
	id = "economy",
	label = "Tips economy",
	hands = { -- equal across hands: no hand preference
		["High Card"] = 1, ["Pair"] = 1, ["Two Pair"] = 1, ["Three of a Kind"] = 1, ["Straight"] = 1,
		["Flush"] = 1, ["Full House"] = 1, ["Four of a Kind"] = 1, ["Straight Flush"] = 1,
	},
	playBias = 0.0,
	patronBonus = function(def, owned)
		local id = def.id
		local n = #owned
		if id == "gold_standard" then return 1.0 end -- x per Tip held
		if id == "nest_egg" then return 1.0 end -- doubles the interest cap
		if SCALERS[id] then return 0.5 end
		if HELD[id] then return 0.4 end
		if EARNERS[id] then
			if n >= 4 then return -0.5 end -- late: weak, sold first
			return 0.6
		end
		return 0
	end,
	reroll = false, -- rerolls eat the bank
}
