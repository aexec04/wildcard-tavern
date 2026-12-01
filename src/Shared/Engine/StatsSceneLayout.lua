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

-- ===== the book (the live layout): ONE painted open-book picture at every window size, the ledger written on its pages =====
-- book(w, h, opts) -> { ok, mode = "spread" | "single", image = { x, y, w, h }, scale, page, pageCount, pages = { { x, y, w, h, id } }, plaques = { rect x3 },
--   plaqueStrip, shelves = { rect x6 } (empty when shelvesOnPage), shelfPlates, shelvesOnPage, nav = { prev, next, label }, areaW, areaH }, rects in panel px.
-- The room picture is cover fitted over the whole panel (never stretched, never a second copy) and every slot goes through that one transform.
--   spread: both pages are on screen (a wide window): the three plaques and the six cubbies sit on the picture where it shows them, else wood plates.
--   single: the picture is panned (still covering the panel) so ONE page fills the visible width (a phone); the ribbon (nav) turns to the next page.
-- opts.clearL = px at the panel's left that the Go tab covers; opts.page = the ledger page wanted (1 Ledger, 2 Recent Runs, 3 Hall of Fame, 4 Best Runs, 5 Shelves).
-- ok is false only when a page would be under PAGE_MIN px: the caller then keeps the emergency scroll column.
M.NAV_H = 44
M.NAV_BLOCK = 50 -- the ribbon plus its gap at the foot of a page: no words go there
M.STRIP_H = { tall = 84, short = 52 }
M.SHELF_PLATE_H = 84
M.SHELF_MIN_W = 96
M.PAGE_MIN = { 120, 132 }
M.HEAD_H = 30

local function clampTo(v, lo, hi)
	if lo > hi then return (lo + hi) / 2 end
	return math.max(lo, math.min(hi, v))
end

