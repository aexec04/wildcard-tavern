--[[
	EndlessRules.lua
	Crowd Rules: the escalation after the Night 8 win. Every EVERY Nights beyond the Night cap one more rule joins
	for the rest of the run, in the fixed order of EndlessRules.Rules (so the order is the same every run and
	needs no rng). Each rule is plain numbers that RunState reads (see RunState.startRound and friends):

		handSizeDelta        cards dealt per round
		discardsDelta        discards per round
		handsDelta           hands per round (never below 1)
		bossExtraDiscards    discards in Boss Rounds only
		bossTargetPct        percent added to Boss Round targets
		patronPricePct       percent added to Patron prices
		rerollExtra          added to the shop reroll price
		interestCapDelta     added to the round-win interest cap (never below 0)
		tipsDelta            added to the Tips paid per round won (never below 1)
		recipeSlotDelta      added to the recipe box size

	Only normal runs use them (RunState option `endlessRules`); Daily, Weekly, Seed, Boss Rush and the tutorial
	never do. Targets keep growing with the Night but are clamped at TARGET_CAP so no number can overflow.
	Pure Lua, no Roblox APIs.
]]

local Stakes = require(script.Parent.Stakes)

local EndlessRules = {}

EndlessRules.EVERY = 3
EndlessRules.TARGET_CAP = 9e15 -- below 2^53, so a target is always an exact whole number

EndlessRules.Rules = {
	{ id = "rowdy_bosses", name = "Rowdy Bosses", icon = "🥁", text = "Boss targets are 10% higher.", rule = { bossTargetPct = 10 } },
	{ id = "pricey_patrons", name = "Pricey Patrons", icon = "🏷️", text = "Patrons cost 10% more.", rule = { patronPricePct = 10 } },
	{ id = "costly_rerolls", name = "Costly Rerolls", icon = "🔄", text = "Shop rerolls cost 1 more.", rule = { rerollExtra = 1 } },
	{ id = "thin_interest", name = "Thin Interest", icon = "🪙", text = "Interest on held Tips is capped 3 lower.", rule = { interestCapDelta = -3 } },
	{ id = "second_sting", name = "Second Sting", icon = "🦂", text = "Boss Rounds give 1 fewer Discard.", rule = { bossExtraDiscards = -1 } },
	{ id = "tight_seats", name = "Tight Seats", icon = "💺", text = "Draw 1 fewer card each round.", rule = { handSizeDelta = -1 } },
	{ id = "lean_tips", name = "Lean Tips", icon = "🥣", text = "Rounds pay 1 less Tip.", rule = { tipsDelta = -1 } },
	{ id = "packed_shelf", name = "Packed Shelf", icon = "🗄️", text = "The recipe box holds 1 less.", rule = { recipeSlotDelta = -1 } },
	{ id = "short_rations", name = "Short Rations", icon = "🍞", text = "1 fewer Discard each round.", rule = { discardsDelta = -1 } },
	{ id = "short_shift", name = "Short Shift", icon = "⏳", text = "1 fewer Hand each round.", rule = { handsDelta = -1 } },
}

