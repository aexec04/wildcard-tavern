--[[
	Shared/Engine/GuideLayout.lua
	Pure geometry for the How to Play guide (Client/HowToPlay draws exactly these numbers; Tests/GuideTests checks them
	at 1920x1080, 1280x720, 844x390 and 390x844). No Roblox APIs.

	layout(vw, vh)          panel, title, nav and body rects, and where the topic index goes: a vertical list on the
	                        left when the panel is 700 px or wider, a horizontally scrolling strip on top otherwise
	plan(kind, L, items)    how one topic's items fill its pages: { cols, rows, perPage, cellW, cellH, pages, ... }
	                        picks the largest pictures that still fit the topic in 3 pages (smaller only when it must)
	scene(kind, L, data)    rects for the single picture pages (patrons, boss, tags)
	Every text size is 15 or more, every button 44 or more.
]]

local TextFit = require(script.Parent.TextFit)

local M = {}

M.MIN_TEXT = 15
M.NAME_SIZE = 17
M.BTN = 44
M.MAX_PAGES = 3
M.TITLE_H = 44
M.NAV_H = 56
M.PAD = 10
M.GAP = 8
M.STRIP_H = 56
M.PLAQUE_H = 56 -- one topic plaque in the left noticeboard (a big icon and the topic name)
M.TILE_ICON = 36 -- the icon on a plaque; 30 on the phone strip
M.STRIP_ICON = 30
M.BANNER_H_TALL = 130 -- the hero banner above a topic page on tall wide screens
M.BANNER_H = 104 -- on medium screens (none on short landscape phones)
M.BANNER_H_NARROW = 96 -- on portrait phones
M.MEDAL = 72 -- the topic medallion on the left of the banner
M.RIBBON_H = 44
M.RIBBON_H_TALL = 52
M.DOT = 10
M.DOT_GAP = 6
M.SEAL = 24 -- the numbered wax seal on a Before and After card
M.TIP_ICON = 22 -- the lightbulb on a tip ribbon
M.TIP_BADGE_W = 48 -- the WHEN / WITH label chip
M.TIP_BADGE_H = 20
M.TIP_PAD = 4
M.TIP_ROW_H = 22 -- one single-line tip row; a row never wraps to more than 2 lines
M.FINDER_SLOT = true -- the "Lost? Tap what confuses you" button (Client/GuideFinder opens from it); reserves L.finder
M.FINDER_H = 48
M.FINDER_W = 130
M.ARROW_W = 30
M.CARD_ASPECT = 1.45
M.WIDE_PANEL = 700

-- The picture a topic wears (plaque, banner medallion) until painted art exists: never a "?".
M.TOPIC_EMOJI = {
	basics = "🃏", firstnight = "🌅", hands = "♠️", scoringmath = "+×", garnishes = "🍯", specials = "✨", stamps = "🔖",
	marks = "🏷️", patrons = "☕", recipes = "📜", counter = "🪙", boss = "👑", tags = "🎟️", controls = "⌨️",
}
function M.topicEmoji(id) return M.TOPIC_EMOJI[id] or "📖" end

local function floor(n) return math.floor(n) end

-- Wrapped line count for a label; 12 percent slack so a real font never wraps more than the estimate.
function M.lines(text, size, w)
	if w <= 0 then return 99 end
	return TextFit.lines(text, size, w / 1.12)
end

function M.textH(text, size, w)
	return M.lines(text, size, w) * (size + 4)
end

-- ===== tip ribbons: a lightbulb and up to two short rows, a WHEN chip ("Best when") and a WITH chip ("Best with") =====
local TIPS_ON = true -- planners drop the extra WITH row (and the tip on non-card cells) when a topic would not fit 3 pages

