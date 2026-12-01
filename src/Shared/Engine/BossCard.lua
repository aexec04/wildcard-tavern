--[[
	Shared/Engine/BossCard.lua
	Pure rules for the Gameplay2 boss round presentation (display only, never changes a run).

	BossCard.health(target, score) -> current, total     boss health = max(0, Target - Score), total = Target (floored)
	BossCard.healthText(cur, total) -> "300 / 300"
	BossCard.fraction(cur, total) -> 0..1                 width of the red fill
	BossCard.portraitRect(r, viewW, viewH) -> rect | nil   the Boss portrait beside the Round plate (never in a Patron seat)
	BossCard.cardRect(r, viewW, viewH) -> rect | nil      the left Boss card: the same rect as the Patron Power panel (nil = nothing fits)
	BossCard.cardParts(rect) -> { portrait, title, text } portrait square at the left, name line and rule text at the right (card-local px)
	BossCard.plateRect(r) -> rect | nil                   the taller boss plate over the scroll (nil when the room is short)
	BossCard.topParts(r) -> { plate|nil, name|nil, bar, night|nil }  rows inside the plate (or the scroll): name large, red bar under it, small Night line
	BossCard.glow(calm) -> { pulse, stroke, softStroke }  pulse seconds (nil when calm), stroke widths
]]

local PatronPowerPanel = require(script.Parent.PatronPowerPanel)
local BossRuleFit = require(script.Parent.BossRuleFit)

local M = {}

M.PULSE_SECONDS = 0.9
M.TWEEN_SECONDS = 0.3
M.NIGHT_MIN_H = 60 -- the plate or scroll must be at least this tall for the small Night line
M.PLATE_H = 96 -- the boss plate height on a roomy screen
M.EDGE = 12 -- the Boss card stands at least this far from the left screen edge
M.TITLE_H = 22 -- the one-line boss name above the rule text in the Boss card
M.PLATE_AIR = 10 -- clear space between the plate and the Patron row (never less than 8)

function M.health(target, score)
	local t = math.max(0, math.floor(tonumber(target) or 0))
	local s = math.max(0, math.floor(tonumber(score) or 0))
	return math.max(0, t - s), t
end

function M.healthText(cur, total)
	return string.format("%d / %d", math.floor(cur or 0), math.floor(total or 0))
end

function M.fraction(cur, total)
	if (tonumber(total) or 0) <= 0 then return 0 end
	return math.max(0, math.min(1, (tonumber(cur) or 0) / total))
end

-- The red fill sits FILL_INSET px inside the gauge frame on every side (Client/BossCardFX uses the same inset); `want` is 0..1.
M.FILL_INSET = 4
function M.fillRect(bar, want)
	local i = M.FILL_INSET
	local w = math.max(0, math.floor((bar.w - 2 * i) * math.max(0, math.min(1, tonumber(want) or 0))))
	return { x = bar.x + i, y = bar.y + i, w = w, h = math.max(0, bar.h - 2 * i) }
end

