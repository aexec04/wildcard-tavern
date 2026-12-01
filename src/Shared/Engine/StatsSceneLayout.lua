--[[
	Shared/Engine/StatsSceneLayout.lua
	The painted Stats ledger desk (art `panel_scene`, key stats_room_a, 1024x1024; Client/StatsRoom.lua, used by Client/StatsPanel.lua).
	Slots were read off the PNG (art-wip/panel_scene/stats_room_slots.py draws them on debug_stats_room_a.png), in the picture's own
	pixels; geometry is in Engine/PanelSceneLayout.lua. Also the pure data for what goes in them (StatsSceneLayout.content).

	place(areaW, areaH) -> { ok, scale, image, plaques = { rect x3 }, pages = { rect x2 } (left, right), shelves = { rect x6 } }
	panel(vpX, vpY) -> { x, y, w, h } of the desk in the scene (centred in the space right of the HUD sidebar, as wide as the picture needs)
	column(w, h, counts, inset) -> the page as ONE scrolling column over the room picture, for every window the painted desk does not fit
	                          (a phone, a short window): { scroll, left, inner, cols, plaques = { rect x3 }, sections = { ledger, runs, hall, bests },
	                          shelves = { rect x6 }, canvasH }, every rect in the scroll canvas' pixels, clear of the left GO_CLEAR px
	content(stats, login, titleName, patronName) -> {
	    headline = { { value, caption } x3 },        the three brass plaques
	    rows     = { { label, value } ... },          the left page: lifetime ledger lines
	    runs     = { { text, won } ... },             the right page: newest runs (up to RUNS_SHOWN)
	    shelves  = { { title, value } x6 } }          streak, best runs, favourite Patron, Quick Run best
	rowsFit(pageH, rowH) -> how many rows fit
]]

local PS = require(script.Parent.PanelSceneLayout)
local Pages = require(script.Parent.LedgerPages)

local M = {}

M.ART_KEY = "stats_room_a"
M.DEF = {
	w = 1024, h = 1024, margin = 8, pad = 14,
	groups = {
		plaques = { { 202, 160, 174, 122 }, { 424, 160, 170, 122 }, { 647, 160, 180, 122 } },
		pages = { { 224, 372, 276, 262 }, { 540, 368, 256, 266 } },
		shelves = {
			{ 48, 810, 128, 132 }, { 208, 810, 132, 132 }, { 374, 810, 128, 132 },
			{ 534, 810, 124, 132 }, { 698, 810, 126, 132 }, { 858, 810, 122, 132 },
		},
	},
	-- smallest sizes (px) at which text stays readable (nothing under 14)
	min = { plaques = { 100, 68 }, pages = { 150, 150 }, shelves = { 76, 76 } },
}
M.TOP, M.BOTTOM = 50, 48-- title above, footer below the body (the painting runs under the footer to the panel bottom)
M.RUNS_SHOWN = 8
M.ROW_H = 26

-- areaH is the whole height from the title strip to the panel bottom (body plus footer): the picture fills it, no flat band under the shelves
function M.place(areaW, areaH)
	local p = PS.place(M.DEF, areaW, areaH)
	p.plaques, p.pages, p.shelves = p.groups.plaques, p.groups.pages, p.groups.shelves
	return p
end

