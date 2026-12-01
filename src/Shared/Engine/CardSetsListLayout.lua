--[[
	Shared/Engine/CardSetsListLayout.lua
	The plain (scrolling) Card Sets & Backs list of Client/CosmeticSetsPanel.lua, used when the painted shelf room does not fit (every phone).
	Wide windows keep the row with the preview on the left and the text and buttons on the right; below COMPACT_BELOW px the row stacks
	(preview, name, text, then two buttons side by side) so nothing needs more width than the screen has. Every button is 44 px tall.
	Pure numbers, tested by Tests/LayoutSweep.lua and read back from the real page.

	isCompact(screenW)            -> true on a phone
	scrollRect(compact, goClear)  -> { x, y, w, h } as pixel offsets from the panel: w and h are what is taken away from the panel size
	setRow(rowW, compact)         -> { h, preview = { x, y, w, h } (the 330 x 126 picture strip), name, desc, unlock, action, previewBtn } (px in the row)
	backTile()                    -> { w, h, thumbY, name, action, preview } (a 132 px tile, the buttons 44 px tall)
	backColumns(rowW)             -> how many tiles fit a row
]]

local M = {}

M.COMPACT_BELOW = 1000 -- below this the text column of a wide row (rowW - 490) is under 400 px and the longest Card Set text needs three lines
M.BTN_H = 44
M.STRIP_W, M.STRIP_H = 330, 126

function M.isCompact(screenW)
	return (screenW or 1920) < M.COMPACT_BELOW
end

-- The list sits right under the tab strip. Wide: 96 px kept free on the right for the round close X. Phone: the list starts below the X.
-- goClear (px, optional): the list keeps this much of the panel's left edge free (the Studio Go tab covers it over the window's middle).
function M.scrollRect(compact, goClear)
	local g = goClear or 0
	if compact then
		local x = math.max(8, g)
		return { x = x, y = 56, w = -(x + 8), h = -64 }
	end
	local x = math.max(15, g)
	return { x = x, y = 12, w = -(x + 81), h = -54 }
end

function M.setRow(rowW, compact)
	if not compact then
		local textW = rowW - 490
		return {
			h = 164, preview = { x = 10, y = 19, w = M.STRIP_W, h = M.STRIP_H },
			name = { x = 352, y = 22, w = textW, h = 24 }, desc = { x = 352, y = 48, w = textW, h = 40 }, unlock = { x = 352, y = 92, w = textW, h = 36 },
			action = { w = 120, h = M.BTN_H, right = 10, cy = 82 - 27 }, previewBtn = { w = 120, h = M.BTN_H, right = 10, cy = 82 + 27 },
		}
	end
	local inner = rowW - 20
	local half = math.floor((rowW - 30) / 2)
	return {
		h = 316, preview = { x = math.max(0, math.floor((rowW - M.STRIP_W) / 2)), y = 8, w = M.STRIP_W, h = M.STRIP_H },
		name = { x = 10, y = 140, w = inner, h = 24 }, desc = { x = 10, y = 166, w = inner, h = 52 }, unlock = { x = 10, y = 220, w = inner, h = 38 },
		action = { x = 10, y = 264, w = half, h = M.BTN_H }, previewBtn = { x = 20 + half, y = 264, w = half, h = M.BTN_H },
	}
end

function M.backTile()
	return { w = 132, h = 292, thumbY = 8, name = { x = 4, y = 148, w = 124, h = 40 }, action = { y = 192, w = 112, h = M.BTN_H }, preview = { y = 240, w = 112, h = M.BTN_H } }
end

function M.backColumns(rowW)
	return math.max(1, math.floor((rowW + 10) / (132 + 10)))
end

return M
