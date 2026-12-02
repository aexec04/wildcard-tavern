--[[
	BossRules.lua
	Pure helpers for the "scoring rule" fields that Boss Rounds (Engine/BossRounds.lua) and Challenge Runs
	(Engine/Challenges.lua) share, so the server (RunState.playHand) and the client's score preview read ONE
	implementation. No Roblox APIs.

	A rule set is a plain table; a Boss Round modifier and a Challenge twist can both be passed. Fields read here:
	  noScoreHandTypes   { [handName] = true }   these hands score 0 (Picky Eater, Pairs Only)
	  minHandName        handName                hands that rank below it in HandEvaluator.HandOrder score 0
	  firstHandMultiplier number                 the first hand played in a round scores x this
	  patronCap          number                  only the first N owned Patrons take part in scoring
	  patronPower        number                  every Patron's Chips and Mult bonus is multiplied by this
	  noScoringTips      true                    Tips from scoring (Patron tips, Gold Stamps, Lucky) are not paid
	  tipsPercent        number (1..100)         percent of Tips paid at round end (flat reward and interest)
	  minCardsPerHand    number                  a hand needs at least this many cards
	  firstCardOut       true                    the first card played each hand scores nothing (Frozen Hand, in Scoring)
	  patronChipsFactor  number                  every Patron's Chips bonus is multiplied by this, rounded down (Quiet Tavern, in Scoring)
	  patronsSitOut      number                  this many seated Patrons, from the last seat, do not score (Short Table)
]]

local Card = require(script.Parent.Card)
local HandEvaluator = require(script.Parent.HandEvaluator)

local BossRules = {}

local function rankIndex(handName)
	for i, name in ipairs(HandEvaluator.HandOrder) do
		if name == handName then
			return i
		end
	end
	return nil
end

-- True when a hand of this type scores 0 under any of the given rule sets.
function BossRules.blocksHand(handName, ...)
	for i = 1, select("#", ...) do
		local rules = select(i, ...)
		if rules then
			if rules.noScoreHandTypes and rules.noScoreHandTypes[handName] then
				return true
			end
			if rules.minHandName then
				local have, need = rankIndex(handName), rankIndex(rules.minHandName)
				if have and need and have < need then
					return true
				end
			end
		end
	end
	return false
end

-- The factor a hand's score is scaled by (only firstHandMultiplier today). `isFirstHand`: no hand played yet this round.
function BossRules.scoreFactor(rules, isFirstHand)
	if rules and rules.firstHandMultiplier and isFirstHand then
		return rules.firstHandMultiplier
	end
	return 1
end

-- The Patrons that take part in scoring: capped to the first N when a rule says so.
function BossRules.scoringPatrons(rules, ownedPatrons)
	local cap = rules and rules.patronCap
	if rules and rules.patronsSitOut then -- Short Table: the last seated Patron sits out
		local left = math.max(0, #ownedPatrons - rules.patronsSitOut)
		cap = cap and math.min(cap, left) or left
	end
	if not cap or #ownedPatrons <= cap then
		return ownedPatrons
	end
	local list = {}
	for i = 1, cap do
		list[i] = ownedPatrons[i]
	end
	return list
end

function BossRules.minCards(rules)
	return rules and rules.minCardsPerHand or nil
end

-- Percent of a Tips payout that is kept (100 when no rule applies).
function BossRules.tipsPercent(...)
	local percent = 100
	for i = 1, select("#", ...) do
		local rules = select(i, ...)
		if rules and rules.tipsPercent then
			percent = math.min(percent, rules.tipsPercent)
		end
	end
	return percent
end

function BossRules.applyPercent(amount, percent)
	if percent >= 100 then
		return amount
	end
	return math.floor(amount * percent / 100)
end

-- The rules that change a hand's Chips and Mult AFTER Scoring.calculate, in one place and one order: the boss's
-- Chips factor, the boss's Mult factor, the first-hand factor (Sleepy Cook), then the Dealer's Bargain percent.
-- RunState.playHand (the real score) and the client's hand preview both call this, so the preview cannot leave a
-- rule out again (it used to skip the Bargain percent and showed a different number than the hand then paid).
--   BossRules.finishScore(chips, mult, rules, isFirstHand, bargainPct, twist) -> chips, mult, score
-- `twist` (optional) = { rules = <Endless night twist rules>, handName = string, isLastHand = bool }: see BossRules.twistFactor.
function BossRules.finishScore(chips, mult, rules, isFirstHand, bargainPct, twist)
	if rules and rules.chipsMultiplier then
		chips = chips * rules.chipsMultiplier
	end
	if rules and rules.multMultiplier then
		mult = mult * rules.multMultiplier
	end
	mult = mult * BossRules.scoreFactor(rules, isFirstHand)
	bargainPct = tonumber(bargainPct) or 0
	if bargainPct ~= 0 then
		mult = mult * math.max(0.1, 1 + bargainPct / 100)
	end
	if twist then
		mult = mult * BossRules.twistFactor(twist.rules, twist.handName, twist.isLastHand)
	end
	return chips, mult, chips * mult
end

-- The Mult factor an Endless night twist puts on one hand (1 when no twist or no field applies). Fields (all optional):
--   handFactors       { [handName] = factor }  Mirror Night: Pair and Two Pair score double
--   otherHandsFactor  number                   every hand type not in handFactors (Mirror Night)
--   lastHandFactor    number                   the last hand of the round (Grand Finale)
--   notLastHandFactor number                   every earlier hand of the round (Grand Finale)
-- The server (RunState.playHand) and the client's preview (HandPreview) both call this, through finishScore.
function BossRules.twistFactor(twistRules, handName, isLastHand)
	if not twistRules then
		return 1
	end
	local factor = 1
	if twistRules.handFactors then
		factor = factor * (twistRules.handFactors[handName] or twistRules.otherHandsFactor or 1)
	end
	if twistRules.lastHandFactor then
		factor = factor * (isLastHand and twistRules.lastHandFactor or twistRules.notLastHandFactor or 1)
	end
	return factor
end

-- Empty Pockets: playing the hand type you have played most this run wipes your Tips before the hand scores. This play
-- counts and a tie for most counts. `handStatsBefore` is the tally from before the play (RunState.runCounters).
function BossRules.wipesTips(rules, handStatsBefore, handName)
	if not (rules and rules.zeroTipsOnMostPlayedHand) then
		return false
	end
	local mine = ((handStatsBefore and handStatsBefore[handName]) or 0) + 1
	for name, count in pairs(handStatsBefore or {}) do
		if name ~= handName and count > mine then
			return false
		end
	end
	return true
end

-- True when the round's rule switches this card off, so it will score nothing ("Hearts score nothing this round").
-- The play screen marks these cards (Client/CardOutMark). A True Wildcard that has not locked in is never marked:
-- its rank and suit are not decided until it is played.
function BossRules.switchesOff(card, rules)
	if not card or not rules or not rules.debuff then
		return false
	end
	if card.isTrueWildcard and not card.wildcardLocked then
		return false
	end
	return Card.isOut(card, rules.debuff)
end

return BossRules
