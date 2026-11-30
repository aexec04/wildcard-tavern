--[[
	Shared/Engine/FirstHandBoost.lua
	A new player's very first hand should feel strong. On a guided first run only (Engine/GuidedHand), before any hand has been
	played, if the dealt hand holds no pair, one low card is swapped with a card from the draw pile that matches a high card,
	so a Pair is always there to play. It uses no random numbers (the run's seeded rng is untouched) and never runs again: later
	hands, seeded runs, the tutorial and leaderboards are never affected.

	FirstHandBoost.apply(state) -> bool   true when the hand was changed
]]

local M = {}

local function hasPair(hand)
	local seen = {}
	for _, c in ipairs(hand) do
		if seen[c.rank] then return true end
		seen[c.rank] = true
	end
	return false
end

function M.apply(state)
	if type(state) ~= "table" or type(state.hand) ~= "table" or type(state.deck) ~= "table" then return false end
	if (tonumber(state.handsPlayedTotal) or 0) > 0 or state.firstHandBoosted then return false end
	state.firstHandBoosted = true
	local hand = state.hand
	if #hand < 5 or hasPair(hand) then return false end
	-- keep the highest card, find its twin in the deck, and give up the lowest other card for it
	local keep = 1
	for i, c in ipairs(hand) do
		if c.rank > hand[keep].rank then keep = i end
	end
	local twin
	for i, c in ipairs(state.deck) do
		if c.rank == hand[keep].rank then twin = i break end
	end
	if not twin then return false end
	local drop
	for i, c in ipairs(hand) do
		if i ~= keep and (not drop or c.rank < hand[drop].rank) then drop = i end
	end
	hand[drop], state.deck[twin] = state.deck[twin], hand[drop]
	return true
end

return M