-- Old reader: the raw lines (kept for callers that want the sentence form).
function M.tipLines(it, withBestWith)
	local out = {}
	local first = it.best or (it.tip and ("Best when: " .. it.tip)) or nil
	if first then out[#out + 1] = first end
	if type(it.bestWith) == "string" and it.bestWith:match("%S") and withBestWith ~= false then out[#out + 1] = it.bestWith end
	return out
end

local function strip(s, lead)
	s = tostring(s)
	local rest = s:match("^" .. lead .. ":?%s*(.*)$")
	rest = rest or s
	return (rest:gsub("^%l", string.upper))
end

-- The rows a ribbon shows: { { tag = "WHEN", text }, { tag = "WITH", text } } (the label words are chips, not part of the text).
function M.tipRows(it, withBestWith)
	local rows = {}
	local first = it.best and strip(it.best, "Best when") or it.tip and strip(it.tip, "Best when") or nil
	if first then rows[#rows + 1] = { tag = "WHEN", text = first } end
	if type(it.bestWith) == "string" and it.bestWith:match("%S") and withBestWith ~= false then rows[#rows + 1] = { tag = "WITH", text = strip(it.bestWith, "Best with") } end
	return rows
end

-- Width a row's text may use inside a ribbon w wide: [pad][bulb][pad][chip][pad] text [pad].
function M.tipTextW(w)
	return w - (M.TIP_PAD + M.TIP_ICON + M.TIP_PAD + M.TIP_BADGE_W + 6 + M.TIP_PAD)
end

-- Exact ribbon geometry in ribbon coordinates (x, y from 0): { h, bulb, rows = { { tag, text, lines, y, h, badge, textRect } } }.
-- Each row is 1 line, or 2 when it needs them; a longer text is cut with "..." (never 3 lines).
function M.tipGeom(it, w, withBestWith)
	local rows = M.tipRows(it, withBestWith)
	if #rows == 0 then return { h = 0, rows = {} } end
	local tw = M.tipTextW(w)
	local out, y = { rows = {} }, M.TIP_PAD
	for _, r in ipairs(rows) do
		local n = math.min(2, M.lines(r.text, M.MIN_TEXT, tw))
		local text = r.text
		if M.lines(text, M.MIN_TEXT, tw) > 2 then text = TextFit.clip(text, tw * 2 / 1.12 - 8 * M.MIN_TEXT * 0.56, M.MIN_TEXT) end
		local h = math.max(M.TIP_ROW_H, n * (M.MIN_TEXT + 4) + 3)
		local bx = M.TIP_PAD + M.TIP_ICON + M.TIP_PAD
		out.rows[#out.rows + 1] = { tag = r.tag, text = text, lines = n, y = y, h = h,
			badge = { x = bx, y = y + floor((h - M.TIP_BADGE_H) / 2), w = M.TIP_BADGE_W, h = M.TIP_BADGE_H },
			textRect = { x = bx + M.TIP_BADGE_W + 6, y = y, w = tw, h = h } }
		y = y + h
	end
	out.h = y + M.TIP_PAD
	out.bulb = { x = M.TIP_PAD, y = floor((out.h - M.TIP_ICON) / 2), w = M.TIP_ICON, h = M.TIP_ICON }
	return out
end

-- Height of the ribbon for an item in a ribbon w wide (0 when the item has no tip).
function M.tipH(it, w, withBestWith)
	return M.tipGeom(it, w, withBestWith).h
end

local function maxTipH(items, w)
	if not TIPS_ON then return 0 end
	local h = 0
	for _, it in ipairs(items) do h = math.max(h, M.tipH(it, w)) end
	return h
end

function M.layout(vw, vh)
	local small = vw < 600 or vh < 500
	local margin = small and 6 or 16
	local pw = math.min(1100, vw - 2 * margin)
	local ph = math.min(820, vh - 2 * margin)
	local L = { vw = vw, vh = vh, panel = { w = pw, h = ph }, pad = M.PAD }
	L.wide = pw >= M.WIDE_PANEL
	L.narrow = pw < 520
	L.title = { x = 0, y = 0, w = pw, h = M.TITLE_H }
	L.nav = { x = 0, y = ph - M.NAV_H, w = pw, h = M.NAV_H }
	local midY, midH = M.TITLE_H, ph - M.TITLE_H - M.NAV_H
	local finder = M.FINDER_SLOT
	local colX, colW, by
	if L.wide then
		local iw = pw >= 1000 and 200 or 170
		local fh = finder and (M.FINDER_H + M.GAP) or 0
		L.index = { x = M.PAD, y = midY + fh, w = iw, h = midH - fh, vertical = true }
		if finder then L.finder = { x = M.PAD, y = midY, w = iw, h = M.FINDER_H } end
		colX = M.PAD + iw + M.GAP
		colW, by = pw - colX - M.PAD, midY
	else
		local fw = finder and (M.FINDER_W + M.GAP) or 0
		L.index = { x = M.PAD + fw, y = midY, w = pw - 2 * M.PAD - fw, h = M.STRIP_H, vertical = false }
		if finder then L.finder = { x = M.PAD, y = midY + floor((M.STRIP_H - M.FINDER_H) / 2), w = M.FINDER_W, h = M.FINDER_H } end
		colX, colW, by = M.PAD, pw - 2 * M.PAD, midY + M.STRIP_H + M.GAP
	end
	if vh >= 560 then
		local bh = L.narrow and M.BANNER_H_NARROW or (vh >= 800 and M.BANNER_H_TALL or M.BANNER_H)
		L.banner = { x = colX, y = by, w = colW, h = bh }
		by = by + bh + M.GAP
	end
	L.body = { x = colX, y = by, w = colW, h = midY + midH - by }
	return L
end

-- Width of one topic tile on the phone strip: icon, one line of label.
function M.stripTileW(label)
	return 8 + M.STRIP_ICON + 6 + math.max(48, floor(TextFit.width(label, M.MIN_TEXT) * 1.12)) + 10
end

-- Topic plaques in INDEX coordinates (x, y from 0 inside L.index): a vertical stack of PLAQUE_H plaques, or a row of strip
-- tiles. Each: { x, y, w, h, icon = rect, label = rect }. The same numbers Client/HowToPlay draws.
function M.indexTiles(L, labels)
	local out, gap = {}, 6
	if L.index.vertical then
		local w = L.index.w - 10 -- room for the scroll bar
		for i, label in ipairs(labels) do
			local y = (i - 1) * (M.PLAQUE_H + gap)
			local lx = 8 + M.TILE_ICON + 8
			out[i] = { x = 0, y = y, w = w, h = M.PLAQUE_H, icon = { x = 8, y = floor((M.PLAQUE_H - M.TILE_ICON) / 2), w = M.TILE_ICON, h = M.TILE_ICON },
				label = { x = lx, y = 0, w = w - lx - 8, h = M.PLAQUE_H } }
		end
	else
		local x, h = 0, M.STRIP_H - 8 -- the strip's scroll bar sits in the last 8 px
		for i, label in ipairs(labels) do
			local w = M.stripTileW(label)
			out[i] = { x = x, y = 0, w = w, h = h, icon = { x = 8, y = floor((h - M.STRIP_ICON) / 2), w = M.STRIP_ICON, h = M.STRIP_ICON },
				label = { x = 8 + M.STRIP_ICON + 6, y = 0, w = w - (8 + M.STRIP_ICON + 6) - 6, h = h } }
			x = x + w + gap
		end
	end
	return out
end

function M.dotsW(n) return n * M.DOT + (n - 1) * M.DOT_GAP end

-- The topic medallion on the left of the banner, in PANEL coordinates (72 px, or less when the banner is shorter).
function M.bannerMedal(b)
	local ms = math.min(M.MEDAL, b.h - 16)
	return { x = b.x + M.PAD, y = b.y + floor((b.h - ms) / 2), w = ms, h = ms }
end

-- Header pieces in PANEL coordinates: the title label, the "Page n of m" text, and with a banner the medallion, the big title
-- ribbon (size = its text size, 20 to 30) and the page dots, all inside the banner. The title band shows the topic name only
-- when there is no banner.
function M.headRects(L, title, nDots)
	local pw, dw = L.panel.w, M.dotsW(math.max(1, nDots))
	local out = { indicator = { x = pw - M.PAD - 116, y = 0, w = 100, h = M.TITLE_H } }
	if L.banner then
		local b = L.banner
		out.title = { x = M.PAD + 4, y = 0, w = out.indicator.x - M.PAD - 4 - 8, h = M.TITLE_H }
		out.medal = M.bannerMedal(b)
		out.dots = { x = b.x + b.w - M.PAD - dw, y = b.y + b.h - M.PAD - M.DOT, w = dw, h = M.DOT }
		local rh = b.h >= 120 and M.RIBBON_H_TALL or M.RIBBON_H
		local rx = out.medal.x + out.medal.w + M.PAD + 6
		local maxW = b.x + b.w - M.PAD - 8 - rx
		-- the largest text that fits: with the "1/2" page count when there is room, else the title alone (the dots show the page)
		local size, rw, count = 20, maxW, false
		local found = false
		for sz = (b.h >= 120 and 30 or 26), 20, -1 do
			for _, withCount in ipairs({ true, false }) do
				local label = title .. ((withCount and nDots > 1) and "  9/9" or "")
				local need = floor(TextFit.width(label, sz) * 1.12) + 24
				if not found and need <= maxW then
					size, rw, count, found = sz, math.max(160, need), withCount and nDots > 1, true
				end
			end
		end
		out.ribbon = { x = rx, y = b.y + floor((b.h - rh) / 2), w = math.min(rw, maxW), h = rh }
		out.ribbonSize = size
		out.ribbonCount = count
	else
		out.dots = { x = out.indicator.x - 8 - dw, y = floor((M.TITLE_H - M.DOT) / 2), w = dw, h = M.DOT }
		out.title = { x = M.PAD + 4, y = 0, w = out.dots.x - 8 - M.PAD - 4, h = M.TITLE_H }
	end
	return out
end

-- The area the "Lost?" finder fills (panel coordinates): the whole panel between the title band and the nav buttons.
function M.finderArea(L)
	return { x = M.PAD, y = L.title.h, w = L.panel.w - 2 * M.PAD, h = L.nav.y - L.title.h }
end

-- Back, Next and Replay tutorial buttons in panel coordinates.
function M.navRects(L)
	local pw = L.panel.w
	local btnW, replayW = L.narrow and 84 or 120, L.narrow and 150 or 190
	local y = L.nav.y + floor((L.nav.h - M.BTN) / 2)
	return {
		back = { x = M.PAD, y = y, w = btnW, h = M.BTN },
		next = { x = pw - M.PAD - btnW, y = y, w = btnW, h = M.BTN },
		replay = { x = pw - M.PAD - btnW - M.GAP - replayW, y = y, w = replayW, h = M.BTN },
	}
end

-- Width of one topic button on the strip (the vertical list uses the full index width).
function M.stripButtonW(label)
	return math.max(72, floor(TextFit.width(label, M.MIN_TEXT) * 1.12) + 28)
end

local function chooseBest(candidates)
	local best
	for _, c in ipairs(candidates) do
		if c.pages <= M.MAX_PAGES then return c end
		if not best or c.perPage > best.perPage then best = c end
	end
	return best
end

local function finish(c, L, n)
	c.rows = c.rows or math.max(1, floor((L.body.h + M.GAP) / (c.cellH + M.GAP)))
	c.perPage = c.cols * c.rows
	c.pages = math.max(1, math.ceil(n / c.perPage))
	c.cellW = c.cellW or floor((L.body.w - M.GAP * (c.cols - 1)) / c.cols)
	c.valid = c.cellH <= L.body.h
	return c
end

-- Position of cell i (1 based) on a page: { x, y, w, h }.
function M.cellRect(c, i)
	local col = (i - 1) % c.cols
	local row = floor((i - 1) / c.cols)
	return { x = col * (c.cellW + M.GAP), y = row * (c.cellH + M.GAP), w = c.cellW, h = c.cellH }
end

-- ===== Before / After rows (Garnishes, Specials, Stamps) =====
-- cell: [before card] [arrow] [after card] | name, one line, "Best when:" line
local CARD_H_VARIANTS = { 112, 100, 88, 78, 68, 60 }

function M.pairMetrics(cardH, cellW)
	local cardW = floor(cardH / M.CARD_ASPECT)
	local pictW = M.PAD + cardW + M.ARROW_W + cardW + M.PAD
	return { cardH = cardH, cardW = cardW, pictW = pictW, textX = pictW, textW = cellW - pictW - M.PAD }
end

-- Before/After cells: the name, line and cards sit in the main block; the tip ribbon runs the full cell width along the bottom.
-- When a topic cannot fit 3 pages that way (short landscape windows), a second kind of variant tucks the ribbon into the text
-- column of a one column cell (m.sideTipH). The WITH row is dropped, never the WHEN row, when even that does not fit.
local function pairText(m, items, nameLead)
	local h = 0
	for _, it in ipairs(items) do
		local t = math.max(M.SEAL, M.textH(it.name, M.NAME_SIZE, m.textW - M.SEAL - 4)) + M.textH(it.line, M.MIN_TEXT, m.textW) + 8
		if t > h then h = t end
	end
	return h
end

local function planPairs(L, items)
	local below, side = {}, {}
	for _, ch in ipairs(CARD_H_VARIANTS) do
		for _, cols in ipairs(L.narrow and { 1 } or { 2, 1 }) do
			local cellW = floor((L.body.w - M.GAP * (cols - 1)) / cols)
			local m = M.pairMetrics(ch, cellW)
			if m.textW >= 120 then
				local tipH = 0
				for _, it in ipairs(items) do tipH = math.max(tipH, M.tipH(it, cellW - 2 * M.PAD, TIPS_ON)) end
				m.tipH = tipH
				m.mainH = math.max(m.cardH + 12, pairText(m, items) + 10)
				below[#below + 1] = finish({ cols = cols, cellW = cellW, cellH = m.mainH + (tipH > 0 and tipH + 6 or 0), m = m }, L, #items)
			end
		end
		do -- the ribbon in the text column of a one column cell
			local cellW = L.body.w
			local m = M.pairMetrics(ch, cellW)
			if m.textW >= 200 then
				local tipH = 0
				for _, it in ipairs(items) do tipH = math.max(tipH, M.tipH(it, m.textW, TIPS_ON)) end
				m.tipH, m.sideTipH = 0, tipH
				local nameRow = 0
				for _, it in ipairs(items) do nameRow = math.max(nameRow, math.max(M.SEAL, M.textH(it.name, M.NAME_SIZE, m.textW - M.SEAL - 4)) + 4 + M.textH(it.line, M.MIN_TEXT, m.textW)) end
				m.mainH = math.max(m.cardH + 12, nameRow + (tipH > 0 and tipH + 4 or 0) + 6)
				side[#side + 1] = finish({ cols = 1, cellW = cellW, cellH = m.mainH, m = m }, L, #items)
			end
		end
	end
	for _, c in ipairs(side) do below[#below + 1] = c end
	return chooseBest(below)
end

-- ===== Picture + text rows (Recipes, The Counter) =====
local PIC_VARIANTS = { 88, 76, 64, 52 }

local function planList(L, items)
	local tries = {}
	for _, pic in ipairs(PIC_VARIANTS) do
		for _, cols in ipairs(L.narrow and { 1 } or { 2, 1 }) do
			local cellW = floor((L.body.w - M.GAP * (cols - 1)) / cols)
			local textX = pic + 2 * M.PAD
			local textW = cellW - textX - M.PAD
			if textW >= 120 then
				local h = 0
				for _, it in ipairs(items) do
					local t = M.textH(it.name, M.NAME_SIZE, textW) + M.textH(it.line, M.MIN_TEXT, textW) + 8
					if t > h then h = t end
				end
				local tipH = maxTipH(items, cellW - 2 * M.PAD)
				tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = math.max(pic + 12, h + 10) + (tipH > 0 and tipH + 6 or 0),
					m = { pic = pic, textX = textX, textW = textW, tipH = tipH, mainH = math.max(pic + 12, h + 10) } }, L, #items)
			end
		end
	end
	return chooseBest(tries)
end

-- ===== Rule tiles (Basics) =====
local ICON_VARIANTS = { 76, 64, 52, 44 }

local function planTiles(L, items)
	local tries = {}
	for _, icon in ipairs(ICON_VARIANTS) do
		for _, cols in ipairs(L.narrow and { 2 } or { 3, 2 }) do
			local cellW = floor((L.body.w - M.GAP * (cols - 1)) / cols)
			local textW = cellW - 2 * M.PAD
			local h = 0
			for _, it in ipairs(items) do
				local t = M.textH(it.title, M.NAME_SIZE, textW) + M.textH(it.text, M.MIN_TEXT, textW)
				if t > h then h = t end
			end
			local tipH = maxTipH(items, textW)
			tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = 8 + icon + 4 + h + 10 + (tipH > 0 and tipH + 6 or 0),
				m = { icon = icon, textW = textW, tipH = tipH, textH = h } }, L, #items)
		end
	end
	return chooseBest(tries)
end

-- ===== Hand rankings: five mini cards, name and Chips x Mult =====
local HAND_CARD_H = { 80, 68, 60, 54 }

function M.handMetrics(cardH, cellW, count)
	local cardW = floor(cardH / M.CARD_ASPECT)
	local gap = 3
	local cardsW = count * cardW + (count - 1) * gap
	return { cardH = cardH, cardW = cardW, gap = gap, cardsW = cardsW, textX = M.PAD + cardsW + M.PAD, textW = cellW - (M.PAD + cardsW + M.PAD) - M.PAD }
end

local function planHands(L, items)
	local count = 5
	for _, it in ipairs(items) do if #it.cards > count then count = #it.cards end end
	local tries = {}
	for _, ch in ipairs(HAND_CARD_H) do
		for _, cols in ipairs(L.narrow and { 1 } or { 2, 1 }) do
			local cellW = floor((L.body.w - M.GAP * (cols - 1)) / cols)
			local m = M.handMetrics(ch, cellW, count)
			if m.textW >= 96 then
				local h = 0
				for _, it in ipairs(items) do
					local t = M.textH(it.name, M.NAME_SIZE, m.textW) + M.textH(it.score, M.MIN_TEXT, m.textW)
					if t > h then h = t end
				end
				m.tipH = maxTipH(items, cellW - 2 * M.PAD)
				m.mainH = math.max(ch + 8, h + 8)
				tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = m.mainH + (m.tipH > 0 and m.tipH + 6 or 0), m = m }, L, #items)
			end
		end
	end
	return chooseBest(tries)
end

-- ===== Controls: two columns of key caps (Keyboard / Gamepad), items are row pairs =====
local KEY_ROW_H = { 52, 46 }
local COL_HEAD_H = 34

local function planKeys(L, items)
	local tries = {}
	for _, rh in ipairs(KEY_ROW_H) do
		local colW = floor((L.body.w - M.GAP) / 2)
		local rows = math.max(1, floor((L.body.h - COL_HEAD_H - M.GAP) / rh))
		local c = { cols = 1, rows = rows, cellW = L.body.w, cellH = rh, perPage = rows,
			pages = math.max(1, math.ceil(#items / rows)), valid = true,
			m = { colW = colW, head = COL_HEAD_H, capH = rh - 8, rowH = rh } }
		tries[#tries + 1] = c
	end
	return chooseBest(tries)
end

-- Width of one key cap for its label (at least as wide as it is tall).
function M.capW(label, capH)
	return math.max(capH, floor(TextFit.width(label, M.MIN_TEXT) * 1.12) + 20)
end

-- The caps one Controls row draws in a column colW wide: extra caps are dropped (never the first) when they would take more
-- than half the column, so the label keeps room. -> { caps = { { text, x, w } }, capsW, labelX, labelW }
function M.keyRow(row, colW, capH)
	local caps, x = {}, 0
	for i, text in ipairs(row.caps) do
		local w = M.capW(text, capH)
		if i > 1 and x + 4 + w > colW * 0.5 then break end
		if i > 1 then x = x + 4 end
		caps[#caps + 1] = { text = text, x = x, w = w }
		x = x + w
	end
	return { caps = caps, capsW = x, labelX = x + M.PAD, labelW = colW - x - M.PAD }
end

-- ===== Single picture pages =====
local function planScene(L, items)
	return { cols = 1, rows = 1, perPage = 1, pages = #items, cellW = L.body.w, cellH = L.body.h, valid = true, m = {} }
end

local PLANNERS = {
	pairs = planPairs, list = planList, tiles = planTiles, hands = planHands, keys = planKeys,
	patrons = planScene, boss = planScene, tags = planScene,
}

-- Where a cell's tip ribbon goes (tiles, lists, hands): along the bottom of the cell. nil when the plan carries no tips.
function M.tipRect(c, cellH)
	if not c.m.tipH or c.m.tipH <= 0 then return nil end
	return { x = M.PAD, y = (cellH or c.cellH) - c.m.tipH - 6, w = c.cellW - 2 * M.PAD, h = c.m.tipH }
end

function M.plan(kind, L, items)
	local f = PLANNERS[kind]
	if not f then return nil end
	TIPS_ON = true
	local c = f(L, items)
	if c and (c.pages > M.MAX_PAGES or not c.valid) then -- too tall with tips: plan again without the extras (cards keep their Best when line)
		TIPS_ON = false
		c = f(L, items)
	end
	if c then c.m.tips = TIPS_ON end
	TIPS_ON = true
	return c
end

-- Rects for the picture pages; all inside the body (x, y from 0).
function M.scene(kind, L, data)
	local bw, bh = L.body.w, L.body.h
	local G = M.GAP
	if kind == "patrons" then
		local n = data.seats or 5
		local seatW = math.min(120, floor((bw - (n - 1) * G) / n))
		local seatH = math.min(floor(seatW * 1.3), floor(bh * 0.38))
		seatW = math.min(seatW, floor(seatH / 1.1))
		local rowsTop = seatH + 14
		local rem = bh - rowsTop
		local tipH = data.tip and M.tipH(data, bw) or 0
		local reserve = (tipH > 0 and rem - tipH - G >= 3 * 40 + 2 * G) and (tipH + G) or 0
		local rowH = math.max(40, math.min(64, floor((rem - reserve - 2 * G) / 3)))
		local out = { seatW = seatW, seatH = seatH, seats = {}, rows = {} }
		if reserve > 0 then out.tip = { x = 0, y = bh - tipH, w = bw, h = tipH } end
		local startX = floor((bw - (n * seatW + (n - 1) * G)) / 2)
		for i = 1, n do out.seats[i] = { x = startX + (i - 1) * (seatW + G), y = 0, w = seatW, h = seatH } end
		local pillW = 84
		for i = 1, 3 do
			local y = rowsTop + (i - 1) * (rowH + G)
			out.rows[i] = { y = y, h = rowH, pill = { x = 0, y = y + floor((rowH - 34) / 2), w = pillW, h = 34 },
				text = { x = pillW + M.PAD, y = y, w = bw - pillW - M.PAD, h = rowH } }
		end
		return out
	elseif kind == "boss" then
		local out
		if bw < 560 then
			local ps = math.min(floor(bw * 0.62), floor(bh * 0.46))
			out = { stacked = true, portrait = { x = floor((bw - ps) / 2), y = 0, w = ps, h = ps },
				text = { x = 0, y = ps + 12, w = bw, h = bh - ps - 12 } }
		else
			local ps = math.min(bh, floor(bw * 0.4), 320)
			out = { stacked = false, portrait = { x = 0, y = floor((bh - ps) / 2), w = ps, h = ps },
				text = { x = ps + 18, y = 0, w = bw - ps - 18, h = bh } }
		end
		-- the tip ribbon sits at the bottom of the text block, only when the text above it still fits
		local t = out.text
		local tipH = data.tip and M.tipH(data, t.w) or 0
		local need = M.textH(data.boss.name, 20, t.w) + M.textH(data.boss.rule, M.MIN_TEXT, t.w) + M.textH(data.line, M.MIN_TEXT, t.w) + 24
		if tipH > 0 and need + tipH + 8 <= t.h then out.tip = { x = t.x, y = t.y + t.h - tipH, w = t.w, h = tipH } end
		return out
	elseif kind == "tags" then
		local btnH, btnW = M.BTN + 6, math.min(170, floor(bw * 0.4))
		local plate = math.min(88, floor(bw * 0.22), floor(bh * 0.26))
		local arrowW = 44
		local topH = math.max(btnH, plate)
		local total = btnW + arrowW + plate + 2 * G
		local x0 = floor((bw - total) / 2)
		local out = {
			skip = { x = x0, y = floor((topH - btnH) / 2), w = btnW, h = btnH },
			arrow = { x = x0 + btnW + G, y = floor((topH - 36) / 2), w = arrowW, h = 36 },
			plate = { x = x0 + btnW + G + arrowW + G, y = floor((topH - plate) / 2), w = plate, h = plate },
			rows = {},
		}
		local y = topH + 12
		out.caption = { x = 0, y = y, w = bw, h = M.textH(data.caption or "", M.MIN_TEXT, bw) }
		y = y + out.caption.h + 10
		local iconW = 40
		for i, row in ipairs(data.tags or {}) do
			local tw = bw - iconW - M.PAD
			local h = math.max(44, M.textH(row.name, M.NAME_SIZE, tw) + M.textH(row.short, M.MIN_TEXT, tw) + 6)
			out.rows[i] = { x = 0, y = y, w = bw, h = h, icon = { x = 4, y = floor((h - iconW) / 2), w = iconW, h = iconW },
				text = { x = iconW + M.PAD, y = 2, w = tw, h = h - 4 } }
			y = y + h + 6
		end
		out.bottom = y
		local tipH = data.tip and M.tipH(data, bw) or 0
		if tipH > 0 and y + tipH <= bh then out.tip = { x = 0, y = y, w = bw, h = tipH }; out.bottom = y + tipH end
		return out
	end
	return nil
end

return M
