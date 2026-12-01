--[[
	Onboarding.lua
	Pure rules for helping new players. A player who never discards dies on
	Night 1 far more often than one who does, so the game teaches discarding
	early (Client/TutorialWalkthrough.lua), hints once after a wasted High
	Card, and gives brand-new profiles a little slack on Night 1.
]]

local Onboarding = {}

-- A profile gets the extra Night 1 discard for this many runs.
Onboarding.NEW_PLAYER_RUNS = 3
Onboarding.NEW_PLAYER_BONUS_DISCARDS = 1

Onboarding.HIGH_CARD_HINT = "Tip: High Card barely scores. Discard weak cards first, it costs a Discard, not a Hand."

-- Extra discards per round on Night 1. Always 0 on a seeded run (Daily,
-- Weekly, Seed Code), so those stay identical for every player.
function Onboarding.bonusDiscards(runsStarted, isSeeded)
	if isSeeded or type(runsStarted) ~= "number" then
		return 0
	end
	if runsStarted < Onboarding.NEW_PLAYER_RUNS then
		return Onboarding.NEW_PLAYER_BONUS_DISCARDS
	end
	return 0
end

-- Fires once per profile, on the first High Card played with a Discard to
-- spare. Waits until the tutorial is over so it can't talk over it.
-- No longer waits for the Tutorial tile (optional now, a player who never opens it would never be told).
-- guidedActive: the first run's own guided lines are still up, so wait for a later High Card.
function Onboarding.shouldShowHighCardHint(handName, discardsRemaining, profile, guidedActive)
	if not profile or profile.hasSeenHighCardHint or guidedActive == true then
		return false
	end
	return handName == "High Card" and discardsRemaining >= 1
end

-- FIRST DRAFT POOL. The first Patron draft of runs 1 to NEW_PLAYER_RUNS offers only these: flat, easy to read, and they pay on
-- almost every hand (Pair, suit count, face cards, Discards left). Measured with tools/run_sim.lua --bot naive and decent
-- (claude/FIRST-5-MIN.md). Scaling, economy and rare-hand Patrons wait for later runs.
Onboarding.SIMPLE_START_PATRONS = {
	"the_regular", "regulars_round", "triple_scoop", "spare_shuffle", "even_keel",
	"suit_yourself", "sparkling_service", "rowdy_bunch", "sharp_dressed", "vip_table",
}

-- runsStarted counts the run being started (the first run is 1).
function Onboarding.useSimpleDraft(runsStarted, isSeeded)
	return not isSeeded and type(runsStarted) == "number" and runsStarted <= Onboarding.NEW_PLAYER_RUNS
end

function Onboarding.isSimpleStart(id)
	for _, v in ipairs(Onboarding.SIMPLE_START_PATRONS) do
		if v == id then return true end
	end
	return false
end

return Onboarding
