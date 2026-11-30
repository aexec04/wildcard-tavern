--[[
	Shared/Engine/LegendCompactLayout.lua
	The Legend page on a phone: when the full screen panel is narrower than 640 or shorter than 520, the plain hall (crest left, Show off
	card right, two rows of five medallions) cannot fit, so the page is ONE scrolling column under the title: the info line, the Legend level,
	the Show off card (card back on its right) and the ten rewards as rows (medallion, "Legend N", the reward name). Pure numbers; the live
	page is Client/LegendCompact.lua, the sweep reads the real page.

	isCompact(w, h)               true when the panel (w x h px) gets the column
	lines(text, size, width)      how many lines a wrapped text needs (a safe, slightly wide estimate)
	layout(w, h, { hint, rewards }) -> { scroll = rect, hint, banner, show, showParts = { heading, title, aura, back, preview }, rows = { { row, medal, level, text } },
	                                 canvasH, guide = rect }
	Everything is 15 px text or larger, every button 44 px, every rect inside the width.
]]

local M = {}

M.PAD = 12
M.TOP = 52 -- the title plate (8 + 36) and a gap
M.FOOT = 62 -- the Marks and boons plate (44) and its gaps
M.TEXT = 15
M.ROW_H = 68
M.MEDAL = 56
M.SHOW_H = 176
M.BANNER_H = 34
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

function M.layout(w, h, opts)
	opts = opts or {}
	local inner = w - 2 * M.PAD
	local out = {}
	out.scroll = { x = 0, y = M.TOP, w = w, h = math.max(60, h - M.TOP - M.FOOT) }
	local y = 8
	local hintLines = M.lines(opts.hint or "", M.TEXT, inner)
	out.hint = { x = M.PAD, y = y, w = inner, h = hintLines > 0 and hintLines * 19 + 4 or 0 }
	y = y + out.hint.h + (hintLines > 0 and 6 or 0)
	out.banner = { x = M.PAD, y = y, w = inner, h = M.BANNER_H }
	y = y + M.BANNER_H + 6
	out.show = { x = M.PAD, y = y, w = inner, h = M.SHOW_H }
	local textW = inner - 14 - 12 - M.PREVIEW_W - 8
	out.showParts = {
		heading = { x = 14, y = 8, w = textW, h = 24 },
		title = { x = 14, y = 36, w = textW, h = 40 },
		aura = { x = 14, y = 80, w = textW, h = 40 },
		back = { x = 14, y = 124, w = textW, h = 40 },
		preview = { x = inner - 12 - M.PREVIEW_W, y = math.floor((M.SHOW_H - M.PREVIEW_H) / 2), w = M.PREVIEW_W, h = M.PREVIEW_H },
	}
	y = y + M.SHOW_H + 8
	out.rows = {}
	local textX = M.PAD + M.MEDAL + 12
	for i = 1, opts.rewards or 0 do
		local ry = y + (i - 1) * M.ROW_H
		out.rows[i] = {
			row = { x = 0, y = ry, w = w, h = M.ROW_H },
			medal = { x = M.PAD, y = ry + math.floor((M.ROW_H - M.MEDAL) / 2), w = M.MEDAL, h = M.MEDAL },
			level = { x = textX, y = ry + 6, w = w - textX - M.PAD, h = 20 },
			text = { x = textX, y = ry + 27, w = w - textX - M.PAD, h = 36 },
		}
	end
	out.canvasH = y + (opts.rewards or 0) * M.ROW_H + 10
	local gw = math.min(M.GUIDE_W, w - 2 * M.PAD)
	out.guide = { x = math.floor((w - gw) / 2), y = h - 10 - M.BUTTON_H, w = gw, h = M.BUTTON_H }
	return out
end

return M
