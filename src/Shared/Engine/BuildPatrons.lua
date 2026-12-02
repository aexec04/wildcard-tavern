--[[
	Engine/BuildPatrons.lua
	The build scalers: one early payoff, one mid run scaler and one late x Mult Patron per build, each growing from that build's own
	resource (Pairs played, hand Level, Discards used, Tips held ...), every one with a running counter (`live`).
	BuildPatrons.make(longestRun) -> array of Patron definitions (Patrons.lua appends them to the roster)
	BuildPatrons.addLive(definitions) -> gives the older scaling Patrons the same `live(context)` counter
]]

local Card = require(script.Parent.Card)

local BuildPatrons = {}
local longestRun -- Patrons.lua's run finder, handed over by make()

-- ===== Build scalers: each build grows from its own resource, with a running counter =====
-- Every Patron below pays from one tally the player can see: `live(context)` returns the figure it pays right now ("x1.56 Mult")
-- and the tally behind it ("7 Pairs played"); the Patron Row card shows the first and the tooltip shows both.
-- Hand tallies read context.handStatsBefore, Levels read context.handLevels, Tips read context.tips, so the preview and the
-- real score agree (definitions are shared between runs: never store a count here).
local function tally(context, ...)
	local stats = (context and context.handStatsBefore) or {}
	local total = 0
	for _, name in ipairs({ ... }) do total = total + (stats[name] or 0) end
	return total
end

local function levelOf(context, name)
	return (context and context.handLevels and context.handLevels[name]) or 0
end

local function hasSuitFour(handResult, context)
	local cards = (context and context.allPlayedCards) or handResult.scoringCards
	for _, suit in ipairs(Card.Suits) do
		local n = 0
		for _, card in ipairs(cards) do
			if Card.hasSuit(card, suit) then n = n + 1 end
		end
		if n >= 4 then return true end
	end
	return false
end

local function hasRun4(handResult, context)
	return longestRun((context and context.allPlayedCards) or handResult.scoringCards) >= 4
end

local function isTrips(handResult)
	local n = handResult.name
	return n == "Three of a Kind" or n == "Full House" or n == "Four of a Kind"
end

-- spec: when(handResult, context) -> bool, count(context) -> n, kind "mult" | "x", per, cap, unit (what the tally counts)
local function scalerPatron(spec)
	local function amount(context)
		local n = spec.count(context)
		if spec.kind == "x" then
			return math.min(spec.cap, 1 + (spec.base or 0) + spec.per * n), n
		end
		return math.min(spec.cap, math.floor(spec.per * n)), n
	end
	local patron = {
		id = spec.id, name = spec.name, icon = spec.icon, price = spec.price, rarity = spec.rarity,
		description = spec.description, flavorText = spec.flavorText, minNight = spec.minNight,
		effect = function(handResult, context)
			if not spec.when(handResult, context) then return nil end
			local value = amount(context)
			if spec.kind == "x" then
				if value > 1 then return { multMultiplier = value } end
			elseif value > 0 then
				return { mult = value }
			end
			return nil
		end,
		live = function(context)
			local value, n = amount(context)
			local figure = spec.kind == "x" and string.format("x%.2f Mult", value) or string.format("+%d Mult", value)
			return figure, string.format("%d %s", n, spec.unit)
		end,
	}
	return patron
end

