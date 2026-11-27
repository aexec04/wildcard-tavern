-- FLUSH build: play Flush and Straight Flush, lean on suit Patrons. Contract in README.lua.

local FLUSH_PATRONS = {
	pantry_shelf = 1.2,     -- +3 Mult per Flush played
	grand_larder = 1.6,     -- x0.25 more per Flush Level
	flush_fan = 1.5,        -- +12 Mult, +24 per Level on a Flush
	all_matching = 1.3,     -- +18 mult if the hand contains a Flush
	full_palette = 1.5,     -- x1.5 mult on Flush / Straight Flush
	full_suit_feast = 1.0,  -- x1.5 if 4+ scoring cards share a suit
	color_matcher = 0.4,    -- +20 chips when all scoring cards are one colour (always true for a Flush)
	sand_merchant = 0.15,   -- 1 Tip per Flush
}
local SUIT_PATRONS = {      -- +3 mult per card of one suit, only pays for that suit
	suit_yourself = true, sparkling_service = true, rowdy_bunch = true, sharp_dressed = true,
}
local OFF_HAND_TAGS = { pairs = true, straight = true }

local function has(owned, id)
	for _, p in ipairs(owned or {}) do if p.id == id then return true end end
	return false
end

local function suitCount(owned)
	local n = 0
	for _, p in ipairs(owned or {}) do if SUIT_PATRONS[p.id] then n = n + 1 end end
	return n
end

local function hasTag(def, tag)
	for _, t in ipairs(def.tags or {}) do if t == tag then return true end end
	return false
end

local PROFILE = {
	id = "flush",
	label = "Flush build",
	hands = { ["Flush"] = 1.0, ["Straight Flush"] = 1.1 },
	playBias = 0.0,
	recipeHand = "Flush",
	drawFirst = false,

	patronBonus = function(def, owned)
		local id = def.id
		if FLUSH_PATRONS[id] then return FLUSH_PATRONS[id] end
		if SUIT_PATRONS[id] then
			-- one suit Patron is fine; a second one of another suit only fires on half the flushes
			return suitCount(owned) == 0 and 0.45 or 0.1
		end
		if id == "suit_sampler" then return -0.6 end       -- pays per different suit, a Flush has one
		if id == "warm_hearth" then return 0.05 end         -- held Hearts, unreliable
		if id == "marsh_gardener" then return 0.05 end      -- only Clubs/Spades flushes
		-- Patrons that only pay for other hands
		if hasTag(def, "flush") then return 0.2 end
		if id == "straight_shooter" or id == "steady_hand" or id == "stair_climber"
			or id == "long_road" or id == "ladder_builder" or id == "royal_road" then
			return -0.7
		end
		for tag in pairs(OFF_HAND_TAGS) do
			if hasTag(def, tag) then return -0.6 end
		end
		if hasTag(def, "ranks") then return -0.35 end
		return 0
	end,

	keepRule = function(hand)
		local bySuit, rankSum = {}, {}
		for _, c in ipairs(hand) do
			bySuit[c.suit] = (bySuit[c.suit] or 0) + 1
			rankSum[c.suit] = (rankSum[c.suit] or 0) + c.rank
		end
		local best, bestN, bestR = nil, -1, -1
		for suit, n in pairs(bySuit) do
			if n > bestN or (n == bestN and rankSum[suit] > bestR) then best, bestN, bestR = suit, n, rankSum[suit] end
		end
		local keep = {}
		for _, c in ipairs(hand) do
			if c.suit == best then keep[#keep + 1] = c end
		end
		table.sort(keep, function(a, b) return a.rank > b.rank end)
		while #keep > 5 do keep[#keep] = nil end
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
