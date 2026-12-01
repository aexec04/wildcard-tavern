--[[
	Shared/Engine/RoundSelectLayout.lua
	The Night map (Round Select) layout as pure numbers, so a test can check every clickable rect at any screen size.
	Client/RoundSelect builds the live Instances from the same constants and the same CardFit scale.

	scale(w, h)                     -> number   the UIScale every card gets (Engine/CardFit, down to MIN_FIT on short screens)
	rects(w, h, hasSkip)            -> { scale, cards = { { panel, select, skip, target } x3 }, tips }   screen px
	tipSpot(w, h, card, tipW, tipH) -> x, y     where the Skip tooltip stands: never over Select, Skip or the Target plate
]]

local CardFit = require(script.Parent.CardFit)

local M = {}

M.CARD_W, M.CARD_H, M.MAX_FIT, M.MIN_FIT = 340, 620, 1.25, 0.4
M.ROW_TOP, M.ROW_SIDE, M.ROW_BOTTOM = 104, 20, 72
M.ROW_TOP_FULL = 132 -- full size windows: the header is the title, the subtitle and the 48 px strip under it (Engine/RoundStripLayout); compact windows keep ROW_TOP, their strip is one button beside the title -- 72 bottom keeps the 48 px Daily strip (12 px margin, 8 px gap) clear of the cards
M.STRIP_RESERVE = 68 -- the band the tooltip also stays out of
M.SELECT_H, M.SKIP_H, M.TARGET_H, M.EDGE = 44, 50, 36, 10 -- SKIP_H is Engine/SkipPlate.HEIGHT
M.TIPS_W, M.TIPS_H, M.TIPS_RIGHT, M.TIPS_TOP = 150, 34, 20, 18
M.TIP_GAP = 8

-- COMPACT cards: windows shorter than COMPACT_BELOW px. The card is built shorter (no tall image area, so the title, Tag line, Target plate,
-- Select and Skip keep their real 44 px size) instead of shrinking the 620 px card under a UIScale, which made the buttons 17 to 36 px.
M.COMPACT_BELOW = 800
M.CW_C, M.CH_C, M.MAX_FIT_C = 210, 256, 1.5
M.CH_MAX_C = 440 -- the tallest a compact card grows
M.PHONE_BELOW = 600 -- under this the header shrinks to the title and the strip gap closes up
M.ROW_TOP_PHONE, M.ROW_BOTTOM_PHONE, M.TIPS_TOP_PHONE = 48, 12, 6
M.ROW_TOP_NARROW = 60 -- a narrow window of normal height (portrait phone): the cards leave room under the 44 px map button for their "You are here" chips

-- A window narrower than NARROW_BELOW (a portrait phone, even a tall one) is laid out as COMPACT too: three full cards cannot be read in 390 px.
M.NARROW_BELOW = 700
function M.isCompact(h, w) return h < M.COMPACT_BELOW or (w ~= nil and w < M.NARROW_BELOW) end

-- READ scale: the compact card is never drawn smaller than this (its words are 15 px base, its buttons 44 px). When three cards at that size
-- are wider than the window the row scrolls sideways (swipe) instead of shrinking the words to 5 to 12 px; the current round's card is scrolled into view.
M.READ_SCALE = 1.0

