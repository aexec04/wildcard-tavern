--[[
	Shared/Engine/NightPopupLayout.lua
	The "This Night" popup (opened from the map button on Round Select, Client/NightPopup) as pure numbers. The live popup builds its
	Instances from these rects and Tests/RoundStripTests checks them at phone, tablet and desktop sizes. Pure Lua, no Roblox APIs.
	Kid safe, no em dashes.

	layout(w, h, spec) -> {
	  compact,                      true on a short window (under 460 px high): smaller picture, band and gaps
	  panel   = { x, y, w, h },     centred on the screen, never within MARGIN of an edge
	  band    = { x, y, w, h },     the title strip, panel relative (every rect below is panel relative)
	  icon    = rect,               the round stop picture
	  title   = rect, place = rect, "Night 3 of 8" big, the place name under it
	  nextLine = rect,              ONE friendly line about what is next (wraps to 2 lines on a narrow phone)
	  pips    = { rect... },        one small pip per Night, the current one is bigger and glows (empty when the road has no end)
	  extras  = rect or nil,        a scrolling area for Night rule notes and the event plates (only when there are any)
	  buttons = { open = rect, close = rect }  both at least 44 px high, side by side
	}
	spec: { pips = number of Nights (0 for none), badges = count, events = count, nextChars = length of the next line }
]]

local M = {}

M.MARGIN = 12
M.MAX_W = 440
M.PAD = 16
M.TOUCH = 44
M.BUTTON_H = 48
M.PIP, M.PIP_NOW, M.PIP_GAP = 18, 24, 9
M.EVENT_PLATE, M.EVENT_GAP = 44, 6
M.NOTE_H = 44 -- one Night rule note: up to 2 lines of 15 px text
M.NOTE_GAP = 6
M.TEXT = { title = 28, titleCompact = 24, place = 18, next = 16, note = 15, band = 22, button = 18 }
M.NEXT_CHAR = 9 -- generous px per character at 16 px Gotham

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end
M.rect = rect

function M.overlaps(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function M.layout(w, h, spec)
	spec = spec or {}
	local compact = h < 460
	local pw = math.max(240, math.min(M.MAX_W, w - M.MARGIN * 2))
	local pad = compact and 14 or M.PAD
	local inner = pw - pad * 2
	local out = { compact = compact }
	local bandH = compact and 44 or 52
	local icon = compact and 56 or 72
	local gap = compact and 8 or 10

	local y = 4 + bandH + gap
	out.band = rect(4, 4, pw - 8, bandH)
	out.icon = rect(pad, y, icon, icon)
	local tx = pad + icon + 12
	local tw = pw - pad - tx
	local titleH = compact and 30 or 36
	local placeH = 26
	local top = y + math.floor((icon - titleH - placeH) / 2)
	out.title = rect(tx, top, tw, titleH)
	out.place = rect(tx, top + titleH, tw, placeH)
	y = y + icon + gap

	local lines = ((spec.nextChars or 36) * M.NEXT_CHAR > inner) and 2 or 1
	local nextH = lines * 22 + 4
	out.nextLine = rect(pad, y, inner, nextH)
	y = y + nextH + gap

	out.pips = {}
	local n = math.max(0, math.floor(spec.pips or 0))
	if n > 0 then
		local total = (n - 1) * (M.PIP + M.PIP_GAP) + M.PIP_NOW -- one big pip at most; the row is sized for the widest case
		local x0 = pad + math.floor((inner - total) / 2)
		local x = x0
		for i = 1, n do
			out.pips[i] = rect(x, y, M.PIP_NOW, M.PIP_NOW) -- every pip owns a 24 px cell, so the current one can grow without moving the others
			x = x + M.PIP + M.PIP_GAP
		end
		y = y + M.PIP_NOW + gap + 2
	end

	local buttonsH = M.BUTTON_H
	local bottomPad = compact and 12 or 14
	local wantExtras = 0
	local nBadges, nEvents = math.max(0, spec.badges or 0), math.max(0, spec.events or 0)
	if nEvents > 0 then wantExtras = wantExtras + M.EVENT_PLATE + M.NOTE_GAP end
	wantExtras = wantExtras + nBadges * (M.NOTE_H + M.NOTE_GAP)
	local natural = y + (wantExtras > 0 and (wantExtras + gap) or 0) + buttonsH + bottomPad
	local ph = math.min(natural, h - M.MARGIN * 2)
	local extrasH = 0
	if wantExtras > 0 then
		extrasH = math.max(0, ph - (y + gap + buttonsH + bottomPad))
		extrasH = math.min(extrasH, wantExtras)
		if extrasH >= M.TOUCH then
			out.extras = rect(pad, y, inner, extrasH)
			out.extrasWanted = wantExtras
		else
			ph = y + buttonsH + bottomPad -- no room to show them: the popup stays the same height without the notes
		end
	end
	if ph < y + buttonsH + bottomPad then ph = y + buttonsH + bottomPad end
	out.panel = rect(math.floor((w - pw) / 2), math.floor((h - ph) / 2), pw, ph)
	local by = ph - bottomPad - buttonsH
	local bw = math.floor((inner - 10) / 2)
	out.buttons = { open = rect(pad, by, bw, buttonsH), close = rect(pad + bw + 10, by, inner - bw - 10, buttonsH) }
	return out
end

-- The friendly wording (pure, tested): Night 3 of 8 and its place, plus ONE line about what is next.
function M.words(state)
	local Rules = require(script.Parent.MapStripRules)
	return Rules.friendly(state)
end

return M
