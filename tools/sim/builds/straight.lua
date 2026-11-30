--[[
	straight.lua: the Straight build (Straight and Straight Flush plays). Contract in README.lua.
	Straight Shooter, Stair Climber, Long Road, Ladder Builder, Royal Road and Steady Hand pay it directly. Flush
	Patrons only half-pay (a Straight Flush is rare), pair Patrons never pay (a Straight has no pairs), and small
	hands (Small Plate, Lone Wolf) fight the five-card shape.
]]

local DIRECT = {
	express_line = 2.2,     -- x0.25 more per Straight Level
	straight_shooter = 2.4, -- +18 Mult on Straight / Straight Flush
	long_road = 2.0,        -- +12 Mult on Straight
	stair_climber = 2.0,    -- +80 Chips on Straight / Straight Flush
	trail_boss = 2.0,       -- +2 Mult per Discard used on a Straight
	ladder_builder = 2.0,   -- +2 Mult per scoring card
	royal_road = 1.8,       -- x2 Mult with an Ace in the straight
	steady_hand = 1.2,      -- +5 Mult for exactly 5 cards (every straight)
}

-- Pay for any hand, and a straight draws more with more cards and more discards.
local HELPFUL = {
	extra_chair = 0.6,       -- one more card in hand: more runs to find
	second_helpings = 0.7,   -- +1 Discard
	spare_shuffle = 0.5,     -- Mult per Discard left
	lighthouse_keeper = 0.4,
	discard_special = 0.4,
	efficient_service = 0.2,
	lantern_lighter = 0.2,
	overtime = 0.0,          -- one fewer card hurts a five-card hand
	final_bow = 0.2,
	early_bird = 0.2,
	house_tab = 0.2, slow_cooker = 0.2, rising_dough = 0.2, bread_starter = 0.2, stack_of_plates = 0.2,
	regulars_chair = 0.1, night_owl = 0.1, good_company = 0.1,
	repeat_customer = 0.1,   -- x2.5 on a repeated hand type: a straight build repeats Straight a lot
	the_understudy = 0.1, second_opinion = 0.1, the_apprentice = 0.1, -- copy a straight Patron if it is placed well
	boss_bane = 0.1,
	-- a Straight Flush also pays these, but only the rare times the run is one suit
	full_palette = -0.3, flush_fan = -0.3, all_matching = -0.3,
}

-- Pay only for hands a Straight is not (pairs, High Card, small hands).
local DEAD = {
	lone_wolf = -0.9, small_plate = -0.9, pair_parade = -1, lucky_penny_jar = -0.9, big_portions = -0.9,
	twin_spoons = -1, triple_treat = -1, foursome_table = -1, kitchen_duo = -1, triple_scoop = -1,
	threes_company = -1, regulars_round = -1, lucky_dice = -0.9, all_hands_in = -0.9, double_down = -0.9,
	house_special = -0.9, full_house_crowd = -0.8, pair_bonds = -0.8, ferry_captain = -0.8, the_regular = -0.5,
}

local PROFILE = {
	id = "straight",
	label = "Straight build",
	hands = { ["Straight"] = 1.0, ["Straight Flush"] = 1.1 },
	playBias = 0.0, -- a straight is the plan: play it unless something else scores 40% better
	recipeHand = "Straight",
	drawFirst = false,

	patronBonus = function(def, owned)
		local id = def.id
		if DIRECT[id] then return DIRECT[id] end
		if DEAD[id] then return DEAD[id] end
		if HELPFUL[id] then return HELPFUL[id] end
		local tags = def.tags
		if tags then
			for _, t in ipairs(tags) do
				if t == "straight" then return 0.8 end
			end
			for _, t in ipairs(tags) do
				if t == "pairs" then return -0.7 end
			end
			for _, t in ipairs(tags) do
				if t == "flush" then return -0.35 end
			end
			for _, t in ipairs(tags) do
				if t == "ranks" then return -0.25 end -- a straight runs through every rank, specific-rank Patrons rarely hit
			end
		end
		return 0
	end,

	-- Keep the longest run of consecutive ranks. Allow one gap (an inside draw) when it keeps more cards.
	keepRule = function(hand)
		local byRank, ranks = {}, {}
		for _, card in ipairs(hand) do
			if not byRank[card.rank] then
				byRank[card.rank] = card
				ranks[#ranks + 1] = card.rank
			end
		end
		table.sort(ranks)
		-- an Ace also counts low
		local lows = {}
		for _, r in ipairs(ranks) do lows[#lows + 1] = r end
		if byRank[14] then
			table.insert(lows, 1, 1)
		end
		local function window(list, lowAce)
			-- best 5-wide window of ranks, counting distinct ranks inside it
			local bestCount, bestLo = 0, nil
			for lo = (lowAce and 1 or 2), (lowAce and 10 or 10) do
				local c = 0
				for _, r in ipairs(list) do
					if r >= lo and r <= lo + 4 then c = c + 1 end
				end
				-- prefer higher windows on ties (more chips, Royal Road)
				if c >= bestCount then bestCount, bestLo = c, lo end
			end
			return bestCount, bestLo
		end
		local c1, lo1 = window(ranks, false)
		local c2, lo2 = window(lows, true)
		local count, lo, low = c1, lo1, false
		if c2 > c1 then count, lo, low = c2, lo2, true end
		if count < 3 then return nil end -- no real draw: let the bot's default draw decide
		local keep = {}
		local seen = {}
		for _, card in ipairs(hand) do
			local r = card.rank
			if low and r == 14 then r = 1 end
			if r >= lo and r <= lo + 4 and not seen[r] then
				seen[r] = true
				keep[#keep + 1] = card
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
