--[[
	Shared/Engine/CardWords.lua
	Plain one line explanations of every card finish, read from the Card tables so the numbers never drift from the rules.
	Pure Lua, no Roblox APIs. Used by the hand card tooltip and the Rulebook page "Card Words" (Client/HowToPlay).

	CardWords.line(kind, id)   "Lively Mark: x1.2 Mult when this card scores. Bought at the Counter for the rest of the run."
	CardWords.tooltip(card)    every finish on one card, one line each, then the corner legend; "" for a plain card
	CardWords.legend()         where each kind of finish sits on a card face
	CardWords.rulebook()       the full list for the Rulebook page, grouped by kind
]]

local Card = require(script.Parent.Card)

local CardWords = {}

CardWords.KINDS = {
	garnish = { word = "Garnish", table = "Garnishes", corner = "top right", order = { "sweet", "zesty", "houseBlend", "brittle", "iron", "houseToken", "golden", "lucky" } },
	special = { word = "Special", table = "Specials", corner = "bottom left", order = { "silver", "gold", "rainbow", "reserved" } },
	stamp = { word = "Stamp", table = "Stamps", corner = "bottom right", order = { "gold", "encore", "blue", "purple" } },
	mark = { word = "Mark", table = "Marks", corner = nil, order = { "gilded", "lucky", "lively" } },
}

CardWords.KIND_ORDER = { "garnish", "special", "stamp", "mark" }

function CardWords.line(kind, id)
	local k = CardWords.KINDS[kind]
	local def = k and id and Card[k.table][id]
	if not def then return nil end
	local name = def.name
	if kind == "mark" then
		return name .. " Mark: " .. def.description .. " Bought at the Counter, it stays on the card for the whole run."
	end
	return name .. ": " .. def.description
end

function CardWords.legend()
	return "Corner seals: Garnish sits top right, Special bottom left, Stamp bottom right. A Mark shows in the Deck view."
end

function CardWords.tooltip(card)
	if type(card) ~= "table" then return "" end
	local lines = {}
	for _, kind in ipairs(CardWords.KIND_ORDER) do
		local id = card[kind]
		local text = id and CardWords.line(kind, id)
		if text then lines[#lines + 1] = text end
	end
	if #lines == 0 then return "" end
	lines[#lines + 1] = CardWords.legend()
	return table.concat(lines, "\n")
end

function CardWords.rulebook()
	local out = { CardWords.legend(), "" }
	for _, kind in ipairs(CardWords.KIND_ORDER) do
		local k = CardWords.KINDS[kind]
		out[#out + 1] = k.word .. "s" .. (k.corner and (" (" .. k.corner .. ")") or "")
		for _, id in ipairs(k.order) do
			local text = CardWords.line(kind, id)
			if text then out[#out + 1] = text end
		end
		out[#out + 1] = ""
	end
	return table.concat(out, "\n")
end

return CardWords