-- ONE cover-fitted picture for a window wider than the desk (no second smaller copy): the square room picture fills the whole panel
-- (w x h, title strip and footer included), cropped top and bottom, anchored so the three plaques sit just under the title strip. Every slot
-- goes through that same transform. A slot the crop removes (the six shelves on a wide window) becomes a wood plate in a strip above the footer
-- and the pages end above that strip; a page the crop would leave too short makes ok false (the caller keeps the column).
-- cover(w, h) -> { ok, image = { x, y, w, h }, scale, plaques, pages, shelves, shelfPlates, areaW, areaH }, rects in the panel's pixels
M.PLATE_H = 84
function M.cover(w, h)
	local D = M.DEF
	local s = math.max(w / D.w, h / D.h)
	local iw, ih = D.w * s, D.h * s
	local ix = (w - iw) / 2
	local T = math.max(0, math.min(150 - (M.TOP + 4) / s, D.h - h / s)) -- the picture row shown at the panel top
	local iy = -T * s
	local out = { image = { x = ix, y = iy, w = iw, h = ih }, scale = s, areaW = w, areaH = h, plaques = {}, pages = {}, shelves = {}, ok = true }
	local function map(r) return { x = math.floor(ix + r[1] * s), y = math.floor(iy + r[2] * s), w = math.floor(r[3] * s), h = math.floor(r[4] * s) } end
	for i, r in ipairs(D.groups.plaques) do out.plaques[i] = map(r) end
	for i, r in ipairs(D.groups.pages) do out.pages[i] = map(r) end
	for i, r in ipairs(D.groups.shelves) do out.shelves[i] = map(r) end
	local usableBottom = h - M.BOTTOM
	local last = out.shelves[#out.shelves]
	out.shelfPlates = last.y + last.h > usableBottom - 4
	local pageBottom = usableBottom - 4
	if out.shelfPlates then
		local left, right = out.pages[1].x, out.pages[2].x + out.pages[2].w
		local gap = 8
		local pw = math.floor((right - left - 5 * gap) / 6)
		local top = usableBottom - 8 - M.PLATE_H
		for i = 1, 6 do out.shelves[i] = { x = left + (i - 1) * (pw + gap), y = top, w = pw, h = M.PLATE_H } end
		pageBottom = top - 6
	end
	for _, pg in ipairs(out.pages) do
		pg.h = math.min(pg.h, pageBottom - pg.y)
		if pg.h < D.min.pages[2] or pg.w < D.min.pages[1] then out.ok = false end
	end
	for _, pl in ipairs(out.plaques) do
		if pl.w < D.min.plaques[1] or pl.h < D.min.plaques[2] or pl.y < M.TOP then out.ok = false end
	end
	for _, sh in ipairs(out.shelves) do if sh.w < D.min.shelves[1] or sh.h < D.min.shelves[2] then out.ok = false end end
	if out.shelves[1].x < 0 or out.shelves[6].x + out.shelves[6].w > w or out.plaques[1].x < 0 or out.plaques[3].x + out.plaques[3].w > w then out.ok = false end
	return out
end

-- The desk: the picture is square, so the panel is only as wide as it needs (about 1.3 times the body height) and sits centred in the
-- space right of the HUD sidebar (Engine/LedgerPages.panelRect); the dim backdrop shows at the sides.
function M.panel(vpX, vpY)
	local r = Pages.panelRect(vpX, vpY)
	-- the whole height the tab strip allows (screen height minus 96: the strip nudges a centred panel 40 px down), so Close stays on screen
	local h = require(script.Parent.PanelLayout).expandedHeight(vpY)
	local bodyH = h - M.TOP - M.BOTTOM
	local w = math.min(r.w, math.floor(bodyH * 1.3))
	-- centred on the screen so both sides show the same backdrop, but never under the HUD sidebar
	local x = math.max(r.x, math.floor((vpX - w) / 2))
	x = math.min(x, r.x + r.w - w)
	return { x = x, y = math.floor((vpY - h) / 2), w = w, h = h }
end

-- ink goes this far in from the paper edge of a page (about 24 px on a big page, 14 on a small one) so no row starts at the very edge
function M.inset(pageW)
	return math.max(14, math.min(24, math.floor(pageW * 0.09 + 0.5)))
end

-- a page narrower than this uses the compact wording (see content)
M.COMPACT_PAGE_W = 220

-- Colours (rgb): the plaque numbers and captions are cream with a soft dark shadow (dark ink on the brass was brown on brown), the shelf
-- titles gold on the dark niche back, the frame behind header and footer dark wood like the other Tome panels.
M.COLORS = { plaqueInk = { 250, 236, 204 }, plaqueShadow = { 30, 18, 8 }, shelfTitle = { 236, 196, 112 }, shelfValue = { 250, 236, 204 },
	niche = { 28, 18, 12 }, frame = { 36, 24, 16 } }

function M.rowsFit(pageH, rowH)
	return math.max(0, math.floor(pageH / (rowH or M.ROW_H)))
end

local function whole(n)
	return math.max(0, math.floor(tonumber(n) or 0))
end

-- compact (a narrow page): "Won N8  5.0K" instead of "Won  Night 8  5000", so a row stays inside the paper
local function runLine(e, compact)
	if compact then return string.format("%s N%d  %s", e.won and "Won" or "Lost", whole(e.night), Pages.fmt(e.score)) end
	return string.format("%s  Night %d  %s", e.won and "Won" or "Lost", whole(e.night), Pages.fmt(e.score))
end
-- the same run on two short lines for a shelf slot (about 90 px wide)
local function runShelf(e)
	return string.format("%s, Night %d\n%s", e.won and "Won" or "Lost", whole(e.night), Pages.fmt(e.score))
end

-- compact = true when the pages are narrow: shorter ledger labels and run lines (the full wording is in the plain ledger book)
function M.content(stats, login, titleName, patronName, compact)
	stats = stats or {}
	local story = Pages.story(stats)
	local life = Pages.lifeLines(stats, titleName)
	local out = {
		headline = {
			{ value = Pages.fmt(story.wins), caption = "Runs won" },
			{ value = Pages.fmt(story.bestNight), caption = "Best Night" },
			{ value = Pages.fmt(stats.bestHandScore), caption = "Best hand" },
		},
		rows = {
			{ label = compact and "Runs" or "Runs started", value = Pages.fmt(story.runs) },
			{ label = "Win rate", value = string.format("%d%%", math.floor(story.winRate * 100 + 0.5)) },
			{ label = "Best Night", value = Pages.fmt(story.bestNight) },
			{ label = compact and "Hands" or life[2].label, value = life[2].value },
			{ label = compact and "Best hand" or life[3].label, value = life[3].value },
			{ label = compact and "Tips" or life[4].label, value = life[4].value },
			{ label = life[1].label, value = life[1].value },
		},
		runs = {},
		shelves = {},
	}
	local recent = stats.recent or {}
	for i = 1, math.min(M.RUNS_SHOWN, #recent) do
		out.runs[i] = { text = runLine(recent[i], compact), won = recent[i].won == true }
	end
	local streak = whole(login and login.streak)
	out.shelves[1] = { title = "Streak", value = string.format("%d day%s", streak, streak == 1 and "" or "s") }
	local bests = Pages.bests(recent, 3)
	local names = { "Best run", "2nd best", "3rd best" }
	for i = 1, 3 do
		local e = bests[i]
		out.shelves[1 + i] = { title = names[i], value = e and runShelf(e) or "None yet" }
	end
	local fav = Pages.hall(stats, titleName).favorite
	out.shelves[5] = { title = "Top Patron", short = "Patron", value = fav and string.format("%s\n%d win%s", patronName or fav.id, fav.wins, fav.wins == 1 and "" or "s") or "None yet" }
	local q = stats.quickBest
	out.shelves[6] = { title = "Quick best", short = "Quick", value = q and string.format("%s, Night %d", q.won and "Won" or "Lost", whole(q.night)) or "Not played" }
	return out
end


-- ===== the column (fallback): the same ledger over the same room picture, on painted parchment scrolls, in a scrolling column =====
-- The scroll picture (Engine/TavernStyle.PAINTED.parchment, 1350 x 637 source px) has a rolled top with a wax seal and a dark wood frame, so
-- only the paper inside is writable. PARCH_SAFE is that paper in source px (measured on art-wip/painted_kit/pk_parchment.png: flat paper
-- runs x 155 to 1190, y 155 to 545, with rounded bottom corners); parchmentRect maps it through the same nine-slice the picture is drawn with.
M.COLUMN = { PAD = 12, GAP = 10, HEAD = 30, PLAQUE_H = 84, SHELF_H = 84, ROW_H = 28, TWO_COL_W = 780, MIN_INNER_W = 150 }
M.COLUMN_ORDER = { "ledger", "runs", "hall", "bests" }
M.PARCH_SAFE = { x0 = 185, y0 = 170, x1 = 1165, y1 = 505 }
local Style = require(script.Parent.TavernStyle)
local function colWidth(inner, cols, gap) return math.floor((inner - (cols - 1) * gap) / cols) end

-- the writable paper of a parchment plate drawn w x h (x, y, w, h relative to the plate), through the picture's own nine-slice
function M.parchmentRect(w, h)
	local def = Style.PAINTED.parchment
	local sl = Style.paintedSlice("parchment", w, h)
	local sc = sl.scale
	local sw, sh, i = def.src[1], def.src[2], def.inset
	local sx = math.max(0, (w - (i.l + i.r) * sc)) / (sw - i.l - i.r)
	local sy = math.max(0, (h - (i.t + i.b) * sc)) / (sh - i.t - i.b)
	local function mx(x)
		if x <= i.l then return x * sc elseif x >= sw - i.r then return w - (sw - x) * sc end
		return i.l * sc + (x - i.l) * sx
	end
	local function my(y)
		if y <= i.t then return y * sc elseif y >= sh - i.b then return h - (sh - y) * sc end
		return i.t * sc + (y - i.t) * sy
	end
	local S = M.PARCH_SAFE
	local x0, y0, x1, y1 = math.ceil(mx(S.x0)), math.ceil(my(S.y0)), math.floor(mx(S.x1)), math.floor(my(S.y1))
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

-- the plate height (and its paper) that holds needH px of words: the smallest plate whose paper is tall enough
function M.parchmentFit(w, needH)
	local h = math.max(60, math.floor(needH))
	local r = M.parchmentRect(w, h)
	while r.h < needH and h < 3000 do
		h = h + 2
		r = M.parchmentRect(w, h)
	end
	return h, r
end

-- counts = { ledger = n, runs = n, hall = n, bests = n } rows each section holds (an empty section counts 3 rows for its wrapped line)
-- every section = { x, y, w, h (the scroll), inner = { x, y, w, h } (its paper, in canvas px: every word goes inside it) }
function M.column(w, h, counts, inset)
	local C = M.COLUMN
	local left = math.min(inset or require(script.Parent.TomeFallback).GO_CLEAR, math.max(0, w - 200))
	local inner = w - left - C.PAD
	local out = { left = left, inner = inner, plaques = {}, sections = {}, shelves = {} }
	out.scroll = { x = 0, y = M.TOP, w = w, h = math.max(60, h - M.TOP - M.BOTTOM) }
	local y = 8
	local pw = colWidth(inner, 3, C.GAP)
	for i = 1, 3 do out.plaques[i] = { x = left + (i - 1) * (pw + C.GAP), y = y, w = pw, h = C.PLAQUE_H } end
	y = y + C.PLAQUE_H + C.GAP
	local two = inner >= C.TWO_COL_W
	out.cols = two and 2 or 1
	local function need(n) return C.HEAD + math.max(1, n) * C.ROW_H + 4 end
	local function put(name, x, yy, ww, hh)
		local rel = M.parchmentRect(ww, hh)
		out.sections[name] = { x = x, y = yy, w = ww, h = hh, inner = { x = x + rel.x, y = yy + rel.y, w = rel.w, h = rel.h } }
	end
	if two then
		local cw = colWidth(inner, 2, C.GAP)
		for k = 1, 4, 2 do
			local a, b = M.COLUMN_ORDER[k], M.COLUMN_ORDER[k + 1]
			local ha = M.parchmentFit(cw, need(counts[a]))
			local hb = M.parchmentFit(cw, need(counts[b]))
			local hh = math.max(ha, hb) -- the pair shares one height
			put(a, left, y, cw, hh)
			put(b, left + cw + C.GAP, y, cw, hh)
			y = y + hh + C.GAP
		end
	else
		for _, name in ipairs(M.COLUMN_ORDER) do
			local hh = M.parchmentFit(inner, need(counts[name]))
			put(name, left, y, inner, hh)
			y = y + hh + C.GAP
		end
	end
	local scols = two and 3 or 2
	local sw = colWidth(inner, scols, C.GAP)
	for i = 1, 6 do
		local c, r = (i - 1) % scols, math.floor((i - 1) / scols)
		out.shelves[i] = { x = left + c * (sw + C.GAP), y = y + r * (C.SHELF_H + C.GAP), w = sw, h = C.SHELF_H }
	end
	out.canvasH = y + math.ceil(6 / scols) * (C.SHELF_H + C.GAP) + 6
	return out
end

-- row i (1 based) of a column section: the words sit inside the paper
function M.columnRow(sec, i)
	local C = M.COLUMN
	return { x = sec.inner.x, y = sec.inner.y + C.HEAD + (i - 1) * C.ROW_H, w = sec.inner.w, h = C.ROW_H }
end
function M.columnHead(sec)
	local C = M.COLUMN
	return { x = sec.inner.x, y = sec.inner.y, w = sec.inner.w, h = C.HEAD - 4 }
end

-- the ledger's two columns on a painted page: label on the left, value right aligned, a 4 px gap between. With the words given, the value takes the
-- room its text needs (about 9 px a letter at 15 px, between 30 and 65 percent of the row) and the label the rest, so a long title is not cut
function M.rowCols(innerW, label, value)
	local labelW = math.floor(innerW * 0.6)
	if label and value then
		local need = #tostring(value) * 9 + 6
		local valueW = math.max(math.floor(innerW * 0.3), math.min(math.floor(innerW * 0.65), need))
		labelW = innerW - valueW - 4
	end
	return { labelW = labelW, valueX = labelW + 4, valueW = innerW - labelW - 4 }
end

return M
