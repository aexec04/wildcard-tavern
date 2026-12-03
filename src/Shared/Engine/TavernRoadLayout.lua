--[[
	Shared/Engine/TavernRoadLayout.lua
	The kid-first "Tavern Road" view of the Tavern Map: ONE gentle S shaped road with exactly the 8 Nights as big stops.
	Pure numbers (tested at 390x844, 844x390, 1280x720 and 1920x1080); Client/TavernRoadView builds the live UI from these same
	functions, so a test that passes here is the layout the player sees. Presentation only: nothing here touches a run, a route,
	a save or the server.

	compute(w, h) -> {
	  w, h, portrait, margin, body (text size, >= 15), titleSize, nameSize, lineH
	  bar, title, night, more, close          top bar rects (more and close are >= 44 px tap targets)
	  stops[1..8] = { cx, cy, r, rect }       rect is the square tap target around the circle (>= 72 px)
	  road = { { x, y }, ... }                points along the S curve, drawn as short rotated pieces; roadWidth
	  card, cardPic, cardName, cardTarget, cardChip, cardText   the one friendly card for the selected stop
	  area                                    the rect the stops live in; stopSize (circle diameter, >= 72)
	}
	place(L, current, nextStop, names) -> { marker = { rect, side }, current = { rect, side }, nextStop = { rect, side } }
	  where each entry is nil when there is no such stop; rects never touch a stop circle, the bar, the card, the screen edge or each other
	stopStates(state) -> { "done" | "current" | "locked" } x 8      clearedCount(state)    nightText(state)
	cardSentence(...)   commas(n)   lineCount(text, size, width)   estimateWidth(text, size)
]]

local M = {}

M.STOPS = 8
M.MIN_STOP = 72
M.MIN_TAP = 44
M.MIN_TEXT = 15
M.GAP = 8 -- clear space between two stop circles
M.LABEL_GAP = 8 -- clear space between a label (or the arrow) and a stop circle or its lock, check or crown badge
M.activeGap = M.LABEL_GAP
M.BADGE_R, M.BADGE_OFF = 16, 0.33 -- the round badge (30 px and a 2 px edge) rides at 0.33 of the stop size right of centre, below it (lock, check) or above it (crown)
M.TITLE = "The Tavern Road"
M.MORE_TEXT = "More"
M.SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }
M.MARKER_TEXT = "You are here"
M.GO_TAB = 44 -- the left-edge Go tab the road must clear
M.EDGE = 24 -- clear space between a stop's glow and the screen edge
M.GLOW = 1.38 -- the current stop's glow is this many times the circle
M.BOUNCE = 6 -- the You are here arrow bobs this far toward its stop

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function floor(v) return math.floor(v + 1e-9) end
local function rect(x, y, w, h) return { x = floor(x), y = floor(y), w = floor(w), h = floor(h) } end

