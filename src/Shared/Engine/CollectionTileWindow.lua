--[[
	Engine/CollectionTileWindow.lua
	Pure maths for the Collection grid's lazy tiles (Client/Collection), tested without Roblox. The grid keeps one cheap empty shell per
	entry (so the layout, the canvas height and the scroll bar stay exactly as before) and builds the full tile only for the rows near
	the visible window.
	  cols(width, cellW, gapX, sidePad)   columns a UIGridLayout lays out in `width` px (at least 1)
	  range(p)                            first and last entry index (1 based) to keep built:
	                                      p = { canvasY, windowH, cellH, gapY, padTop, cols, count, overscan = rows }
	  missing(built, first, last)         the indices in first..last not yet in the `built` set, in order
]]

local M = {}

M.OVERSCAN = 2 -- extra rows built above and below the window (hung tiles reach into the row above)
M.FALLBACK_H = 720 -- window height used before the first layout (the panel is still hidden when the tiles are made)
M.FALLBACK_COLS = 12 -- too many columns only builds a few extra tiles, too few would leave a visible row empty

function M.cols(width, cellW, gapX, sidePad)
	width, cellW = tonumber(width) or 0, tonumber(cellW) or 0
	if width <= 0 or cellW <= 0 then return M.FALLBACK_COLS end
	local usable = width - 2 * (tonumber(sidePad) or 0)
	return math.max(1, math.floor((usable + (tonumber(gapX) or 0)) / (cellW + (tonumber(gapX) or 0))))
end

function M.range(p)
	local count = math.max(0, math.floor(tonumber(p.count) or 0))
	if count == 0 then return 1, 0 end
	local cols = math.max(1, math.floor(tonumber(p.cols) or 1))
	local rowH = math.max(1, (tonumber(p.cellH) or 1) + (tonumber(p.gapY) or 0))
	local winH = tonumber(p.windowH) or 0
	if winH <= 0 then winH = M.FALLBACK_H end
	local over = math.max(0, math.floor(tonumber(p.overscan) or M.OVERSCAN))
	local top = (tonumber(p.canvasY) or 0) - (tonumber(p.padTop) or 0)
	local rowFirst = math.floor(top / rowH) - over
	local rowLast = math.floor((top + winH) / rowH) + over
	local rows = math.ceil(count / cols)
	rowFirst = math.max(0, math.min(rowFirst, rows - 1))
	rowLast = math.max(rowFirst, math.min(rowLast, rows - 1))
	return rowFirst * cols + 1, math.min(count, (rowLast + 1) * cols)
end

function M.missing(built, first, last)
	local out = {}
	for i = first, last do
		if not built[i] then out[#out + 1] = i end
	end
	return out
end

return M