local buildPatrons = {
	scalerPatron({
		id = "matchmaker", name = "Matchmaker", icon = "💍", price = 8, rarity = "uncommon", minNight = 3,
		description = "On a Pair: starts x1.2, x0.05 more per Pair played (max x2).",
		flavorText = "Has introduced half the room to the other half.",
		kind = "x", base = 0.2, per = 0.05, cap = 2, unit = "Pairs played",
		when = function(h) return h.name == "Pair" end,
		count = function(c) return tally(c, "Pair") end,
	}),
	scalerPatron({
		id = "twin_tally", name = "Twin Tally", icon = "🧵", price = 6, rarity = "common",
		description = "+1 Mult per Two Pair played (max +20), on a Two Pair.",
		flavorText = "Keeps score of every matched set on a napkin.",
		kind = "mult", per = 1, cap = 20, unit = "Two Pairs played",
		when = function(h) return h.name == "Two Pair" end,
		count = function(c) return tally(c, "Two Pair") end,
	}),
	scalerPatron({
		id = "double_feature", name = "Double Feature", icon = "🎞️", price = 8, rarity = "uncommon", minNight = 3,
		description = "Two Pair: starts x1.3, x0.08 more per Two Pair (max x2).",
		flavorText = "Two shows a night and both sell out.",
		kind = "x", base = 0.3, per = 0.08, cap = 2, unit = "Two Pairs played",
		when = function(h) return h.name == "Two Pair" end,
		count = function(c) return tally(c, "Two Pair") end,
	}),
	scalerPatron({
		id = "trio_tally", name = "Trio Tally", icon = "🎷", price = 6, rarity = "common",
		description = "+2 Mult per Trips or Two Pair played (max +30), on both.",
		flavorText = "Never plays alone, never plays in pairs.",
		kind = "mult", per = 2, cap = 30, unit = "Trips and Two Pairs played",
		when = function(h) return isTrips(h) or h.name == "Two Pair" end,
		count = function(c) return tally(c, "Three of a Kind", "Full House", "Four of a Kind", "Two Pair") end,
	}),
	scalerPatron({
		id = "triple_crown", name = "Triple Crown", icon = "🏆", price = 8, rarity = "uncommon", minNight = 3,
		description = "Trips or Two Pair: x1.3, x0.5 more per Trips Level (max x4).",
		flavorText = "Wears three hats and a crown.",
		kind = "x", base = 0.3, per = 0.5, cap = 4, unit = "Trips Levels",
		when = function(h) return isTrips(h) or h.name == "Two Pair" end,
		count = function(c) return levelOf(c, "Three of a Kind") end,
	}),
	scalerPatron({
		id = "express_line", name = "Express Line", icon = "🚂", price = 8, rarity = "uncommon", minNight = 3,
		description = "4 run: starts x1.3, x0.5 more per Straight Level (max x4).",
		flavorText = "No stops between here and the last table.",
		kind = "x", base = 0.3, per = 0.5, cap = 4, unit = "Straight Levels",
		when = function(h, c) return hasRun4(h, c) end,
		count = function(c) return levelOf(c, "Straight") end,
	}),
	scalerPatron({
		id = "pantry_shelf", name = "Pantry Shelf", icon = "🥫", price = 6, rarity = "common",
		description = "+3 Mult per Flush played (max +30), if 4 share a suit.",
		flavorText = "Every jar gets a little better the longer it waits.",
		kind = "mult", per = 3, cap = 30, unit = "Flushes played",
		when = function(h, c) return hasSuitFour(h, c) end,
		count = function(c) return tally(c, "Flush", "Straight Flush") end,
	}),
	scalerPatron({
		id = "grand_larder", name = "Grand Larder", icon = "🧀", price = 8, rarity = "uncommon", minNight = 3,
		description = "4 of a suit: x1.5, x0.5 more per Flush Level (max x4).",
		flavorText = "Opened only for a full table of one color.",
		kind = "x", base = 0.5, per = 0.5, cap = 4, unit = "Flush Levels",
		when = function(h, c) return hasSuitFour(h, c) end,
		count = function(c) return levelOf(c, "Flush") end,
	}),
	scalerPatron({
		id = "second_course", name = "Second Course", icon = "🥘", price = 6, rarity = "common",
		description = "+2 Mult per Full House or Two Pair played (max +30).",
		flavorText = "Two pairs at the table and a third pot on the stove.",
		kind = "mult", per = 2, cap = 30, unit = "Full Houses and Two Pairs played",
		when = function(h) return h.name == "Full House" or h.name == "Two Pair" end,
		count = function(c) return tally(c, "Full House", "Two Pair") end,
	}),
	scalerPatron({
		id = "banquet_hall", name = "Banquet Hall", icon = "🎪", price = 8, rarity = "uncommon", minNight = 3,
		description = "x0.5 more Mult per Full House Level (max x4), Two Pair too.",
		flavorText = "Room for every cousin, plus the cousins' cousins.",
		kind = "x", per = 0.5, cap = 4, unit = "Full House Levels",
		when = function(h) return h.name == "Full House" or h.name == "Two Pair" end,
		count = function(c) return levelOf(c, "Full House") end,
	}),
	scalerPatron({
		id = "solo_act", name = "Solo Act", icon = "🎤", price = 8, rarity = "uncommon", minNight = 3,
		description = "On a High Card: x0.05 more Mult per one played (max x2.5).",
		flavorText = "Needs no partner and no applause.",
		kind = "x", per = 0.05, cap = 2.5, unit = "High Cards played",
		when = function(h) return h.name == "High Card" end,
		count = function(c) return tally(c, "High Card") end,
	}),
	scalerPatron({
		id = "gold_standard", name = "Gold Standard", icon = "🧮", price = 8, rarity = "uncommon", minNight = 3,
		description = "x0.04 more Mult per Tip held (max x2), on every hand.",
		flavorText = "Backs every bill with a coin in the jar.",
		kind = "x", per = 0.04, cap = 2, unit = "Tips held",
		when = function() return true end,
		count = function(c) return (c and c.tips) or 0 end,
	}),
}


function BuildPatrons.make(runFinder)
	longestRun = runFinder
	return buildPatrons
end


-- Running counters for older scaling Patrons (same `live(context)` contract as scalerPatron: figure now, tally behind it).
local LIVE = {
	pair_bonds = function(c)
		local n = tally(c, "Pair", "Two Pair")
		return string.format("+%d Mult", math.min(20, n)), n .. " Pairs and Two Pairs played"
	end,
	idle_hands = function(c)
		local n = (c and c.discardsUsedTotal) or 0
		return string.format("+%d Mult", math.min(40, 2 * n)), n .. " Discards used"
	end,
	trail_boss = function(c)
		local n = (c and c.discardsUsedTotal) or 0
		return string.format("+%d Mult", math.min(40, 2 * n)), n .. " Discards used"
	end,
	cobweb_shelf = function(c)
		local n = (c and c.discardsUsedTotal) or 0
		return string.format("+%d Mult", math.min(15, math.floor(n / 3))), n .. " Discards used"
	end,
	penny_pincher = function(c)
		local n = (c and c.tips) or 0
		return string.format("+%d Mult", math.floor(n / 2)), n .. " Tips held"
	end,
	tab_regulars = function(c)
		local n = (c and c.tips) or 0
		return string.format("+%d Chips", 2 * n), n .. " Tips held"
	end,
	regulars_chair = function(c)
		local n = (c and c.handsPlayedTotal) or 0
		return string.format("+%d Mult", math.min(15, math.floor(n / 6))), n .. " hands played"
	end,
	full_house_crowd = function(c)
		local n = math.max(0, #((c and c.ownedPatrons) or {}) - 1)
		return string.format("x%.2f Mult", 1.13 ^ n), n .. " other Patrons"
	end,
}

function BuildPatrons.addLive(definitions)
	for id, fn in pairs(LIVE) do
		for _, patron in ipairs(definitions) do
			if patron.id == id then patron.live = fn end
		end
	end
end

return BuildPatrons
