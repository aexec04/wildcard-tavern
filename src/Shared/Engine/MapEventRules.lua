--[[
	MapEventRules.lua
	What the Shrine button and the Market window show, as plain data (Client/MapEventPanel draws it). Pure Lua.
	The server stays the only judge (Engine/MapEvents); this only decides the wording, the button state and which
	deck cards the Market can offer. Kid safe, one plain line of explanation per event, no em dashes.
]]

local Card = require(script.Parent.Card)

local MapEventRules = {}

MapEventRules.MIN_TEXT = 15
MapEventRules.MIN_TARGET = 44

-- Shrine button on the boon pick: nil when no shrine here, else { label, note, enabled }.
function MapEventRules.shrineButton(view, tips)
	if type(view) ~= "table" then return nil end
	local cost = view.cost or 3
	local note = "The shrine can show a new set of boons. It helps once each Night."
	if view.used then
		return { label = "Shrine used this Night", note = note, enabled = false }
	end
	if (tips or 0) < cost then
		return { label = string.format("Shrine: new boons (%d Tips)", cost), note = string.format("Need %d Tips for the shrine.", cost), enabled = false }
	end
	return { label = string.format("Shrine: new boons (%d Tips)", cost), note = note, enabled = true }
end

-- Distinct unmarked deck cards (rank and suit, with a count), suit order then rank order. Hidden cards are skipped.
function MapEventRules.marketCards(deckView)
	local seen, list = {}, {}
	for _, e in ipairs(type(deckView) == "table" and deckView or {}) do
		if not e.hidden and not e.mark and type(e.rank) == "number" and type(e.suit) == "string" then
			local key = e.suit .. e.rank
			if seen[key] then
				seen[key].count = seen[key].count + 1
			else
				seen[key] = { rank = e.rank, suit = e.suit, count = 1 }
				list[#list + 1] = seen[key]
			end
		end
	end
	local order = {}
	for i, s in ipairs(Card.Suits) do order[s] = i end
	table.sort(list, function(a, b)
		local sa, sb = order[a.suit] or 9, order[b.suit] or 9
		if sa ~= sb then return sa < sb end
		return a.rank < b.rank
	end)
	return list
end

-- The Market window: { title, line, canAfford, marks, note }. nil when the market is closed.
function MapEventRules.marketWindow(view, tips)
	if type(view) ~= "table" then return nil end
	local price = view.price or 4
	local ok = (tips or 0) >= price
	return {
		title = "Night Market",
		line = string.format("Pay %d Tips to put a mark on one card in your deck. Pick a mark, then a card.", price),
		canAfford = ok,
		marks = view.marks or {},
		note = ok and string.format("You have %d Tips", math.floor(tips or 0)) or string.format("Need %d Tips. You have %d.", price, math.floor(tips or 0)),
	}
end

return MapEventRules
