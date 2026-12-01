--[[
	Shared/Engine/RunOverLayout.lua
	Pure layout for the ONE Run Over screen (Client/GameOver.lua, the frame named RunOverPanel): a loss ("Last call! You made it to
	Night N, Round R.") and a win share it. Two columns on wide screens (left: the run facts, right: Patrons used and the actions),
	one column on narrow screens (phones). Everything is in panel pixels; a UIScale is the last resort when the panel is still taller
	than the screen, so nothing scrolls. Tested in EngineTests ("RunOverLayout").

	RunOverLayout.columns(sw)                          { mode = "wide"|"narrow", panelW, leftW, rightW }
	RunOverLayout.estimateLines(text, width, size)     wrapped line count of a text (no real fonts needed)
	RunOverLayout.compute(sw, sh, spec)                spec = { factsH, patrons, primary, more }; returns the rects
	RunOverLayout.TEXT_MIN                              smallest text size on the screen (16)
	RunOverLayout.SCROLLS                               the two painted scrolls (run_over_scroll_a for a loss, _b for a win) with their measured boxes
	RunOverLayout.scroll(sw, sh, spec, key)             the same content drawn ON a scroll: { key, card, safe, fit, origin, inner } or nil when the
	                                                    window is too small for 15 px text on the paper (then the plain panel shows)
]]

local RunOverLayout = {}

RunOverLayout.TEXT_MIN = 16
RunOverLayout.MARGIN = 20
RunOverLayout.GAP = 12
RunOverLayout.TITLE_H = 64
RunOverLayout.BTN_H = 46
RunOverLayout.SMALL_H = 44
RunOverLayout.SEAT_W, RunOverLayout.SEAT_H = 72, 96
RunOverLayout.WIDE_FROM = 720 -- screen width from which the two columns show
RunOverLayout.LEFT_W = 280
RunOverLayout.LABEL_H = 24
RunOverLayout.MIN_READ_SCALE = 0.94 -- below this the panel stops shrinking (16 px text would drop under 15 px; 750x369 gave 14.9) and the screen scrolls instead
RunOverLayout.BTN_TEXT = 16 -- every button label is one line at this size
RunOverLayout.CAP_PAD = 22 -- the plate caps take this much on each side of a label (polishButton), so the text must fit between them
RunOverLayout.MIN_BTN_W = 110
RunOverLayout.BIG_MAX_W = 420 -- the big Play Again plate never stretches past this (its end ornaments stay unstretched)
RunOverLayout.BIG_H = 56 -- the one big primary button (Play Again) when spec.bigPrimary is set
RunOverLayout.PILL_H = 52 -- the equal secondary pills when spec.pills is set (the touch minimum)
RunOverLayout.CARD_W, RunOverLayout.CARD_H = 90, 135 -- a cut Patron card (2:3) when spec.cardSeats is set
RunOverLayout.CARD_SMALL_W, RunOverLayout.CARD_SMALL_H = 72, 108 -- the same card when more than one row would be needed
RunOverLayout.CHIP, RunOverLayout.CHIP_GAP, RunOverLayout.CHIP_LINE_H = 44, 4, 44 -- the Night boon chips (spec.boons), and the two line name box under them
RunOverLayout.BTN_GAP = 8 -- px between buttons; computeTouch grows it so the gap is still 8 px after the panel shrinks
RunOverLayout.TITLE_GAP = 12 -- clear space between the title and anything to its left
RunOverLayout.PLATE_PAD = 10 -- the dark plate behind the facts column extends this far past the text

function RunOverLayout.columns(sw)
	local M = RunOverLayout.MARGIN
	if sw >= RunOverLayout.WIDE_FROM then
		local panelW = math.min(880, sw - 32)
		local leftW = RunOverLayout.LEFT_W
		return { mode = "wide", panelW = panelW, leftW = leftW, rightW = panelW - M - leftW - M - M }
	end
	local panelW = math.max(280, sw - 16)
	return { mode = "narrow", panelW = panelW, leftW = panelW - 2 * M, rightW = panelW - 2 * M }
end

-- width of a one line button label in pixels: GothamBold averages about 0.62 of its size per glyph (a safe upper estimate; the client
-- passes a TextService measurement through spec.textW and the larger of the two wins)
function RunOverLayout.labelWidth(text, size)
	return math.ceil(#tostring(text or "") * (size or RunOverLayout.BTN_TEXT) * 0.62)
end

-- the button width a label needs: its text plus the plate cap on both sides
function RunOverLayout.buttonWidth(text, textW)
	local est = RunOverLayout.labelWidth(text, RunOverLayout.BTN_TEXT)
	return math.max(RunOverLayout.MIN_BTN_W, math.ceil(math.max(est, textW and textW(text) or 0)) + 2 * RunOverLayout.CAP_PAD)
end

-- The facts words sit inside the dark plate that extends PLATE_PAD past the facts column, and keep TextFit.SIDE (12 px) clear of the plate
-- edge on both sides: the label starts factInset in and is factWidth wide, so no line is wider than the plate minus 24 px.
RunOverLayout.BORDER_W = 14 -- the painted wood border of the facts plate is 10 to 14 px thick, inside PLATE_PAD
RunOverLayout.SIDE_PAD = 16 -- clear space between that border and the words, left and right
RunOverLayout.TOP_PAD = 12 -- clear space above the first line
RunOverLayout.ICON_GUTTER = 0 -- pixels the skinned screen keeps at the left of a fact row for its icon (0 on the classic look)
RunOverLayout.MAX_BTN_ASPECT = nil -- set by the skinned Run Over screen (Client/RunOverSkin.prepare)
RunOverLayout.OUTER = 0 -- pixels the skinned frame adds around the panel; the shrink to the screen counts them
local function baseInset()
	return math.max(require(script.Parent.TextFit).SIDE, RunOverLayout.BORDER_W + RunOverLayout.SIDE_PAD) - RunOverLayout.PLATE_PAD
end
function RunOverLayout.factInset()
	return baseInset() + RunOverLayout.ICON_GUTTER
end
function RunOverLayout.factWidth(width)
	return width - 2 * baseInset() - RunOverLayout.ICON_GUTTER
end

-- a rough wrapped-line count: average glyph width 0.55 of the size (and the TextFit estimate when it needs more lines)
function RunOverLayout.estimateLines(text, width, size)
	text = tostring(text or "")
	if text == "" then return 0 end
	local per = math.max(1, math.floor(width / ((size or 16) * 0.6)))
	local lines = 0
	for part in (text .. "\n"):gmatch("(.-)\n") do
		lines = lines + math.max(1, math.ceil(#part / per), require(script.Parent.TextFit).lines(part, size or 16, width))
	end
	return lines
end

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end

-- n equal cells across width w, left to right
local function row(x, y, w, h, n, gap)
	local cells = {}
	if n <= 0 then return cells end
	local cw = (w - (n - 1) * gap) / n
	for i = 1, n do cells[i] = rect(x + (i - 1) * (cw + gap), y, cw, h) end
	return cells
end

-- items in rows of `perRow`, each row full width
local function grid(x, y, w, h, count, perRow, gap)
	local cells, y0 = {}, y
	local left = count
	while left > 0 do
		local n = math.min(perRow, left)
		-- a short last row keeps the same cell width as the rows above (left aligned)
		local cw = (w - (perRow - 1) * gap) / perRow
		for i = 1, n do cells[#cells + 1] = rect(x + (i - 1) * (cw + gap), y0, cw, h) end
		y0 = y0 + h + gap
		left = left - n
	end
	return cells, (#cells > 0 and (y0 - gap) or y)
end

-- Buttons sized by their labels, packed left to right into rows of width w (a row breaks when the next button no longer fits); each row
-- is then stretched to the full width. Returns the rects and the bottom y.
local function packRow(x, y, w, h, labels, gap, textW)
	local cells, rowStart, widths, used = {}, 1, {}, 0
	local function flush(rowY)
		local n = #widths
		if n == 0 then return end
		local extra = (w - used - (n - 1) * gap) / n
		local cx = x
		for i = 1, n do
			local cw = widths[i] + extra
			cells[rowStart + i - 1] = rect(cx, rowY, cw, h)
			cx = cx + cw + gap
		end
		rowStart = rowStart + n
		widths, used = {}, 0
	end
	local rowY = y
	for _, label in ipairs(labels) do
		local bw = math.min(w, RunOverLayout.buttonWidth(label, textW))
		if #widths > 0 and used + bw + #widths * gap > w then
			flush(rowY)
			rowY = rowY + h + gap
		end
		widths[#widths + 1] = bw
		used = used + bw
	end
	flush(rowY)
	return cells, rowY + h
end

function RunOverLayout.compute(sw, sh, spec)
	spec = spec or {}
	local C = RunOverLayout.columns(sw)
	local M, G = RunOverLayout.MARGIN, RunOverLayout.GAP
	local patrons = math.max(0, spec.patrons or 0)
	local primary = math.max(1, spec.primary or 2)
	local more = math.max(0, spec.more or 0)
	local factsH = math.max(0, spec.factsH or 0)
	local out = { mode = C.mode }
	local titleH = C.mode == "wide" and RunOverLayout.TITLE_H or 56
	out.title = rect(M, M, C.panelW - 2 * M, titleH)
	local y0 = M + titleH + G

	local function patronBlock(x, y, w)
		local seatW, seatH = RunOverLayout.SEAT_W, RunOverLayout.SEAT_H
		if spec.cardSeats then
			seatW, seatH = RunOverLayout.CARD_W, RunOverLayout.CARD_H
			if math.floor((w + 8) / (seatW + 8)) < patrons then seatW, seatH = RunOverLayout.CARD_SMALL_W, RunOverLayout.CARD_SMALL_H end
		end
		local cols = math.max(1, math.floor((w + 8) / (seatW + 8)))
		local rows = math.max(1, math.ceil(patrons / cols))
		local h = patrons == 0 and 44 or (rows * (seatH + 8) - 8 + 16)
		out.patronsLabel = rect(x, y, w, RunOverLayout.LABEL_H)
		out.patrons = rect(x, y + RunOverLayout.LABEL_H + 4, w, h)
		out.patrons.cols, out.patrons.rows, out.patrons.seatW, out.patrons.seatH = cols, rows, seatW, seatH
		return y + RunOverLayout.LABEL_H + 4 + h
	end

	-- the Night boons strip (spec.boons chips in one row where the width allows), a label above and a two line name box below
	local function boonBlock(x, y, w)
		local n = math.max(0, spec.boons or 0)
		if n == 0 then return y end
		local chip, gap = RunOverLayout.CHIP, RunOverLayout.CHIP_GAP
		local cols = math.max(1, math.floor((w + gap) / (chip + gap)))
		local rows = math.ceil(n / cols)
		out.boonsLabel = rect(x, y, w, RunOverLayout.LABEL_H)
		out.boons = rect(x, y + RunOverLayout.LABEL_H + 4, w, rows * (chip + gap) - gap)
		out.boons.cols, out.boons.rows, out.boons.chip, out.boons.gap = cols, rows, chip, gap
		out.boonName = rect(x, out.boons.y + out.boons.h + 4, w, RunOverLayout.CHIP_LINE_H)
		return out.boonName.y + out.boonName.h + G
	end

	-- the primary buttons: one big first button full width, the rest in one equal row under it
	local function bigPrimary(x, y, w)
		local bw = math.min(w, RunOverLayout.BIG_MAX_W)
		local cells = { rect(x + math.floor((w - bw) / 2), y, bw, RunOverLayout.BIG_H) }
		local y2 = y + RunOverLayout.BIG_H + RunOverLayout.BTN_GAP
		if primary > 1 then
			for _, c in ipairs(row(x, y2, w, RunOverLayout.BTN_H, primary - 1, RunOverLayout.BTN_GAP)) do cells[#cells + 1] = c end
			return cells, y2 + RunOverLayout.BTN_H
		end
		return cells, y + RunOverLayout.BIG_H
	end

	if C.mode == "wide" then
		out.facts = rect(M, y0, C.leftW, factsH)
		local rx = M + C.leftW + M
		local y = patronBlock(rx, y0, C.rightW) + G
		y = boonBlock(rx, y, C.rightW)
		if spec.bigPrimary then
			local cells, bottom = bigPrimary(rx, y, C.rightW)
			out.primary = cells
			y = bottom + G
		elseif spec.primaryLabels then
			local cells, bottom = packRow(rx, y, C.rightW, RunOverLayout.BTN_H, spec.primaryLabels, RunOverLayout.BTN_GAP, spec.textW)
			out.primary = cells
			y = bottom + G
		else
			out.primary = row(rx, y, C.rightW, RunOverLayout.BTN_H, primary, RunOverLayout.BTN_GAP)
			y = y + RunOverLayout.BTN_H + G
		end
		local cells, bottom
		if spec.pills then
			out.morePerRow = 3
			cells, bottom = grid(rx, y, C.rightW, RunOverLayout.PILL_H, more, 3, RunOverLayout.BTN_GAP)
		elseif spec.moreLabels then
			-- sized by label like the primary row (an empty label is a free cell of the minimum width)
			cells, bottom = packRow(rx, y, C.rightW, RunOverLayout.SMALL_H, spec.moreLabels, RunOverLayout.BTN_GAP, spec.textW)
			local n = 0
			for _, c in ipairs(cells) do if c.y == cells[1].y then n = n + 1 end end
			out.morePerRow = n
		else
			out.morePerRow = 3
			cells, bottom = grid(rx, y, C.rightW, RunOverLayout.SMALL_H, more, 3, RunOverLayout.BTN_GAP)
		end
		out.more = cells
		local rightBottom = math.max(y, bottom)
		out.panel = rect(0, 0, C.panelW, math.max(y0 + factsH, rightBottom) + M)
	else
		local w = C.panelW - 2 * M
		out.facts = rect(M, y0, w, factsH)
		local y = y0 + factsH + G
		y = patronBlock(M, y, w) + G
		y = boonBlock(M, y, w)
		out.primary = {}
		if spec.bigPrimary then
			local cells, bottom = bigPrimary(M, y, w)
			out.primary = cells
			y = bottom + G
		else
			for i = 1, primary do
				out.primary[i] = rect(M, y, w, RunOverLayout.BTN_H)
				y = y + RunOverLayout.BTN_H + RunOverLayout.BTN_GAP
			end
			y = y - RunOverLayout.BTN_GAP + G
		end
		-- three to a row whenever a cell stays 96 wide, so the More block is two rows at most (never a lone button on a third)
		local perRow = (sw >= 480 and (w - 16) / 3 >= 120) and 3 or 2 -- below 480 px wide a phone keeps two per row so 'Save Badge' fits its plate
		out.morePerRow = perRow
		local cells, bottom = grid(M, y, w, spec.pills and RunOverLayout.PILL_H or RunOverLayout.SMALL_H, more, perRow, RunOverLayout.BTN_GAP)
		out.more = cells
		out.panel = rect(0, 0, C.panelW, math.max(y, bottom) + M)
	end
	if RunOverLayout.MAX_BTN_ASPECT then -- a skinned screen keeps every primary plate under the whole picture's aspect limit, centred in its cell
		for _, c in ipairs(out.primary) do
			local maxW = math.floor(RunOverLayout.MAX_BTN_ASPECT * c.h)
			if c.w > maxW then c.x = c.x + (c.w - maxW) / 2; c.w = maxW end
		end
	end
	local o2 = 2 * RunOverLayout.OUTER
	local fit = math.min(1, (sh - 16) / (out.panel.h + o2), (sw - 8) / (out.panel.w + o2))
	out.scale = math.max(0.4, fit)
	out.columns = C
	return out
end

-- The painted scrolls (1536 x 1024 pictures), boxes measured from the PNGs (art-wip/shop_scene/debug_run_over_scroll_*_boxes.png), picture pixels:
-- art = the opaque scroll, sheet = the paper between the rolls, safe = where content may go (clear of the seal and the stains), seal = the wax
-- seal, leftRod / rightRod = the rolls with their rods.
RunOverLayout.SCROLLS = {
	a = { art = { x = 53, y = 34, w = 1475, h = 990 }, sheet = { x = 226, y = 140, w = 1084, h = 760 }, safe = { x = 250, y = 170, w = 1036, h = 610 },
		seal = { x = 704, y = 800, w = 136, h = 120 }, leftRod = { x = 66, y = 36, w = 164, h = 950 }, rightRod = { x = 1308, y = 40, w = 150, h = 940 } },
	b = { art = { x = 53, y = 56, w = 1483, h = 966 }, sheet = { x = 200, y = 150, w = 1130, h = 730 }, safe = { x = 230, y = 190, w = 1070, h = 560 },
		seal = { x = 700, y = 760, w = 150, h = 130 }, leftRod = { x = 54, y = 56, w = 160, h = 909 }, rightRod = { x = 1316, y = 56, w = 150, h = 909 } },
}
RunOverLayout.SCROLL_MIN_FIT = 0.92 -- the content must fit the safe rect at nearly full size: 16 px labels are never shrunk below about 14.7 px
RunOverLayout.SCROLL_MAX_SCALE = 1.15
RunOverLayout.SCROLL_WIDTH_FRACTION = 0.78 -- the scroll is about 78 percent of the screen width when the content still fits
RunOverLayout.Z_LIFT = 5000 -- added to every ZIndex on the screen so it draws above the play HUD (and anything else on the GameUI)
RunOverLayout.FLAVOR_MIN_H = 36 -- the free paper under the content must be at least this tall for the flavor line

function RunOverLayout.scroll(sw, sh, spec, key)
	local S = RunOverLayout.SCROLLS[key or "a"]
	if not S then return nil end
	local maxScale = math.min((sw - 24) / S.art.w, (sh - 16) / S.art.h, RunOverLayout.SCROLL_MAX_SCALE)
	if maxScale <= 0 then return nil end
	-- try the 78 percent width first, then the largest scale that fits the window
	local pref = math.min(maxScale, RunOverLayout.SCROLL_WIDTH_FRACTION * sw / S.art.w)
	local result = RunOverLayout.scrollAt(sw, sh, spec, key, S, pref)
	if result or pref >= maxScale then return result end
	return RunOverLayout.scrollAt(sw, sh, spec, key, S, maxScale)
end

function RunOverLayout.scrollAt(sw, sh, spec, key, S, scale)
	local function m(r) return rect((r.x - S.art.x) * scale, (r.y - S.art.y) * scale, r.w * scale, r.h * scale) end
	local safe = m(S.safe)
	-- the content is laid out for a window as wide as the safe rect (two columns from 720 px) and as tall as it needs
	local inner = RunOverLayout.compute(safe.w + 32, 100000, spec)
	local fit = math.min(1, safe.w / inner.panel.w, safe.h / inner.panel.h)
	if fit < RunOverLayout.SCROLL_MIN_FIT then return nil end
	local w, h = inner.panel.w * fit, inner.panel.h * fit
	-- the content stands at the top of the safe rect; whatever paper is left under it holds one flavor line (no empty sheet above the seal)
	local origin = { x = safe.x + math.floor((safe.w - w) / 2 + 0.5), y = safe.y + 4 }
	local gap = safe.h - 4 - h
	local flavor = nil
	if gap >= RunOverLayout.FLAVOR_MIN_H then flavor = rect(safe.x, origin.y + h, safe.w, gap) end
	return { key = key or "a", flavor = flavor, scale = scale, card = { w = math.floor(S.art.w * scale + 0.5), h = math.floor(S.art.h * scale + 0.5) }, safe = safe, seal = m(S.seal),
		leftRod = m(S.leftRod), rightRod = m(S.rightRod), fit = fit, origin = origin, inner = inner }
end

-- compute, then on a short window (the panel is shrunk to fit) grow the button heights until each is still 44 px tall after the
-- shrink: h * scale = 44 is solved by a few passes (a taller panel shrinks a little more). Never changes the module's heights.
local TOUCH_KEYS = { "BIG_H", "BTN_H", "SMALL_H", "PILL_H", "CHIP", "BTN_GAP" }
function RunOverLayout.computeTouch(sw, sh, spec)
	local base = {}
	for _, k in ipairs(TOUCH_KEYS) do base[k] = RunOverLayout[k] end
	local r = RunOverLayout.compute(sw, sh, spec)
	for _ = 1, 8 do
		if r.scale >= 0.999 then break end
		local want = math.ceil(44 / r.scale) + 1
		local grew = false
		for _, k in ipairs(TOUCH_KEYS) do
			local h = math.max(base[k], k == "BTN_GAP" and math.ceil(8 / r.scale) + 1 or want)
			if h ~= RunOverLayout[k] then RunOverLayout[k] = h; grew = true end
		end
		if not grew then break end
		r = RunOverLayout.compute(sw, sh, spec)
	end
	for _, k in ipairs(TOUCH_KEYS) do RunOverLayout[k] = base[k] end
	return r
end

-- The table's Play Hand / Discard row sits under the Run Over dim and its painted plates would show below the panel as two empty plates
-- (the Nov 30 ghost plates). While the Run Over is up the row is parked hidden; afterwards it comes back to what it was.
-- parkActions(runOverUp, rowVisible, parked) -> newVisible, newParked   (parked = the value remembered while parked, nil when not parked)
function RunOverLayout.parkActions(runOverUp, rowVisible, parked)
	if runOverUp then
		if parked == nil then parked = rowVisible end
		return false, parked
	end
	if parked ~= nil then return parked, nil end
	return rowVisible, nil
end

return RunOverLayout
