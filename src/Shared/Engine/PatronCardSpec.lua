--[[
	Shared/Engine/PatronCardSpec.lua
	One look for a Patron's name, rarity word and price wherever the Patron shows: the Draft (ChoicePanel), the Counter shop
	(ShopCards), My Patrons (PatronRow seats) and the pick screens. Surfaces read these numbers instead of keeping their own.
	Pure Lua, tested in EngineTests ("PatronCardSpec").

	PatronCardSpec.NAME        { min, max } text size range of the Patron name (the name shrinks inside the range, never below min)
	PatronCardSpec.RARITY_SIZE size of the rarity word
	PatronCardSpec.PRICE_SIZE  size of the price number
	PatronCardSpec.nameOf(id)  the one registry name of a Patron, or nil
	PatronCardSpec.rarityWord(id) "Common" .. "Mythical" (same word and colours as the Tome), or nil
	PatronCardSpec.priceText(n) whole number text of a Tips price ("1,200"), floored
]]

local Patrons = require(script.Parent.Patrons)
local ChoiceRarity = require(script.Parent.ChoiceRarity)

local M = {}

M.NAME = { min = 15, max = 16 }
M.RARITY_SIZE = 15
M.TAG_SIZE = 15 -- the one small tag line on a card ("Pairs")
M.PRICE_SIZE = 18

function M.nameOf(id)
	local p = Patrons.getById(id)
	return p and p.name or nil
end

function M.rarityWord(id)
	local info = ChoiceRarity.info("patrons", id)
	return info and info.word or nil
end

function M.priceText(n)
	local v = math.floor(tonumber(n) or 0)
	local s = tostring(v)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- Width of a text in GothamBold at a size, estimated (0.6 of the size a letter) for pure tests and as the fallback when TextService fails.
function M.estimateWidth(text, size)
	return #tostring(text or "") * size * 0.6
end

-- Largest size in NAME.max down to NAME.min at which every word fits availW whole and the wrapped lines fit height h (line = size + 2);
-- measure(text, size) -> width is optional (TextService on the client), the estimate is used without it. Returns min when nothing fits.
function M.fitNameSize(text, availW, h, measure)
	measure = measure or M.estimateWidth
	text = tostring(text or "")
	for size = M.NAME.max, M.NAME.min, -1 do
		local wordsFit = true
		local lines, lineW = 1, 0
		local spaceW = measure(" ", size)
		for word in text:gmatch("%S+") do
			local ww = measure(word, size)
			if ww > availW then wordsFit = false break end
			if lineW == 0 then lineW = ww
			elseif lineW + spaceW + ww <= availW then lineW = lineW + spaceW + ww
			else lines = lines + 1; lineW = ww end
		end
		if wordsFit and lines * (size + 2) <= h then return size end
	end
	return M.NAME.min
end

return M
