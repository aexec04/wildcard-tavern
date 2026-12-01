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
M.STRIP_H = 52
M.ARROW_W = 30
M.CARD_ASPECT = 1.45
M.WIDE_PANEL = 700

local function floor(n) return math.floor(n) end

-- Wrapped line count for a label; 12 percent slack so a real font never wraps more than the estimate.
function M.lines(text, size, w)
	if w <= 0 then return 99 end
	return TextFit.lines(text, size, w / 1.12)
end

function M.textH(text, size, w)
	return M.lines(text, size, w) * (size + 4)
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
	if L.wide then
		local iw = pw >= 1000 and 200 or 170
		L.index = { x = M.PAD, y = midY, w = iw, h = midH, vertical = true }
		local bx = M.PAD + iw + M.GAP
		L.body = { x = bx, y = midY, w = pw - bx - M.PAD, h = midH }
	else
		L.index = { x = M.PAD, y = midY, w = pw - 2 * M.PAD, h = M.STRIP_H, vertical = false }
		local by = midY + M.STRIP_H + M.GAP
		L.body = { x = M.PAD, y = by, w = pw - 2 * M.PAD, h = midY + midH - by }
	end
	return L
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

local function pairCellH(m, items)
	local h = 0
	for _, it in ipairs(items) do
		local t = M.textH(it.name, M.NAME_SIZE, m.textW) + M.textH(it.line, M.MIN_TEXT, m.textW) + M.textH(it.best, M.MIN_TEXT, m.textW) + 8
		if t > h then h = t end
	end
	return math.max(m.cardH + 12, h + 10)
end

local function planPairs(L, items)
	local tries = {}
	for _, ch in ipairs(CARD_H_VARIANTS) do
		for _, cols in ipairs(L.narrow and { 1 } or { 2, 1 }) do
			local cellW = floor((L.body.w - M.GAP * (cols - 1)) / cols)
			local m = M.pairMetrics(ch, cellW)
			if m.textW >= 120 then
				tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = pairCellH(m, items), m = m }, L, #items)
			end
		end
	end
	return chooseBest(tries)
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
				tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = math.max(pic + 12, h + 10),
					m = { pic = pic, textX = textX, textW = textW } }, L, #items)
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
			tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = 8 + icon + 4 + h + 10, m = { icon = icon, textW = textW } }, L, #items)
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
				tries[#tries + 1] = finish({ cols = cols, cellW = cellW, cellH = math.max(ch + 8, h + 8), m = m }, L, #items)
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

function M.plan(kind, L, items)
	local f = PLANNERS[kind]
	if not f then return nil end
	return f(L, items)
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
		local rowH = math.max(40, math.min(64, floor((rem - 2 * G) / 3)))
		local out = { seatW = seatW, seatH = seatH, seats = {}, rows = {} }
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
		if bw < 560 then
			local ps = math.min(floor(bw * 0.62), floor(bh * 0.46))
			return { stacked = true, portrait = { x = floor((bw - ps) / 2), y = 0, w = ps, h = ps },
				text = { x = 0, y = ps + 12, w = bw, h = bh - ps - 12 } }
		end
		local ps = math.min(bh, floor(bw * 0.4), 320)
		return { stacked = false, portrait = { x = 0, y = floor((bh - ps) / 2), w = ps, h = ps },
			text = { x = ps + 18, y = 0, w = bw - ps - 18, h = bh } }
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
		return out
	end
	return nil
end

return M