-- PHONE windows hide the title and subtitle (the strip's map button sits beside the Tips plate): short ones (under PHONE_BELOW high) and narrow ones (a portrait phone)
function M.isPhone(w, h) return h < M.PHONE_BELOW or (w ~= nil and w < M.NARROW_BELOW) end

-- FULL cards (windows 800 px high or more): the card is built at CARD_W x CARD_H and scaled up (text and plates with it) until it fills
-- the free height between the header and the Daily strip. When the scale hits its cap (4K) the card grows taller instead of leaving a
-- band, and on wide screens it grows wider (up to CW_MAX). The painted art is a cover crop, so it never stretches.
M.MAX_FIT_BIG = 3.0 -- the largest UIScale of a full card (a 3840x2160 window needs about 3)
M.CH_MAX = 780 -- the tallest a full card grows (unscaled px)
M.CW_MAX = 440 -- the widest a full card grows on an ultra wide window
M.HOVER = 1.05 -- headroom for the 1.04x hovered card

local function fullMetrics(w, h)
	local rowW, rowH = w - 2 * M.ROW_SIDE, h - M.ROW_TOP_FULL - M.ROW_BOTTOM
	local avail = (rowH - 8) / M.HOVER
	-- wider cards on wide windows, only while three of them still fit at the scale the height allows
	local want = math.floor(math.max(M.CARD_W, math.min(M.CW_MAX, M.CARD_W * (w / h) / (16 / 9))))
	local s = math.max(M.MIN_FIT, math.min(M.MAX_FIT_BIG, avail / M.CARD_H))
	local cw = want
	local function fitW(width) return (rowW / M.HOVER - CardFit.MIN_GAP * (CardFit.COUNT - 1)) / CardFit.COUNT / width end
	if fitW(cw) < s then cw = M.CARD_W end
	s = math.max(M.MIN_FIT, math.min(s, fitW(cw)))
	local tall = math.max(M.CARD_H, math.min(M.CH_MAX, math.floor(avail / s)))
	local top = M.ROW_TOP_FULL + math.max(0, math.floor((rowH - tall * s) / 2))
	return { compact = false, cardW = cw, cardH = tall, rowTop = M.ROW_TOP_FULL, cardTop = top, rowBottom = M.ROW_BOTTOM, scale = s }
end

-- { compact, cardW, cardH, rowTop, cardTop, rowBottom, scale } for a screen of w x h.
function M.metrics(w, h)
	local rowW = w - 2 * M.ROW_SIDE
	if not M.isCompact(h, w) then
		return fullMetrics(w, h)
	end
	local phone, short = M.isPhone(w, h), h < M.PHONE_BELOW
	local top, bottom = phone and (short and M.ROW_TOP_PHONE or M.ROW_TOP_NARROW) or M.ROW_TOP, short and M.ROW_BOTTOM_PHONE or M.ROW_BOTTOM
	local rowH = h - top - bottom
	local s = CardFit.scale(h, rowW, rowH, M.CH_C, M.CW_C, M.MAX_FIT_C, 0.5)
	local scrolls = false
	if s < M.READ_SCALE then
		-- the height alone would let the card stand at READ_SCALE (the width is what shrinks it): keep READ_SCALE and scroll the row sideways
		local hs = CardFit.scale(h, 0, rowH, M.CH_C, M.CW_C, M.MAX_FIT_C, 0.5)
		if hs >= M.READ_SCALE then s, scrolls = M.READ_SCALE, true end
	end
	-- the card grows taller (not wider) to fill the free row height, so the art keeps its room; the plates stay real size
	local tall = short and M.CH_C or math.max(M.CH_C, math.min(M.CH_MAX_C, math.floor(rowH / s))) -- phones keep the short card: the Daily strip sits low there
	local gap = CardFit.padding(s, M.CW_C)
	if scrolls and M.CW_C * s * CardFit.COUNT + gap * (CardFit.COUNT - 1) <= rowW then scrolls = false end -- full size cards just fit: a centred row, nothing to swipe
	return { compact = true, cardW = M.CW_C, cardH = tall, rowTop = top, cardTop = top, rowBottom = bottom, scale = s, scrolls = scrolls,
		canvasW = scrolls and (M.CW_C * s * CardFit.COUNT + gap * (CardFit.COUNT - 1)) or nil }
end

function M.scale(w, h)
	return M.metrics(w, h).scale
end

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end

function M.rects(w, h, hasSkip)
	local m = M.metrics(w, h)
	local s, rowTop = m.scale, m.cardTop
	local cw, ch, gap = m.cardW * s, m.cardH * s, CardFit.padding(s, m.cardW)
	local x0 = (w - (cw * CardFit.COUNT + gap * (CardFit.COUNT - 1))) / 2
	if m.scrolls then x0 = M.ROW_SIDE end -- the row is wider than the window: it starts at the left edge and swipes
	local out = { scale = s, cards = {}, scrolls = m.scrolls == true, canvasW = m.canvasW }
	for i = 1, CardFit.COUNT do
		local x, bottom = x0 + (i - 1) * (cw + gap), rowTop + ch
		local inner = cw - 2 * M.EDGE * s
		out.cards[i] = {
			panel = rect(x, rowTop, cw, ch),
			select = rect(x + M.EDGE * s, bottom - (M.EDGE + M.SKIP_H + 6 + M.SELECT_H) * s, inner, M.SELECT_H * s),
			skip = hasSkip and rect(x + M.EDGE * s, bottom - (M.EDGE + M.SKIP_H) * s, inner, M.SKIP_H * s) or nil,
			target = rect(x + M.EDGE * s, bottom - (M.EDGE + M.SKIP_H + 6 + M.SELECT_H + 8 + M.TARGET_H) * s, inner, M.TARGET_H * s),
		}
	end
	out.tips = rect(w - M.TIPS_RIGHT - M.TIPS_W, (m.compact and M.isPhone(w, h)) and M.TIPS_TOP_PHONE or M.TIPS_TOP, M.TIPS_W, M.TIPS_H)
	return out
end

-- Where a scrolling row (metrics.scrolls) stands so card index i (1 to 3) is on screen: the CanvasPosition x, centred on the card, kept inside the canvas.
function M.scrollTo(w, h, i)
	local m = M.metrics(w, h)
	if not m.scrolls then return 0 end
	local cw, gap = m.cardW * m.scale, CardFit.padding(m.scale, m.cardW)
	local view = w - 2 * M.ROW_SIDE
	local centre = (i - 1) * (cw + gap) + cw / 2
	return math.max(0, math.min(m.canvasW - view, centre - view / 2))
end

-- Preferred: straight under the Skip plate when it fits on screen. Otherwise above the Target plate (over the card text, which is
-- not clickable). Never above Skip, because that is where Select sits. x is clamped inside the screen.
function M.tipSpot(w, h, card, tipW, tipH)
	local skip = card.skip or card.select
	local x = math.max(4, math.min(w - tipW - 4, skip.x + (skip.w - tipW) / 2))
	local below = skip.y + skip.h + M.TIP_GAP
	if below + tipH <= h - 4 - M.STRIP_RESERVE then return x, below end
	return x, math.max(4, card.target.y - M.TIP_GAP - tipH)
end

return M
