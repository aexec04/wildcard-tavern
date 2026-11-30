--[[
	Shared/Engine/DailyPlateLayout.lua
	Vertical rows of the Daily Rewards plate (Client/DailyRewardsPanel reads them). The streak line sits on its own row
	clear of the title band, then the day cards, and the "Next reward" and timer lines are centred in the space left
	above the bottom margin. Pure Lua.

	DailyPlateLayout.rows() -> { streak = {y,h}, ladder = {y,h}, next = {y,h}, countdown = {y,h}, bottom }
]]
local DailyPlateLayout = {}

DailyPlateLayout.PANEL_H = 360
DailyPlateLayout.BAND_BOTTOM = 56 -- TitleBand: 4 px inset plus its 52 px height
DailyPlateLayout.STREAK_GAP = 8
DailyPlateLayout.STREAK_H = 24
DailyPlateLayout.LADDER_H = 168
DailyPlateLayout.NEXT_H = 28
DailyPlateLayout.COUNT_H = 26
DailyPlateLayout.MARGIN = 16

DailyPlateLayout.PANEL_W = 760
DailyPlateLayout.NARROW_W = 700 -- a panel narrower than this (a phone) has a shorter ladder and a taller Next reward line
DailyPlateLayout.NARROW_LADDER_H = 150
DailyPlateLayout.NARROW_NEXT_H = 40 -- room for two 15 px lines: "Next reward: Card back: Festival Ribbon"
DailyPlateLayout.TILE_W = 96
DailyPlateLayout.TILE_GAP = 8
DailyPlateLayout.SIDE_MARGIN = 8

-- The panel as big as the window allows: 8 px clear each side. narrow = a phone width.
function DailyPlateLayout.panel(viewW, viewH)
	local L = DailyPlateLayout
	local w = math.min(L.PANEL_W, (viewW or L.PANEL_W) - 2 * L.SIDE_MARGIN)
	local h = math.min(L.PANEL_H, (viewH or L.PANEL_H) - 2 * L.SIDE_MARGIN)
	return { w = w, h = h, narrow = w < L.NARROW_W }
end

-- rows(panelH, narrow): defaults give the full 760 x 360 plate
function DailyPlateLayout.rows(panelH, narrow)
	local L = DailyPlateLayout
	panelH = panelH or L.PANEL_H
	local ladderH = narrow and L.NARROW_LADDER_H or L.LADDER_H
	local nextH = narrow and L.NARROW_NEXT_H or L.NEXT_H
	local streakY = L.BAND_BOTTOM + L.STREAK_GAP
	local ladderY = streakY + L.STREAK_H + 10
	local free0 = ladderY + ladderH
	local free1 = panelH - L.MARGIN
	local text = nextH + L.COUNT_H
	local gap = math.max(0, math.floor((free1 - free0 - text) / 3))
	local nextY = free0 + gap
	return {
		streak = { y = streakY, h = L.STREAK_H },
		ladder = { y = ladderY, h = ladderH },
		next = { y = nextY, h = nextH },
		countdown = { y = nextY + nextH + gap, h = L.COUNT_H },
		bottom = panelH - L.MARGIN,
	}
end

return DailyPlateLayout
