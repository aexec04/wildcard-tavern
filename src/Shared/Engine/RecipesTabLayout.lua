--[[
	Shared/Engine/RecipesTabLayout.lua
	The ONE layout of the Counter's My Recipes tab, used by the live UI (Client/Shop, Client/RecipeCards) and by its tests. Pure.

	From top to bottom, clear of everything on the top row (tabs, Tips plate, Next boss banner, corner icons):
	  1. the "Recipe box: n/m" chip, on its own row, left edge on the panel's
	  2. the info panel: title ("Recipes 0/2"), what Recipes are, the last Recipe used, and, when the box is empty, the empty line INSIDE the
	     panel, all with 12 px of padding and text of 15 px or more
	  3. the list of Recipe cards (RecipeCards), scrolling under the panel

	  RecipesTabLayout.headerRows(view, w)          -> { w, h, title, explain, last, empty } rects inside a panel w px wide
	  RecipesTabLayout.compute(W, H, view, opts)    -> { screen, tabs, banner, purse, icons, zone, chip, panel, rows, listTop, listLeft, listW }
	      W, H     the Counter frame size
	      view     Engine/RecipeTray.view(state, ctx)
	      opts     { chipText = "Recipe box: 0/2", noMarlo = bool, room = bool }  (the same flags Client/ShopStage hands tabZone)
	All rects are { x, y, w, h } in Counter frame pixels.
]]

local ShopSceneLayout = require(script.Parent.ShopSceneLayout)
local RecipeTray = require(script.Parent.RecipeTray)

local M = {}

M.TEXT, M.LINE_H, M.TITLE_SIZE = RecipeTray.HEAD_TEXT, RecipeTray.HEAD_LINE_H, RecipeTray.HEAD_TITLE_SIZE
M.PAD, M.GAP = RecipeTray.HEAD_PAD, 8 -- padding inside the panel; space between the rows
M.CHIP_H, M.CHIP_CHAR_W = 30, 9
M.PANEL_MAX_W = RecipeTray.CARD_MAX_W
M.headerRows = RecipeTray.headerRows -- the panel's rows come from RecipeTray, so RecipeCards (no Engine require) draws the same ones
M.lines = RecipeTray.wrapLines

local function bottomOf(r) return r.y + r.h end

function M.compute(W, H, view, opts)
	opts = opts or {}
	local zone, r = ShopSceneLayout.tabZone(W, H, opts.noMarlo == true, opts.room == true)
	W, H = math.max(W, ShopSceneLayout.FLOOR_W), math.max(H, ShopSceneLayout.FLOOR_H)
	-- everything on the top row, and the corner icons when the zone reaches them: the chip starts below all of it
	local top = math.max(bottomOf(r.tabs), bottomOf(r.nextBoss), bottomOf(r.purse), ShopSceneLayout.TAB_TOP - M.GAP)
	local iconsInZone = r.icons.x < zone.x + zone.w and r.icons.x + r.icons.w > zone.x
	if iconsInZone then top = math.max(top, bottomOf(r.icons)) end
	top = top + M.GAP

	local panelW = math.min(zone.w - 14, M.PANEL_MAX_W) -- 14: the list's scroll bar and a margin
	panelW = math.max(panelW, 188)
	local chipText = opts.chipText or "Recipe box: 0/0 (full)"
	local chipW = math.min(#chipText * M.CHIP_CHAR_W + 20, panelW)
	local chipLines = M.lines(chipText, chipW - 20)
	local chip = { x = zone.x, y = top, w = chipW, h = math.max(M.CHIP_H, chipLines * M.LINE_H + 10) }
	local rows = M.headerRows(view, panelW)
	local panel = { x = zone.x, y = bottomOf(chip) + M.GAP, w = panelW, h = rows.h }
	return {
		screen = { x = 0, y = 0, w = W, h = H },
		tabs = r.tabs, banner = r.nextBoss, purse = r.purse, icons = r.icons, zone = zone,
		chip = chip, panel = panel, rows = rows,
		listTop = panel.y, listLeft = zone.x, listW = panelW,
	}
end

return M