local function hit(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

-- The Boss is never one of the player's Patrons: every Patron keeps its own seat in a boss round, and the five seats show only Patrons and empty seats.
-- (seatFor stays as the identity map so old callers keep working.)
function M.active(state)
	return type(state) == "table" and state.phase == "playing" and state.bossModifier ~= nil and (tonumber(state.round) or 0) >= 3
end

function M.seatFor(i, boss)
	return i
end

-- The Boss portrait stands beside the Round plate (the Target and score bar) in the top strip: a square as tall as the plate, just to its right,
-- clear of every Patron seat, the gear and the Tips plate, and on screen. nil when nothing fits (the Boss card at the left still names the boss).
M.PORTRAIT_GAP = 6
M.PORTRAIT_SCREEN_EDGE = 4
function M.portraitRect(r, viewW, viewH)
	local R = r and r.round
	if not R then return nil end
	local side = math.floor(R.h)
	local x = R.x + R.w + M.PORTRAIT_GAP
	local y = R.y
	if viewW and x + side > viewW - M.PORTRAIT_SCREEN_EDGE then side = math.floor(viewW - M.PORTRAIT_SCREEN_EDGE - x) end
	if viewH and y + side > viewH - M.PORTRAIT_SCREEN_EDGE then side = math.floor(viewH - M.PORTRAIT_SCREEN_EDGE - y) end
	if side < 24 then return nil end
	local try = { x = x, y = y, w = side, h = side }
	for name, rect in pairs(r) do
		if name ~= "slots" and name ~= "bar" and name ~= "round" and name ~= "stage" and type(rect) == "table" and rect.x and (rect.w or 0) > 0 and hit(try, rect) then return nil end
	end
	for _, s in ipairs(r.slots or {}) do
		for _, part in ipairs({ s.card, s.label, s.pill }) do if part and hit(try, part) then return nil end end
	end
	return try
end

-- the left panel: just under the top row, level with the Patron row, about 190 px tall on the 957 px screen (reference y 185 to 375, x 20 to 380)
M.PANEL_Y = 0.193
M.PANEL_H = 0.199
M.PORTRAIT = 120
M.MAX_W, M.MAX_H = 380, 150 -- the plate never grows past this
M.RULE_MIN, M.RULE_MAX, M.RULE_LINES = 14, 17, 2 -- rule words: 14 px or more, at most two lines
M.PORTRAIT_MIN = 64
M.STACK_PORTRAIT = 48

function M.rawCardRect(r, viewW, viewH)
	local spot = PatronPowerPanel.place(r, viewW, viewH, {})
	local pl = spot and spot.plate
	if not pl then return nil end
	local x, w = pl.x, pl.w
	if x < M.EDGE then x = M.EDGE; w = pl.w - (M.EDGE - pl.x) end -- 12 px from the screen edge, the right side stays put
	local top = math.floor(M.PANEL_Y * viewH + 0.5)
	for _, key in ipairs({ "traySlot1", "traySlot2", "trayUse", "traySell" }) do -- the Recipe shelf; its tooltip card (trayPrompt) opens over this panel only while a Recipe is selected
		local t = r[key]
		if t then top = math.max(top, t.y + t.h + 6) end
	end
	local bottom = pl.y + pl.h
	local h = math.min(math.floor(M.PANEL_H * viewH + 0.5), bottom - top)
	if h > pl.h then
		local try = { x = x, y = top, w = w, h = h }
		local ok = true
		for name, rect in pairs(r) do
			if name ~= "slots" and name ~= "bar" and name ~= "trayPrompt" and type(rect) == "table" and rect.x and hit(try, rect) then ok = false end
		end
		for _, s in ipairs(r.slots or {}) do
			for _, part in ipairs({ s.card, s.label, s.pill }) do if part and hit(try, part) then ok = false end end
		end
		if ok then return try end
	end
	return { x = x, y = pl.y, w = w, h = pl.h }
end

function M.cardRect(r, viewW, viewH)
	local c = M.rawCardRect(r, viewW, viewH)
	if not c then return nil end
	return { x = c.x, y = c.y, w = math.min(c.w, M.MAX_W), h = math.min(c.h, M.MAX_H) }
end

-- How far the Boss card's glow rings may reach past each edge, and how far a Patron card's halo may: both stop GLOW_CLEAR px short of the
-- next card (the halo of two neighbours shares the gap), so a glow never washes over a neighbouring seat or its badges.
M.GLOW_CLEAR = 6
function M.seatGap(r)
	local s = r and r.slots
	if not (s and s[1] and s[2] and s[1].card and s[2].card) then return 0 end
	return math.max(0, s[2].card.x - (s[1].card.x + s[1].card.w))
end
function M.bossReach(gap) return math.max(0, math.min(30, math.floor((tonumber(gap) or 0) - M.GLOW_CLEAR))) end
function M.haloReach(gap, want) return math.max(0, math.min(want or 24, math.floor(((tonumber(gap) or 0) - M.GLOW_CLEAR) / 2))) end

-- ruleText (optional): the portrait shrinks (never below PORTRAIT_MIN) until the rule fits RULE_LINES lines at RULE_MIN px or more.
-- parts.ruleSize is the text size to use, parts.ruleLines the estimated line count.
function M.cardParts(rect, ruleText)
	local pad = 8
	local side = math.max(24, math.min(M.PORTRAIT, rect.h - 2 * pad))
	local function build(sd)
		local portrait = { x = pad, y = pad, w = sd, h = sd }
		local tx = portrait.x + sd + pad
		local tw = math.max(20, rect.w - tx - pad)
		local th = M.TITLE_H
		local text = { x = tx, y = pad + th + 2, w = tw, h = math.max(10, rect.h - 2 * pad - th - 2) }
		local size = math.max(M.RULE_MIN, math.min(M.RULE_MAX, math.floor(text.h * 0.2)))
		-- the boss name stands on one line above the rule text; the rule gets the rest
		return { portrait = portrait, title = { x = tx, y = pad, w = tw, h = th }, text = text, ruleSize = size,
			ruleLines = ruleText and BossRuleFit.lines(ruleText, size, tw) or nil }
	end
	local parts = build(side)
	if ruleText then
		while parts.ruleLines > M.RULE_LINES and side > M.PORTRAIT_MIN do
			side = math.max(M.PORTRAIT_MIN, side - 8)
			parts = build(side)
		end
		if parts.ruleLines > M.RULE_LINES then
			-- still long: stack it. Small portrait and the name on one row, the rule below at the full plate width at the 14 px floor
			local ps = math.min(M.STACK_PORTRAIT, math.max(24, rect.h - 2 * pad))
			local tw = math.max(20, rect.w - 2 * pad)
			local ty = pad + ps + 4
			parts = {
				portrait = { x = pad, y = pad, w = ps, h = ps },
				title = { x = pad + ps + pad, y = pad + math.floor((ps - M.TITLE_H) / 2), w = math.max(20, rect.w - ps - 3 * pad), h = M.TITLE_H },
				text = { x = pad, y = ty, w = tw, h = math.max(10, rect.h - ty - pad) },
				ruleSize = M.RULE_MIN, stacked = true,
			}
			parts.ruleLines = BossRuleFit.lines(ruleText, M.RULE_MIN, tw)
		end
	end
	return parts
end

function M.plateRect(r)
	-- the boss plate: exactly the Target plate's top and height (the Round scroll's rect), so the pair reads as one row; the Night line hangs under it.
	-- nil when there is no Patron row to keep clear of (then the scroll itself carries the bar).
	local R = r.round
	local seatTop = math.huge
	for _, s in ipairs(r.slots or {}) do
		if s.card then seatTop = math.min(seatTop, s.card.y) end
	end
	if seatTop == math.huge or R.h < 24 then return nil end
	return { x = R.x, y = R.y, w = R.w, h = R.h }
