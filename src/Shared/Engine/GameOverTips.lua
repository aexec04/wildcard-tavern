--[[
	Engine/GameOverTips.lua
	One-line hint for the Run Over screen after an early loss (Night 1). Pure, kid-safe, one line, no dashes.
	  GameOverTips.pick(night, seed) -> a generic tip on Night 1, else nil
	  GameOverTips.forRun(facts, night, seed) -> the tip that fits what happened in the run
	facts = { patrons = n, handsPlayed = n, discardsUsed = n, bestHandName = "Pair", handsByName = { ["High Card"] = n, ... } }
	Order: mostly lone cards (keep pairs), few Patrons, unused Discards, small hands, then a generic tip.
]]

local GameOverTips = {}

GameOverTips.TIPS = {
	"Discards refresh each round, so use them early.",
	"Pairs and Flushes score better when your Patrons match the hand.",
	"Visit The Counter after each round: a Patron early snowballs.",
	"Aim for five cards: a bigger hand scores far more than a small one.",
	"Check the Boss rule before you play a round.",
	"Save a Discard only when your hand is already strong.",
}

GameOverTips.KEEP_PAIRS = "Try keeping pairs: two matching cards score far more than one."
GameOverTips.FEW_PATRONS = "Hire more Patrons at The Counter: each one adds Chips or Mult."
GameOverTips.UNUSED_DISCARDS = "You kept your Discards. Use them to dig for a better hand."
GameOverTips.LOW_MULT = "Your hands stayed small. Try Flushes, Straights or five cards for more Mult."
local LOW_HANDS = { ["High Card"] = true, ["Pair"] = true, ["Two Pair"] = true }

-- Tips show only after a Night 1 loss. seed picks the line (any number); nil seed gives the first.
function GameOverTips.pick(night, seed)
	if night ~= 1 then
		return nil
	end
	local n = #GameOverTips.TIPS
	return GameOverTips.TIPS[(math.floor(tonumber(seed) or 0) % n) + 1]
end

function GameOverTips.forRun(facts, night, seed)
	facts = type(facts) == "table" and facts or {}
	local played = math.floor(tonumber(facts.handsPlayed) or 0)
	local byName = type(facts.handsByName) == "table" and facts.handsByName or nil
	if facts.bestHandName == "High Card" or (byName and played >= 2 and (tonumber(byName["High Card"]) or 0) * 2 >= played) then
		return GameOverTips.KEEP_PAIRS -- the best hand was a lone card, or half the hands were
	end
	if facts.patrons ~= nil and (tonumber(facts.patrons) or 0) < 2 then
		return GameOverTips.FEW_PATRONS
	end
	if played >= 2 and facts.discardsUsed ~= nil and (tonumber(facts.discardsUsed) or 0) == 0 then
		return GameOverTips.UNUSED_DISCARDS
	end
	if facts.bestHandName and LOW_HANDS[facts.bestHandName] then
		return GameOverTips.LOW_MULT
	end
	return GameOverTips.pick(night, seed)
end

return GameOverTips