--[[
	NIGHT TWISTS: on top of the Crowd Rules above (which pile up), every TWIST_NIGHTS Nights after the Night cap the Night
	changes how you play for that window only. Window w = floor((night - nightCap - 1) / TWIST_NIGHTS): Nights 9 and 10 are
	window 0, 11 and 12 window 1, and so on. A window uses Twists[(w + start) % #Twists + 1], so with #Twists >= 5 no twist
	comes back inside 4 windows (8 Nights). `start` is drawn once per run (RunState, at the first twist Night), so two runs
	meet the twists in a different order. Twist rules (read through BossRules and RunState, so the preview agrees):
		debuff               "Only:<Suit>"  cards of any other suit score nothing (Single Suit Night)
		handsDelta           added to hands per round
		tipsCostAtNightStart Tips paid when the Night opens (never below 0 Tips)
		targetRisePerHandPct percent of the round target added after every hand played this round (Rising Stakes)
		handFactors, otherHandsFactor, lastHandFactor, notLastHandFactor   Mult factors, see BossRules.twistFactor
]]
EndlessRules.TWIST_NIGHTS = 2

EndlessRules.Twists = {
	{ id = "single_suit", name = "Single Suit Night", icon = "\u{2660}\u{FE0F}", text = "Only %s score.", suitText = true },
	{ id = "debt_night", name = "Borrowed Time", icon = "\u{231B}", text = "Pay 10 Tips when the Night opens, but get 1 extra Hand each round.", rules = { handsDelta = 1, tipsCostAtNightStart = 10 } },
	{ id = "rising_stakes", name = "Rising Stakes", icon = "\u{1F4C8}", text = "Each Hand you play raises the round target by 5 percent.", rules = { targetRisePerHandPct = 5 } },
	{ id = "mirror_night", name = "Mirror Night", icon = "\u{1FA9E}", text = "Pairs and Two Pairs score twice, every other hand scores 20 percent less.", rules = { handFactors = { ["Pair"] = 2, ["Two Pair"] = 2 }, otherHandsFactor = 0.8 } },
	{ id = "grand_finale", name = "Grand Finale", icon = "\u{1F386}", text = "The last Hand of a round scores double, the earlier Hands score 25 percent less.", rules = { lastHandFactor = 2, notLastHandFactor = 0.75 } },
}

-- Endless pressure: past Night PRESSURE_FROM every Night's targets grow by an extra factor that itself grows each Night,
-- (1 + STEP * 1) * (1 + STEP * 2) * ..., so a build that keeps up with the plain curve is caught around Night 12 to 18.
-- It never touches Nights 1 to PRESSURE_FROM (their curve is RunState's NIGHT_STEP table).
EndlessRules.PRESSURE_FROM = 12
EndlessRules.PRESSURE_STEP = 0.04

-- Round win Tips that keep pace with the shop: +1 Tip every PAY_EVERY Endless Nights, from the first Endless Night.
EndlessRules.PAY_EVERY = 4
EndlessRules.PAY_MAX = 4

local FIELDS = {
	"handSizeDelta", "discardsDelta", "handsDelta", "bossExtraDiscards", "bossTargetPct",
	"patronPricePct", "rerollExtra", "interestCapDelta", "tipsDelta", "recipeSlotDelta",
}

-- How many rules are active on `night` (0 until Night cap + EVERY).
function EndlessRules.countFor(night, nightCap)
	if type(night) ~= "number" or night ~= night or night <= nightCap then
		return 0
	end
	return math.min(#EndlessRules.Rules, math.floor((night - nightCap) / EndlessRules.EVERY))
end

-- The active rules, in the order they joined.
function EndlessRules.activeFor(night, nightCap)
	local list = {}
	for i = 1, EndlessRules.countFor(night, nightCap) do
		list[i] = EndlessRules.Rules[i]
	end
	return list
end

-- The rule that joins exactly on this Night, or nil.
function EndlessRules.newAt(night, nightCap)
	if type(night) ~= "number" or night <= nightCap then
		return nil
	end
	local since = night - nightCap
	if since % EndlessRules.EVERY ~= 0 then
		return nil
	end
	return EndlessRules.Rules[since / EndlessRules.EVERY]
end

-- All active numbers summed: { field = total } with every field present.
function EndlessRules.combined(list)
	local sum = {}
	for _, field in ipairs(FIELDS) do
		sum[field] = 0
	end
	for _, entry in ipairs(list or {}) do
		for field, value in pairs(entry.rule) do
			sum[field] = (sum[field] or 0) + value
		end
	end
	return sum
end

-- Index (0 based) of the twist window `night` is in, or nil on a Night with no twist (not past the cap yet).
function EndlessRules.twistWindow(night, nightCap)
	if type(night) ~= "number" or night ~= night or night <= nightCap then
		return nil
	end
	return math.floor((night - nightCap - 1) / EndlessRules.TWIST_NIGHTS)
end

-- The twist of this Night as a fresh plain table { id, name, icon, text, rules, window, opens } or nil. `start` (0 to #Twists - 1)
-- shifts the order (one draw per run); `opens` is true on the first Night of the window. Suit for Single Suit Night
-- follows the window, so it changes between runs through `start` too.
function EndlessRules.twistFor(night, nightCap, start)
	local window = EndlessRules.twistWindow(night, nightCap)
	if not window then
		return nil
	end
	local count = #EndlessRules.Twists
	local def = EndlessRules.Twists[(window + math.floor(tonumber(start) or 0)) % count + 1]
	local twist = { id = def.id, name = def.name, icon = def.icon, window = window, text = def.text }
	twist.opens = (night - nightCap - 1) % EndlessRules.TWIST_NIGHTS == 0
	if def.suitText then
		local Card = require(script.Parent.Card)
		local suit = Card.Suits[(window + math.floor(tonumber(start) or 0)) % #Card.Suits + 1]
		twist.suit = suit
		twist.text = string.format(def.text, suit)
		twist.rules = { debuff = "Only:" .. suit }
	else
		twist.rules = {}
		for key, value in pairs(def.rules) do
			twist.rules[key] = value
		end
	end
	return twist
end

-- Extra target factor for Endless Nights past PRESSURE_FROM (1 up to and including it).
function EndlessRules.pressure(night)
	if type(night) ~= "number" or night ~= night or night <= EndlessRules.PRESSURE_FROM then
		return 1
	end
	local factor = 1
	for k = 1, math.min(night - EndlessRules.PRESSURE_FROM, 60) do
		factor = factor * (1 + EndlessRules.PRESSURE_STEP * k)
	end
	return factor
end

-- Tips added to every round win in Endless Nights (0 up to the cap).
function EndlessRules.payBonus(night, nightCap)
	if type(night) ~= "number" or night ~= night or night <= nightCap then
		return 0
	end
	return math.min(EndlessRules.PAY_MAX, 1 + math.floor((night - nightCap - 1) / EndlessRules.PAY_EVERY))
end

function EndlessRules.clampTarget(target)
	if target ~= target then
		return EndlessRules.TARGET_CAP
	end
	return math.min(EndlessRules.TARGET_CAP, target)
end

-- Run Summary personal best card: one line per stake with a recorded Endless Night, the current stake first.
-- `bests` = profile.endlessBestByStake ({ ["3"] = 14 }). Returns a list of strings (empty when none).
function EndlessRules.bestLines(bests, currentStake)
	local lines = {}
	if type(bests) ~= "table" then
		return lines
	end
	local function line(stake)
		local night = bests[tostring(stake)]
		if night then
			lines[#lines + 1] = string.format("%s: Night %d", Stakes.get(stake).name, math.floor(night))
		end
	end
	if currentStake then
		line(currentStake)
	end
	for stake = Stakes.MIN, Stakes.MAX do
		if stake ~= currentStake then
			line(stake)
		end
	end
	return lines
end

return EndlessRules
