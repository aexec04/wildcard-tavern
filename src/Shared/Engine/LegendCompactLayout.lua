--[[
	Shared/Engine/LegendCompactLayout.lua
	The Legend page on a phone: when the full screen panel is narrower than 640 or shorter than 520, the plain hall (crest left, Show off
	card right, two rows of five medallions) cannot fit, so the page is ONE scrolling column under the title: the info line, the Legend level,
	the Show off card (card back on its right) and the ten rewards as rows (medallion, "Legend N", the reward name). Pure numbers; the live
	page is Client/LegendCompact.lua, the sweep reads the real page.

	isCompact(w, h)               true when the panel (w x h px) gets the column
	lines(text, size, width)      how many lines a wrapped text needs (a safe, slightly wide estimate)
	layout(w, h, { hint, rewards, inset }) -> { scroll = rect, hint, banner, crown, bannerText, show, cols, inset, showParts = { heading, title, aura, back, preview }, rows = { { row, medal, level, text } },
	                                 canvasH, guide = rect }
	Everything is 15 px text or larger, every button 44 px, every rect inside the width.
]]

local M = {}

M.PAD = 12
M.TOP = 52 -- the title plate (8 + 36) and a gap
M.FOOT_GAP = 12 -- under the Marks and boons plate, and between the scroll list and the plate
M.FOOT = 44 + 2 * 12 + 4 -- the footer: the Marks and boons plate (44) and a gap above and below it; the scroll list ends here, above the plate
M.TEXT = 15
M.ROW_H = 68
M.MEDAL = 56
M.SHOW_H = 176
M.PREVIEW_W, M.PREVIEW_H = 60, 90
M.GUIDE_W = 200
M.BUTTON_H = 44

function M.isCompact(w, h)
	return not (w >= 640 and h >= 520)
end

local function wordW(word, size) return #word * size * 0.6 end

function M.lines(text, size, width)
	if text == nil or text == "" then return 0 end
	local n = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		local cur, count = 0, 1
		local sp = size * 0.6
		for word in line:gmatch("%S+") do
			local ww = wordW(word, size)
			if cur > 0 and cur + sp + ww > width then count = count + 1; cur = ww else cur = cur + (cur > 0 and sp or 0) + ww end
		end
		n = n + count
	end
	return n
end

-- The page keeps the left GO_CLEAR px free (the Studio Go tab) and fills the width right of it. Two columns of reward rows when the width
-- right of the strip holds two readable rows (TWO_COL_W), else one. Everything below is in the scroll canvas' pixels, x from the window's left.
M.BANNER_H = 56 -- the crown medal and the level plate
M.CROWN = 48
M.TWO_COL_W = 640
M.COL_GAP = 12
M.ROW_GAP = 8

function M.layout(w, h, opts)
	opts = opts or {}
	local inset = opts.inset or require(script.Parent.TomeFallback).GO_CLEAR
	local left = math.min(inset, math.max(0, w - 330)) -- windows under 390 px wide keep the words wide instead (no phone is that narrow)
	local inner = w - left - M.PAD
	local out = { inset = left }
	out.scroll = { x = 0, y = M.TOP, w = w, h = math.max(60, h - M.TOP - M.FOOT) }
	local y = 8
	local hintLines = M.lines(opts.hint or "", M.TEXT, inner)
	out.hint = { x = left, y = y, w = inner, h = hintLines > 0 and hintLines * 19 + 4 or 0 }
	y = y + out.hint.h + (hintLines > 0 and 6 or 0)
	out.banner = { x = left, y = y, w = inner, h = M.BANNER_H }
	out.crown = { x = left + 8, y = y + math.floor((M.BANNER_H - M.CROWN) / 2), w = M.CROWN, h = M.CROWN }
	out.bannerText = { x = left + 8 + M.CROWN + 10, y = y + 8, w = math.max(0, inner - M.CROWN - 34), h = M.BANNER_H - 16 }
	y = y + M.BANNER_H + 8
	out.show = { x = left, y = y, w = inner, h = M.SHOW_H }
	local textW = inner - 14 - 12 - M.PREVIEW_W - 8
	out.showParts = {
		heading = { x = 14, y = 8, w = textW, h = 24 },
		title = { x = 14, y = 36, w = textW, h = 40 },
		aura = { x = 14, y = 80, w = textW, h = 40 },
		back = { x = 14, y = 124, w = textW, h = 40 },
		preview = { x = inner - 12 - M.PREVIEW_W, y = math.floor((M.SHOW_H - M.PREVIEW_H) / 2), w = M.PREVIEW_W, h = M.PREVIEW_H },
	}
	y = y + M.SHOW_H + 10
	out.rows = {}
	local n = opts.rewards or 0
	local cols = inner >= M.TWO_COL_W and 2 or 1
	out.cols = cols
	local colW = math.floor((inner - (cols - 1) * M.COL_GAP) / cols)
	local perCol = math.ceil(n / cols)
	for i = 1, n do
		local c, r = math.floor((i - 1) / perCol), (i - 1) % perCol -- columns read top to bottom
		local rx = left + c * (colW + M.COL_GAP)
		local ry = y + r * (M.ROW_H + M.ROW_GAP)
		local textX = rx + 10 + M.MEDAL + 12
		out.rows[i] = {
			row = { x = rx, y = ry, w = colW, h = M.ROW_H },
			medal = { x = rx + 10, y = ry + math.floor((M.ROW_H - M.MEDAL) / 2), w = M.MEDAL, h = M.MEDAL },
			level = { x = textX, y = ry + 6, w = rx + colW - textX - 10, h = 20 },
			text = { x = textX, y = ry + 27, w = rx + colW - textX - 10, h = 36 },
		}
	end
	out.canvasH = y + perCol * (M.ROW_H + M.ROW_GAP) + 10
	local gw = math.min(M.GUIDE_W, inner)
	out.guide = { x = left + math.floor((inner - gw) / 2), y = h - M.FOOT_GAP - M.BUTTON_H, w = gw, h = M.BUTTON_H }
	return out
end

return M