-- A cautious width of bold Gotham text (real glyphs are about 0.52 of the size; this stays above that).
function M.estimateWidth(text, size)
	return math.ceil(#tostring(text) * size * 0.56)
end

-- How many lines a wrapped label of this width needs (greedy word wrap on the estimate above).
function M.lineCount(text, size, width)
	local lines, cur = 1, 0
	local space = M.estimateWidth(" ", size)
	for word in tostring(text):gmatch("%S+") do
		local ww = M.estimateWidth(word, size)
		if cur == 0 then
			cur = ww
		elseif cur + space + ww <= width then
			cur = cur + space + ww
		else
			lines = lines + 1
			cur = ww
		end
		while cur > width and width > 0 do -- one word wider than the label breaks anyway
			lines = lines + 1
			cur = cur - width
		end
	end
	return lines
end

-- 1001 -> "1,001"
function M.commas(n)
	local s = tostring(floor(tonumber(n) or 0))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- ===== Run progress (read only) =====

-- How many Nights of THIS run are finished (0..8): the Nights before the current one, the current one once its last round is won,
-- all 8 once the run is won. (The profile wide clearedNightIds list is for rewards, not for where this run stands.)
function M.clearedCount(state)
	if type(state) ~= "table" then return 0 end
	local night = floor(tonumber(state.night) or 1)
	local n = night - 1
	if state.wonRun then
		n = M.STOPS
	elseif state.roundOver and not state.runOver and type(state.config) == "table" and state.round == state.config.roundsPerNight then
		n = night
	end
	return clamp(n, 0, M.STOPS)
end

function M.stopStates(state)
	local done = M.clearedCount(state)
	local out = {}
	for i = 1, M.STOPS do
		out[i] = (i <= done) and "done" or (i == done + 1 and "current" or "locked")
	end
	return out
end

-- The stop the player is standing on (nil when all 8 are finished).
function M.currentStop(state)
	local done = M.clearedCount(state)
	return done < M.STOPS and done + 1 or nil
end

-- "Night 3 of 8"; past Night 8 (Endless) it says so plainly.
function M.nightText(state)
	local night = type(state) == "table" and floor(tonumber(state.night) or 1) or 1
	if night > M.STOPS then return string.format("Night %d, endless", night) end
	local cur = M.currentStop(state)
	return string.format("Night %d of %d", cur or M.STOPS, M.STOPS)
end

-- One plain sentence for the card of a stop.
function M.cardSentence(stopState, description, isLast)
	if stopState == "locked" then
		return "Locked. Finish the Nights before this one first."
	end
	if stopState == "done" then
		return "You finished this Night. Well done!"
	end
	if isLast then
		return "The very last Night. Win here and the tavern is yours!"
	end
	return description or ""
end

-- a rect given in screen coordinates, as a rect inside `outer` (for children of a frame placed at outer)
function M.within(outer, r)
	return { x = r.x - outer.x, y = r.y - outer.y, w = r.w, h = r.h }
end

-- The stop the card shows when the map opens (and whenever the player moves on): the current Night, the last one when all are done.
function M.defaultSelection(state)
	return M.currentStop(state) or M.STOPS
end

-- Everything the card says for one stop (all text, never empty): { name, target = "Target 1,001" | "", sentence }
function M.cardContent(state, i, name, description, target)
	local states = M.stopStates(state)
	return {
		name = name or ("Night " .. i),
		target = target and ("Target " .. M.commas(target)) or "",
		sentence = M.cardSentence(states[i], description, i == M.STOPS),
	}
end

-- ===== Layout =====

local function textSizes(w, h)
	local m = math.min(w, h)
	if m >= 1000 then return 20, 24, 22 end
	if m >= 700 then return 17, 21, 19 end
	return 15, 18, 17
end

-- the S curve: stop k (1..8, may be fractional) in 0..1 along the road and -1..1 across it
local function curve(k)
	local t = (k - 1) / (M.STOPS - 1)
	return t, math.sin(2 * math.pi * t)
end

function M.compute(w, h)
	w, h = floor(w), floor(h)
	local portrait = h > w
	local body, titleSize, nameSize = textSizes(w, h)
	local lineH = body + 4
	local margin = math.min(w, h) < 500 and 12 or 16
	local L = { w = w, h = h, portrait = portrait, margin = margin, body = body, titleSize = titleSize, nameSize = nameSize, lineH = lineH }

	-- top bar: title, Night text, More, close
	local stacked = w < 600
	local barH = stacked and 56 or clamp(floor(h * 0.075), 48, 72)
	local closeSize = clamp(barH - 8, M.MIN_TAP, 56)
	L.bar = rect(0, 0, w, barH)
	L.close = rect(w - margin - closeSize, (barH - closeSize) / 2, closeSize, closeSize)
	local moreW = math.max(M.MIN_TAP + 8, M.estimateWidth(M.MORE_TEXT, body) + 20)
	L.more = rect(L.close.x - 6 - moreW, (barH - M.MIN_TAP) / 2, moreW, M.MIN_TAP)
	local titleW = M.estimateWidth(M.TITLE, titleSize) + 6
	local nightW = M.estimateWidth("Night 8 of 8", body) + 6
	if stacked then
		L.title = rect(margin, 6, math.min(titleW, L.more.x - margin - 6), titleSize + 6)
		L.night = rect(margin, 6 + titleSize + 6, math.min(nightW, L.more.x - margin - 6), body + 6)
	else
		L.title = rect(margin, (barH - (titleSize + 6)) / 2, titleW, titleSize + 6)
		local nx = L.title.x + L.title.w + 16
		L.night = rect(nx, (barH - (body + 6)) / 2, math.min(nightW + 24, L.more.x - 8 - nx), body + 6)
	end

	-- the card at the bottom: picture, name, Target, one sentence
	local pad = 6
	local cardW = w - 2 * margin
	if not portrait then cardW = math.min(cardW, clamp(floor(w * 0.62), 560, 900)) end
	local nameLine = nameSize + 6
	local inline = false
	local picGuess = 72
	local textW = cardW - pad * 3 - picGuess
	if textW >= 440 then inline = true end
	local sentenceLines = inline and 2 or 4
	local rows = inline and (nameLine + 4 + sentenceLines * lineH) or (nameLine + 2 + lineH + 2 + sentenceLines * lineH)
	local cardH = math.max(pad * 2 + rows, picGuess + pad * 2)
	local pic = inline and clamp(cardH - pad * 2, 64, 120) or 72
	textW = cardW - pad * 3 - pic
	local cx0 = floor((w - cardW) / 2)
	local cy0 = h - margin - cardH
	L.card = rect(cx0, cy0, cardW, cardH)
	L.cardPic = rect(cx0 + pad, cy0 + (cardH - pic) / 2, pic, pic)
	local tx = cx0 + pad * 2 + pic
	local ty = cy0 + (cardH - rows) / 2
	L.cardInline = inline
	if inline then
		local targetW = M.estimateWidth("Target 1,000,000", body) + 30
		L.cardName = rect(tx, ty, textW - targetW - 8, nameLine)
		L.cardChip = rect(tx + textW - targetW, ty + (nameLine - 22) / 2, 22, 22)
		L.cardTarget = rect(tx + textW - targetW + 28, ty, targetW - 28, nameLine)
		L.cardText = rect(tx, ty + nameLine + 4, textW, sentenceLines * lineH)
	else
		L.cardName = rect(tx, ty, textW, nameLine)
		L.cardChip = rect(tx, ty + nameLine + 2 + (lineH - 20) / 2, 20, 20)
		L.cardTarget = rect(tx + 26, ty + nameLine + 2, textW - 26, lineH)
		L.cardText = rect(tx, ty + nameLine + 2 + lineH + 2, textW, sentenceLines * lineH)
	end
	L.sentenceLines = sentenceLines

	-- the road area
	local area = rect(margin, barH + 8, w - 2 * margin, L.card.y - 8 - (barH + 8))
	L.area = area

	-- the stops on a gentle S: biggest circle (72 up to 128) whose neighbours keep a clear gap
	local dMax = clamp(floor(math.min(w, h) * 0.14), M.MIN_STOP, 128)
	local best
	for d = dMax, M.MIN_STOP, -2 do
		local ov = math.ceil(d * (M.GLOW - 1) / 2) -- how far the glow reaches past the circle
		local ax = M.GO_TAB + M.EDGE + ov
		local ay = L.bar.h + 4 + ov
		local a = rect(ax, ay, (w - M.EDGE - ov) - ax, (L.card.y - 6 - ov) - ay)
		local pts = {}
		local ok = true
		if portrait then
			local spacing = (a.h - d) / (M.STOPS - 1)
			local ampMax = (a.w - d) / 2
			-- gentle first (labels need room on the far side of each stop); a short tall window sways wider until neighbours keep their gap
			-- the sine S puts two stops side by side near each bend, so the last resorts zigzag: every stop on the other side of the road
			local tries = { { math.min(ampMax, a.w * 0.14) }, { math.min(ampMax, a.w * 0.2) }, { math.min(ampMax, a.w * 0.28) }, { ampMax },
				{ ampMax * 0.5, true }, { ampMax * 0.75, true }, { ampMax, true } }
			for _, try in ipairs(tries) do
				local amp, zig = try[1], try[2]
				pts = {}
				for i = 1, M.STOPS do
					local t, s = curve(i)
					if zig then s = (i % 2 == 0) and 1 or -1 end
					pts[i] = { x = a.x + a.w / 2 + amp * s, y = a.y + a.h - d / 2 - (i - 1) * spacing }
				end
				ok = true
				for i = 1, M.STOPS - 1 do
					local dx, dy = pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y
					if math.sqrt(dx * dx + dy * dy) < d + M.GAP then ok = false end
				end
				if ok then break end
			end
		else
			local spacing = (a.w - d) / (M.STOPS - 1)
			local amp = math.min((a.h - d) / 2, a.h * 0.12)
			for i = 1, M.STOPS do
				local t, s = curve(i)
				pts[i] = { x = a.x + d / 2 + (i - 1) * spacing, y = a.y + a.h / 2 - amp * s }
			end
			for i = 1, M.STOPS - 1 do
				local dx, dy = pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y
				if math.sqrt(dx * dx + dy * dy) < d + M.GAP then ok = false end
			end
		end
		if ok or d == M.MIN_STOP then
			best = { d = d, pts = pts, area = a }
			break
		end
	end
	local d = best.d
	L.area = best.area
	L.stopSize = d
	L.stops = {}
	for i = 1, M.STOPS do
		local p = best.pts[i]
		L.stops[i] = { cx = floor(p.x), cy = floor(p.y), r = d / 2, rect = rect(p.x - d / 2, p.y - d / 2, d, d) }
	end

	-- road points: smooth between the stops (cosine ease along the cross axis keeps it an S)
	L.road = {}
	local per = 6
	for i = 1, M.STOPS - 1 do
		local a, b = L.stops[i], L.stops[i + 1]
		for k = 0, per - 1 do
			local u = k / per
			local e = (1 - math.cos(math.pi * u)) / 2
			local along = u
			local x, y
			if portrait then
				y = a.cy + (b.cy - a.cy) * along
				x = a.cx + (b.cx - a.cx) * e
			else
				x = a.cx + (b.cx - a.cx) * along
				y = a.cy + (b.cy - a.cy) * e
			end
			L.road[#L.road + 1] = { x = x, y = y }
		end
	end
	local last = L.stops[M.STOPS]
	L.road[#L.road + 1] = { x = last.cx, y = last.cy }
	L.roadWidth = clamp(floor(d * 0.26), 14, 30)
	return L
end

-- ===== Labels and the You are here arrow =====

local function overlaps(a, b, pad)
	pad = pad or 0
	return a.x < b.x + b.w + pad and b.x < a.x + a.w + pad and a.y < b.y + b.h + pad and b.y < a.y + a.h + pad
end

local function inflate(r, p)
	return { x = r.x - p, y = r.y - p, w = r.w + 2 * p, h = r.h + 2 * p }
end

local function within(r, b)
	return r.x >= b.x and r.y >= b.y and r.x + r.w <= b.x + b.w and r.y + r.h <= b.y + b.h
end

-- the size of the "You are here" pill with its arrow, per side
function M.markerSize(L, side)
	local pillW = M.estimateWidth(M.MARKER_TEXT, L.body) + 14
	local pillH = L.body + 10
	local arrow = 10
	if side == "above" or side == "below" then return pillW, pillH + arrow, pillW, pillH, arrow end
	return pillW + arrow, pillH, pillW, pillH, arrow
end

local function candidates(L, stop, w, h, order, gap)
	gap = gap or M.activeGap
	local out = {}
	local b = L.bounds
	for _, side in ipairs(order) do
		local shifts = { 0, -(h / 2 + 2), h / 2 + 2, -(h + 4), h + 4 } -- along the side: centred first, then slid up or down (left, right: sideways)
		for _, sh in ipairs(shifts) do
			local x, y
			if side == "above" then x, y = stop.cx - w / 2 + sh, stop.cy - stop.r - gap - h
			elseif side == "below" then x, y = stop.cx - w / 2 + sh, stop.cy + stop.r + gap
			elseif side == "right" then x, y = stop.cx + stop.r + gap, stop.cy - h / 2 + sh
			else x, y = stop.cx - stop.r - gap - w, stop.cy - h / 2 + sh end
			if side == "above" or side == "below" then x = clamp(x, b.x, b.x + b.w - w) end
			out[#out + 1] = { side = side, rect = rect(x, y, w, h) }
		end
	end
	return out
end

-- Pick spots for the arrow, the current stop's name and the next stop's name. names = { [i] = "text" }.
local function placeWith(L, current, nextStop, names)
	names = names or {}
	local bx = L.margin
	local bnd = { x = bx, y = L.bar.h + 4, w = L.w - L.margin - bx, h = L.card.y - 4 - (L.bar.h + 4) }
	L.bounds = bnd
	local blocked = {}
	for i = 1, M.STOPS do blocked[#blocked + 1] = inflate(L.stops[i].rect, 4) end
	-- a circle is not its square: only the circle blocks, so shrink the square test to the circle's inner box plus the pad
	local function free(r, extra, base, clear)
		clear = clear or M.activeGap -- the arrow (clear 4) points at its stop and bobs toward it; every name keeps 8
		if not within(base or r, bnd) then return false end
		for i = 1, M.STOPS do
			local s = L.stops[i]
			-- nearest point of the rect to the circle centre
			local nx = clamp(s.cx, r.x, r.x + r.w)
			local ny = clamp(s.cy, r.y, r.y + r.h)
			local dx, dy = nx - s.cx, ny - s.cy
			if dx * dx + dy * dy < (s.r + clear) * (s.r + clear) then return false end
			-- the lock, check and crown badge hang off the circle's lower and upper right: a label keeps clear of them too
			for _, sy in ipairs((i == current or M.activeGap < M.LABEL_GAP) and {} or { 1, -1 }) do -- the current stop wears no badge
				local bx2, by2 = s.cx + M.BADGE_OFF * 2 * s.r, s.cy + sy * M.BADGE_OFF * 2 * s.r
				local mx, my = clamp(bx2, r.x, r.x + r.w), clamp(by2, r.y, r.y + r.h)
				local ex, ey = mx - bx2, my - by2
				if ex * ex + ey * ey < (M.BADGE_R + 4) * (M.BADGE_R + 4) then return false end
			end
		end
		for _, o in ipairs(extra) do
			if overlaps(r, o, 8) then return false end
		end
		return true
	end
	local function nameCands(idx, marker)
		local text = names[idx]
		if not idx or not text then return {} end
		local stop = L.stops[idx]
		local maxW = L.portrait and 150 or (L.w >= 1000 and 260 or 200)
		local one = M.estimateWidth(text, L.body) + 28 -- room for the word gaps the estimate rounds up
		local widths = { math.min(one, maxW) }
		if widths[1] > 100 then widths[2] = math.max(100, floor(widths[1] * 0.7)) end
		widths[#widths + 1] = 104 -- the narrowest, for the gap between two neighbouring stops -- a narrower, taller label squeezes into tighter spots
		local order = L.portrait and { "right", "left", "below", "above" } or { "below", "above", "right", "left" }
		local list = {}
		for _, wd in ipairs(widths) do
			local lines = M.lineCount(text, L.body, wd - 16)
			local ht = lines * L.lineH + 8
			local side = {}
			for _, c in ipairs(candidates(L, stop, wd, ht, order)) do
				side[#side + 1] = { rect = c.rect, side = c.side, lines = lines }
			end
			local stack = {}
			if marker then -- the name stacked on the arrow's pill: one tidy callout (the arrow keeps pointing at the stop)
				local m = marker.rect
				local bnd = L.bounds
				local x = clamp(m.x + m.w / 2 - wd / 2, bnd.x, bnd.x + bnd.w - wd)
				local ys = { m.y - ht - 14, m.y + m.h + 14 } -- clear of the pill, even while it bobs
				if marker.side == "above" then ys = { ys[1] } elseif marker.side == "below" then ys = { ys[2] } end -- never between the pill and its stop
				for _, y in ipairs(ys) do
					stack[#stack + 1] = { rect = rect(x, y, wd, ht), side = "stack", lines = lines }
				end
			end
			local first, second = side, stack
			if not L.portrait then first, second = stack, side end -- wide screens: the callout column above the stop reads best
			for _, c in ipairs(first) do list[#list + 1] = c end
			for _, c in ipairs(second) do list[#list + 1] = c end
		end
		return list
	end
	local markerList = {}
	if current then
		local stop = L.stops[current]
		local order = L.portrait and { "right", "left", "above", "below" } or { "above", "below", "right", "left" }
		for _, side in ipairs(order) do
			local mw, mh, pw, ph, arrow = M.markerSize(L, side)
			-- rests BOUNCE px out and bobs in toward the stop; it may slide a little along the stop's edge, the tip still points at the stop
			local base = candidates(L, stop, mw, mh, { side }, 4 + M.BOUNCE)[1].rect
			local alongX = side == "above" or side == "below"
			for _, sh in ipairs({ 0, 24, -24, 44, -44 }) do
				local r = rect(base.x + (alongX and sh or 0), base.y + (alongX and 0 or sh), base.w, base.h)
				local tip = alongX and (stop.cx - r.x) or (stop.cy - r.y)
				local span = alongX and pw or ph
				if tip >= 8 and tip <= span - 8 then
					markerList[#markerList + 1] = { rect = r, side = side, pill = { w = pw, h = ph }, arrow = arrow, bounce = true, tip = tip }
				end
			end
		end
	end
	local nextList = nameCands(nextStop)

	-- depth first search in preference order: arrow, current name, next name; the next name, then the current name, are dropped
	-- before the arrow is
	local function search(stages)
		local placed, chosen = {}, {}
		local lists = { markerList, nil, nextList }
		local function go(stage)
			if stage > stages then return true end
			local list = lists[stage]
			if stage == 2 then list = chosen[1] and nameCands(current, chosen[1]) or nameCands(current) end
			if #list == 0 then return go(stage + 1) end
			for _, c in ipairs(list) do
				if free(c.bounce and inflate(c.rect, M.BOUNCE) or c.rect, placed, c.rect, c.bounce and 4 or nil) then
					placed[#placed + 1] = c.rect
					chosen[stage] = c
					if go(stage + 1) then return true end
					table.remove(placed)
					chosen[stage] = nil
				end
			end
			return false
		end
		if go(1) then return chosen end
		return nil
	end
	local chosen = search(3) or search(2) or search(1) or {}
	return { marker = chosen[1], current = chosen[2], nextStop = chosen[3] }
end

-- Names keep LABEL_GAP (8 px) from every stop; a tight window (a short phone) that cannot place everything that way tries again with the old 4 px
-- rather than lose a name or the arrow.
function M.place(L, current, nextStop, names)
	names = names or {}
	local function complete(r)
		return (not current or r.marker ~= nil) and (not (current and names[current]) or r.current ~= nil) and (not (nextStop and names[nextStop]) or r.nextStop ~= nil)
	end
	M.activeGap = M.LABEL_GAP
	local r = placeWith(L, current, nextStop, names)
	if not complete(r) then
		M.activeGap = 4
		local r2 = placeWith(L, current, nextStop, names)
		M.activeGap = M.LABEL_GAP
		return r2
	end
	return r
end

return M