function M.book(w, h, opts)
	opts = opts or {}
	local D = M.DEF
	local G = D.groups
	local clearL = math.max(0, opts.clearL or 0)
	local s = math.max(w / D.w, h / D.h)
	local iw, ih = D.w * s, D.h * s
	local bodyTop, bodyBot = M.TOP, h - M.BOTTOM
	local visL, visR = clearL + 4, w - 4
	local PH = (bodyBot - bodyTop >= 420) and M.STRIP_H.tall or M.STRIP_H.short
	local function map(ix, iy, r) return { x = math.floor(ix + r[1] * s), y = math.floor(iy + r[2] * s), w = math.floor(r[3] * s), h = math.floor(r[4] * s) } end
	local function within(r) return r.x >= visL and r.x + r.w <= visR end

	local function build(mode, c, pagesFirst, onPage)
		local out = { scale = s, areaW = w, areaH = h, mode = mode, plaques = {}, shelves = {}, pages = {}, shelvesOnPage = onPage, pageCount = onPage and 5 or 4 }
		local left = (c % 2 == 1)
		local ix
		if mode == "spread" then ix = (w - iw) / 2
		else
			local pr = G.pages[left and 1 or 2]
			ix = (clearL + w) / 2 - (pr[1] + pr[3] / 2) * s
		end
		ix = clampTo(ix, w - iw, 0)
		local iy
		if pagesFirst then iy = clampTo(bodyTop + 4 + PH + 6 - G.pages[1][2] * s, h - ih, 0)
		else iy = clampTo(bodyTop + 4 - 150 * s, h - ih, 0) end
		out.image = { x = ix, y = iy, w = iw, h = ih }
		local mp, mpl, msh = {}, {}, {}
		for i, r in ipairs(G.pages) do mp[i] = map(ix, iy, r) end
		for i, r in ipairs(G.plaques) do mpl[i] = map(ix, iy, r) end
		for i, r in ipairs(G.shelves) do msh[i] = map(ix, iy, r) end
		local pagesTop = math.min(mp[1].y, mp[2].y)

		-- the three plaques: on the picture's brass where it shows them all, else three wood plates in a strip over its row
		local onPic = true
		for _, r in ipairs(mpl) do
			if not within(r) or r.y < bodyTop + 2 or r.w < D.min.plaques[1] or r.h < D.min.plaques[2] or r.y + r.h > pagesTop - 2 then onPic = false end
		end
		local topLimit = bodyTop + 4
		if onPic then out.plaques = mpl
		else
			out.plaqueStrip = true
			local sy = mpl[1].y
			if sy < bodyTop + 4 or sy + PH + 6 > pagesTop then sy = bodyTop + 4 end
			local gap = 8
			local pw = math.floor((visR - visL - 2 * gap) / 3)
			for i = 1, 3 do out.plaques[i] = { x = visL + (i - 1) * (pw + gap), y = sy, w = pw, h = PH } end
			topLimit = sy + PH + 6
		end

		-- the six cubbies: on the picture where it shows them, else wood plates in rows above the footer, else (no room) a fifth page
		local rowL = mode == "spread" and mp[1].x or visL
		local rowR = mode == "spread" and (mp[2].x + mp[2].w) or visR
		local botLimit = bodyBot - 4
		if not onPage then
			local picOk = true
			for _, r in ipairs(msh) do
				if not within(r) or r.y + r.h > bodyBot - 4 or r.w < D.min.shelves[1] or r.h < D.min.shelves[2] or r.y < mp[1].y + mp[1].h + 4 then picOk = false end
			end
			if picOk then out.shelves = msh
			else
				local gap = 8
				local span = rowR - rowL
				local rows, cols, pw = 3, 2, 0
				for r = 1, 3 do
					local cc = math.ceil(6 / r)
					local p0 = math.floor((span - (cc - 1) * gap) / cc)
					if p0 >= M.SHELF_MIN_W or r == 3 then rows, cols, pw = r, cc, p0; break end
				end
				local top = bodyBot - 4 - (rows * M.SHELF_PLATE_H + (rows - 1) * gap)
				for i = 1, 6 do
					local ci, ri = (i - 1) % cols, math.floor((i - 1) / cols)
					out.shelves[i] = { x = rowL + ci * (pw + gap), y = top + ri * (M.SHELF_PLATE_H + gap), w = pw, h = M.SHELF_PLATE_H }
				end
				out.shelfPlates = true
				botLimit = top - 6
			end
		end

		-- the pages: the picture's paper, kept inside the visible width, under the plaques and above the cubbies
		out.ok = true
		local ids = mode == "spread" and { c, c + 1 } or { c }
		for k, id in ipairs(ids) do
			local r = mp[mode == "spread" and k or (left and 1 or 2)]
			if mode == "spread" and not within(r) then out.ok = false end
			local x0, x1 = math.max(r.x, visL), math.min(r.x + r.w, visR)
			local y0, y1 = math.max(r.y, topLimit), math.min(r.y + r.h, botLimit)
			out.pages[k] = { x = x0, y = y0, w = math.max(0, x1 - x0), h = math.max(0, y1 - y0), id = id }
			if out.pages[k].w < M.PAGE_MIN[1] or out.pages[k].h < M.PAGE_MIN[2] then out.ok = false end
		end
		out.quality = math.min(out.pages[1].h, out.pages[#out.pages].h)

		-- the ribbon at the foot of the page(s): previous, a "n of N" label, next; every button 44 px
		local nb = M.NAV_H
		if mode == "spread" then
			local a, b = out.pages[1], out.pages[2]
			local cx = math.floor((a.x + a.w + b.x) / 2)
			local y = math.min(a.y + a.h, b.y + b.h) - nb - 2
			out.nav = { prev = { x = cx - 100, y = y, w = nb, h = nb }, label = { x = cx - 52, y = y, w = 104, h = nb }, next = { x = cx + 56, y = y, w = nb, h = nb } }
		else
			local a = out.pages[1]
			local y = a.y + a.h - nb - 2
			out.nav = { prev = { x = a.x + 4, y = y, w = nb, h = nb }, next = { x = a.x + a.w - 4 - nb, y = y, w = nb, h = nb } }
			local lw = a.w - 8 - 2 * nb - 8
			if lw >= 40 then out.nav.label = { x = a.x + 4 + nb + 4, y = y, w = lw, h = nb } end
		end
		return out
	end

	local want = math.max(1, math.floor(opts.page or 1))
	local function attempt(mode, onPage)
		local n = onPage and 5 or 4
		local c = math.min(want, n)
		if mode == "spread" then c = c - ((c + 1) % 2) end -- a spread starts on an odd page
		local a, b = build(mode, c, false, onPage), build(mode, c, true, onPage)
		local best = a
		if (not a.ok and b.ok) or (a.ok == b.ok and b.quality > a.quality + 4) then best = b end
		best.page = c
		return best
	end
	local best = attempt("spread", false)
	if not best.ok then best = attempt("single", false) end
	if not best.ok then
		local alt = attempt("single", true)
		if alt.ok or alt.quality > best.quality then best = alt end
	end
	if not best.ok then best.page = math.min(want, best.pageCount) end
	return best
end

-- the words on one book page: a heading, then a scrolling list clipped to the page (rows that do not fit scroll, none is cut or left out)
-- pageText(pg) -> { inset, head = rect, scroll = rect } in panel px; the scroll stops above the ribbon
function M.pageText(pg)
	local inset = M.inset(pg.w)
	local top = M.HEAD_H
	return {
		inset = inset,
		head = { x = pg.x + inset, y = pg.y + 4, w = pg.w - 2 * inset, h = 24 },
		scroll = { x = pg.x + inset, y = pg.y + top, w = pg.w - 2 * inset, h = math.max(0, pg.h - top - M.NAV_BLOCK) },
	}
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
