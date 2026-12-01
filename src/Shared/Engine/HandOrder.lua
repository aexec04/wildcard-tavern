--[[
	Engine/HandOrder.lua
	The on-screen order of the hand and the order a play scores in. Pure, so the tests use the same functions the live hand does.

	HandOrder.SUIT_ORDER                      the suit order of the Suit sort
	HandOrder.sortedIndices(hand, mode)       -> array of hand indices in left to right display order for mode "rank" or "suit"
	                                             (any other mode: hand order). Ties are broken by hand index, so the order is the same every time.
	HandOrder.playOrder(selected, position)   -> the selected hand indices (a set: index -> true) sorted left to right by
	                                             position[index] (the on-screen slot of that card), falling back to the hand index.
	                                             This is the list Play Hand sends: the server scores the cards in exactly this order.
]]

local Deck = require(script.Parent.Deck)

local M = {}

M.SUIT_ORDER = { "Spades", "Hearts", "Clubs", "Diamonds" }

local RANK_INDEX, SUIT_INDEX = {}, {}
for i, rank in ipairs(Deck.RankOrder) do RANK_INDEX[rank] = i end
for i, suit in ipairs(M.SUIT_ORDER) do SUIT_INDEX[suit] = i end

function M.sortedIndices(hand, mode)
	local order = {}
	for i in ipairs(hand) do
		order[#order + 1] = i
	end
	if mode ~= "rank" and mode ~= "suit" then
		return order
	end
	table.sort(order, function(a, b)
		local ca, cb = hand[a], hand[b]
		local ra, rb = RANK_INDEX[ca.rank] or 99, RANK_INDEX[cb.rank] or 99
		local sa, sb = SUIT_INDEX[ca.suit] or 99, SUIT_INDEX[cb.suit] or 99
		if mode == "rank" then
			if ra ~= rb then return ra < rb end
			if sa ~= sb then return sa < sb end
		else
			if sa ~= sb then return sa < sb end
			if ra ~= rb then return ra < rb end
		end
		return a < b
	end)
	return order
end

function M.playOrder(selected, position)
	local out = {}
	for index in pairs(selected) do
		out[#out + 1] = index
	end
	table.sort(out, function(a, b)
		local pa, pb = (position and position[a]) or a, (position and position[b]) or b
		if pa ~= pb then return pa < pb end
		return a < b
	end)
	return out
end

return M
