--[[
	Shared/Engine/HaggleLabels.lua
	The words and the box sizes of the Counter's Haggle chooser and timing bar. Pure (tested), so the item is always named:
	  * every chooser entry says what KIND of thing it is (Patron or Pack), its full name and its price, so a plate that only
	    read "Jumbo" or "Flush" is gone;
	  * one line says why a House Pass is not in the list (its price is fixed);
	  * one line says what the visit's haggle did and, when a price rose, whether the bar ran out of time or the needle
	    stopped outside the green zone (a quick player who missed was told "Too slow" before);
	  * chooserLayout wraps the entries into rows that fit the window, each at least 44 px tall.
	No dashes in any line.
]]

local HaggleLabels = {}

HaggleLabels.KIND_WORD = { patron = "Patron", pack = "Pack" }
HaggleLabels.BTN_W, HaggleLabels.BTN_H, HaggleLabels.GAP = 140, 80, 8

function HaggleLabels.kindWord(kind)
	return HaggleLabels.KIND_WORD[kind] or "Item"
end

local function tips(n)
	n = math.floor(tonumber(n) or 0)
	return string.format("%d Tip%s", n, n == 1 and "" or "s")
end
HaggleLabels.tips = tips

-- "Patron\nRowdy Bunch\n5 Tips"
function HaggleLabels.chooserText(kind, offer)
	return string.format("%s\n%s\n%s", HaggleLabels.kindWord(kind), offer.name or offer.id or "?", tips(offer.price))
end

-- The Patron and Pack offers the bar can open for, in the order the Counter shows them.
function HaggleLabels.entries(state)
	local out = {}
	for _, o in ipairs(state and state.shopOffers or {}) do out[#out + 1] = { kind = "patron", offer = o } end
	for _, o in ipairs(state and state.packOffers or {}) do out[#out + 1] = { kind = "pack", offer = o } end
	return out
end

-- The offer a kind and id refer to on this Counter, or nil.
function HaggleLabels.find(state, kind, id)
	for _, e in ipairs(HaggleLabels.entries(state)) do
		if e.kind == kind and e.offer.id == id then return e.offer end
	end
	return nil
end

function HaggleLabels.barTitle(kind, offer)
	if not offer then return "Stop in the green!" end
	return string.format("%s: %s (%s). Stop in the green!", HaggleLabels.kindWord(kind), offer.name or offer.id, tips(offer.price))
end

-- One line under the chooser when a House Pass is on the Counter (it cannot be haggled for), else nil.
function HaggleLabels.fixedNote(state)
	local v = state and state.voucherOffer
	if not v then return nil end
	return string.format("The House Pass %s costs %s, a fixed price. Only Patrons and Packs can be haggled.", v.name or "", tips(v.price))
end

-- What the visit's haggle did, in one line (h = Haggle.view, name = the item's name). nil before a haggle was used.
function HaggleLabels.resultLine(h, name)
	if not (h and h.used and h.delta) then return nil end
	name = name or "That item"
	if h.delta < 0 then
		return string.format("Fair deal! %s costs 1 Tip less.", name)
	end
	if h.timedOut then
		return string.format("The bar ran out of time. %s costs 1 Tip more this visit.", name)
	end
	return string.format("The needle stopped outside the green. %s costs 1 Tip more this visit.", name)
end

-- The one line for a click on Haggle after the visit's haggle was used.
function HaggleLabels.usedLine(h, name)
	local line = HaggleLabels.resultLine(h, name)
	if not line then return nil end
	return "You already haggled this visit. " .. line
end

-- Chooser box for `count` entries in a window `availW` wide: columns, rows, the box and where each part sits.
function HaggleLabels.chooserLayout(count, availW, hasNote)
	local bw, bh, gap = HaggleLabels.BTN_W, HaggleLabels.BTN_H, HaggleLabels.GAP
	count = math.max(1, count or 1)
	local usable = math.max(bw + 20, (availW or 1000) - 24)
	local cols = math.max(1, math.min(count, math.floor((usable - 20 + gap) / (bw + gap))))
	local rows = math.ceil(count / cols)
	local listW = cols * (bw + gap) - gap
	local listH = rows * (bh + gap) - gap
	local noteH = hasNote and 48 or 0
	local listY = 40
	local noteY = listY + listH + 6
	local cancelH = 44
	local h = noteY + noteH + (hasNote and 4 or 0) + cancelH + 8
	return { cols = cols, rows = rows, listW = listW, listH = listH, listY = listY, noteY = noteY, noteH = noteH,
		w = math.max(260, listW + 20), h = h, btnW = bw, btnH = bh, gap = gap, cancelH = cancelH }
end

return HaggleLabels
