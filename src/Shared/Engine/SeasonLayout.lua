--[[
	Engine/SeasonLayout.lua
	The phone page of the Tavern Season panel (Client/SeasonPanel), as pure numbers so the live panel and the tests read the same ones.
	SeasonTrack.fit never shrinks the wide panel under 0.8, so on a short window (844x390, 640x360) the banner and the X began above the screen,
	the footer was cut, and on a narrow one the words read under 15 px. When the wide panel does not fit at scale 1 the panel is instead a full
	width page below the tab strip at scale 1: a sticky header (the season banner and the 44 px round X) over ONE vertical ScrollingFrame that
	holds the progress bar, Claim All and Premium plates (44 px), the tier tiles in a grid, and the footer line, so every row and the footer
	are reached by scrolling.

	isPhone(viewW, viewH, hasPremium) -> true when the wide panel would have to shrink (raw scale under 1)
	phone(viewW, viewH, hasPremium, nTiers) -> { panel, banner, nameRect, daysRect, x, scroll, bar, claim, premium, cols, tiles, tileH, footer, canvasH }
	Rects: panel in window pixels; banner and x panel relative; everything else canvas relative.
]]

local SeasonTrack = require(script.Parent.SeasonTrack)
local PanelLayout = require(script.Parent.PanelLayout)

local SeasonLayout = {}

SeasonLayout.PAD, SeasonLayout.HEADER_H, SeasonLayout.BUTTON_H = 12, 60, 44
SeasonLayout.FOOTER_H = 88 -- four wrapped 16 px lines
SeasonLayout.STACK_BELOW = 520 -- Claim All and Premium share a row from this width, otherwise they stack

function SeasonLayout.isPhone(viewW, viewH, hasPremium)
	local f = SeasonTrack.fit(viewW, viewH, hasPremium)
	local raw = math.min(1, (viewH - 24) / f.panelH, (viewW - 12) / f.panelW)
	return raw < 0.999
end

function SeasonLayout.phone(viewW, viewH, hasPremium, nTiers)
	local L = SeasonLayout
	local pad, gap = L.PAD, SeasonTrack.TILE_GAP
	local top = PanelLayout.STRIP_BOTTOM + 2
	local panel = { x = 0, y = top, w = viewW, h = math.max(0, viewH - top) }
	local x = { x = viewW - 52, y = 8, w = 44, h = 44 }
	local banner = { x = 8, y = 4, w = x.x - 8 - 8, h = 52 }
	local nameRect = { x = 14, y = 2, w = banner.w - 28, h = 26, size = 20 }
	local daysRect = { x = 14, y = 28, w = banner.w - 28, h = 22, size = 16 }
	local scroll = { x = 0, y = L.HEADER_H, w = viewW, h = math.max(0, panel.h - L.HEADER_H) }
	local inner = viewW - 2 * pad
	local bar = { x = pad, y = 8, w = inner, h = 28 }
	local by = bar.y + bar.h + 8
	local claim, premium, gridTop
	if viewW >= L.STACK_BELOW then
		local half = math.floor((inner - gap) / 2)
		claim = { x = pad, y = by, w = half, h = L.BUTTON_H }
		premium = { x = pad + half + gap, y = by, w = inner - half - gap, h = L.BUTTON_H }
		gridTop = by + L.BUTTON_H + 10
	else
		claim = { x = pad, y = by, w = inner, h = L.BUTTON_H }
		premium = { x = pad, y = by + L.BUTTON_H + 8, w = inner, h = L.BUTTON_H }
		gridTop = (hasPremium and premium.y + L.BUTTON_H or by + L.BUTTON_H) + 10
	end
	local step = SeasonTrack.TILE_W + gap
	local cols = math.max(1, math.floor((inner + gap) / step))
	local x0 = math.floor((viewW - (cols * step - gap)) / 2)
	local tileH = SeasonTrack.TILE_H + (hasPremium and SeasonTrack.PREMIUM_H or 0)
	local tiles = {}
	for i = 1, nTiers or 0 do
		local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
		tiles[i] = { x = x0 + c * step, y = gridTop + r * (tileH + gap), w = SeasonTrack.TILE_W, h = tileH }
	end
	local rows = math.ceil((nTiers or 0) / cols)
	local footerY = gridTop + (rows > 0 and rows * (tileH + gap) or 0) + 4
	local footer = { x = pad, y = footerY, w = inner, h = L.FOOTER_H }
	return { panel = panel, banner = banner, nameRect = nameRect, daysRect = daysRect, x = x, scroll = scroll, bar = bar, claim = claim, premium = premium,
		cols = cols, tiles = tiles, tileH = tileH, gridTop = gridTop, footer = footer, canvasH = footerY + L.FOOTER_H + 16 }
end

return SeasonLayout