end

-- the small "Night 1, Round 3" line: just under the plate, never closer than PLATE_AIR to the first Patron seat; nil when the gap is too short
function M.nightRect(r, plate)
	local seatTop = math.huge
	for _, s in ipairs(r.slots or {}) do
		if s.card then seatTop = math.min(seatTop, s.card.y) end
	end
	local y = plate.y + plate.h + 2
	local h = math.min(18, (seatTop < math.huge and seatTop - M.PLATE_AIR or y + 18) - y)
	if h < 13 then return nil end
	local night = { x = plate.x, y = y, w = plate.w, h = h }
	-- the line never sits on the table's working parts: Play Hand, Discard, the played-card stage or the hand
	for _, key in ipairs({ "play", "discard", "stage", "hand" }) do
		local o = r[key]
		if type(o) == "table" and o.x and night.x < o.x + o.w and o.x < night.x + night.w and night.y < o.y + o.h and o.y < night.y + night.h then
			return nil
		end
	end
	return night
end

function M.topParts(r)
	local R = r.round
	local plate = M.plateRect(r)
	if plate then
		local pad = 3
		return {
			plate = plate,
			bar = { x = plate.x + pad, y = plate.y + pad, w = plate.w - 2 * pad, h = plate.h - 2 * pad },
			night = M.nightRect(r, plate),
		}
	end
	local pad = R.h >= 40 and 4 or 2
	local innerW = R.w - 2 * pad
	local innerH = R.h - 2 * pad
	local x = R.x + pad
	if R.h >= M.NIGHT_MIN_H then
		local nameH = math.floor(innerH * 0.42)
		local barH = math.floor(innerH * 0.30)
		return {
			name = { x = x, y = R.y + pad, w = innerW, h = nameH },
			bar = { x = x, y = R.y + pad + nameH, w = innerW, h = barH },
			night = { x = x, y = R.y + pad + nameH + barH, w = innerW, h = innerH - nameH - barH },
		}
	end
	local nameH = math.floor(innerH * 0.5)
	return {
		name = { x = x, y = R.y + pad, w = innerW, h = nameH },
		bar = { x = x, y = R.y + pad + nameH, w = innerW, h = innerH - nameH },
	}
end

-- Resting glows are a thin soft rim: no ring, halo or edge is more than maxOpacity (0.25) opaque, so portraits and name strips stay readable.
-- stroke = 3 px gold on the Boss card, outer = soft rings reaching 28 px past each edge that pulse between lo and hi transparency,
-- seatStroke = the steady 2 px gold edge on the other Patron cards, seatHalo = their steady soft 24 px halo at seatHaloT transparency
function M.glow(calm)
	return { pulse = (not calm) and M.PULSE_SECONDS or nil, stroke = 3, softStroke = 2, seatStroke = 1, seatStrokeT = 0.75, outer = 30, lo = 0.75, hi = 0.9, seatHalo = 24, seatHaloT = 0.75, bossHaloT = 0.75, maxOpacity = 0.25 }
end

return M
