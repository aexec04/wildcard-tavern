--[[
	Engine/PanelTabFit.lua
	Pure widths of the page ribbons in the account panel tab strip (Client/PanelTabs.lua), so the last tab (Stats in The Tome) is never
	clipped at the right edge on a narrow window. No Roblox types.

	widths(texts, avail) -> { w1, w2, ... }  one width per ribbon: 9 px per letter (the 15 px bold word) plus padding; the padding eases from
	                                         PAD_MAX down to PAD_MIN until every ribbon and the 8 px gaps fit avail px. If even PAD_MIN does not
	                                         fit, the widths stay at PAD_MIN and the row scrolls sideways (the engine's scroll frame).
	total(widths)        -> sum of the widths plus the gaps between them
]]
local M = {}

M.CHAR_W, M.PAD_MAX, M.PAD_MIN, M.GAP = 9, 34, 14, 8

function M.total(widths)
	local sum = 0
	for _, w in ipairs(widths) do sum = sum + w end
	return sum + M.GAP * math.max(0, #widths - 1)
end

function M.widths(texts, avail)
	local out = {}
	for pad = M.PAD_MAX, M.PAD_MIN, -1 do
		out = {}
		for i, text in ipairs(texts) do out[i] = #text * M.CHAR_W + pad end
		if M.total(out) <= (avail or math.huge) then return out end
	end
	return out
end

return M
