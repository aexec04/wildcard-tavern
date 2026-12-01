--[[
	Shared/Engine/SortPlateRules.lua
	What the Rank and Suit controls draw, as pure rules (Client/SortToggle and Client/SortPlateChrome call these, the tests call them).
	A Rank or Suit plate shows exactly ONE frame: the painted picture once it has loaded, or, while it loads or if it never does, one
	flat dark plate with a gold edge. Never both, and never the chip chrome (track, ring, divider) of the old shared Rank | Suit pill.

	SortPlateRules.chip(mode)            -> { track, ring, divider }         the shared pill: only the unplated, unsplit chip draws them
	SortPlateRules.plate(split, state, on) -> { flatFill, goldFrame, pickLine, wordGold }   state: nil | "loading" | "loaded" | "failed"
	SortPlateRules.fallback(state)       -> true while the flat plate must carry the look (anything but "loaded")
	SortPlateRules.wordColor(on)         -> {r,g,b}   cream when idle, gold when picked (both over 4.5:1 on the dark wood)
]]
local M = {}

M.CREAM = { 250, 240, 220 }
M.GOLD = { 240, 196, 92 }

function M.fallback(state)
	return state ~= "loaded"
end

-- mode = { split = bool, flat = bool, plated = bool }
function M.chip(mode)
	mode = mode or {}
	local own = not mode.split and not mode.plated -- a plate of the painted table (split halves, or one plate under the toggle) has no pill of its own
	return { track = own, ring = own and not mode.flat, divider = own and not mode.flat }
end

function M.plate(split, state, on)
	local fb = M.fallback(state)
	return {
		flatFill = split and fb,
		goldFrame = split and fb,
		pickLine = (split and fb) or (not split and on == true),
		wordGold = on == true,
	}
end

function M.wordColor(on)
	return on and M.GOLD or M.CREAM
end

return M
