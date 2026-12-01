--[[
	Engine/ScorePacing.lua
	Pure numbers (tested) for how fast a hand's Patron beats play and how big the final flourish is. Presentation only,
	it never changes a score. Client/ScorePopup reads gap(), Client/Gameplay2ScoreFX reads flourish().

	ScorePacing.GAP = 0.45 s between Patron beats, left to right (Engine/GameSpeed.BASE.beat, the one pace table)
	ScorePacing.gap(repeats, fast, calm) -> seconds between beats: GAP at normal speed, GAP / 1.5 on Fast Forward, 0 in Calm mode.
	                                        The repeat count no longer changes it (a second speed-up on top of Fast made hands feel doubled).
	ScorePacing.nextRepeats(lastName, lastCount, name) -> how many times in a row this hand name was just played (1 = first)
	Beats already run left to right: Scoring applies the Patrons in seat order and PatronEvents keeps that order.
	ScorePacing.flourish(score, target) -> { level 0..4, burst, peak, extraHold } scaled by how far past the Target the round score is
	ScorePacing.skipGap()               -> 0 (a tap or click plays every remaining beat at once)
]]

local M = {}

local GameSpeed = require(script.Parent.GameSpeed)

M.GAP = GameSpeed.BASE.beat
M.FAST_CAP = GameSpeed.timing("beat", true) -- the Fast Forward beat (GAP / 1.5)

function M.gap(_repeats, fast, calm)
	return GameSpeed.dur(M.GAP, fast, calm)
end

function M.skipGap() return 0 end

function M.nextRepeats(lastName, lastCount, name)
	if name ~= nil and name == lastName then return (tonumber(lastCount) or 1) + 1 end
	return 1
end

-- level 0: under the Target, 1: reaches it, 2: 1.5x, 3: 2x, 4: 3x or more
local LEVELS = {
	{ min = 3.0, level = 4, burst = 18, peak = 1.5, extraHold = 0.6 },
	{ min = 2.0, level = 3, burst = 14, peak = 1.4, extraHold = 0.4 },
	{ min = 1.5, level = 2, burst = 12, peak = 1.32, extraHold = 0.2 },
	{ min = 1.0, level = 1, burst = 10, peak = 1.25, extraHold = 0 },
}

function M.flourish(score, target)
	score, target = tonumber(score), tonumber(target)
	if not score or not target or target <= 0 then return { level = 0, burst = 8, peak = 1.2, extraHold = 0 } end
	local ratio = score / target
	for _, l in ipairs(LEVELS) do
		if ratio >= l.min then return { level = l.level, burst = l.burst, peak = l.peak, extraHold = l.extraHold } end
	end
	return { level = 0, burst = 8, peak = 1.2, extraHold = 0 }
end

return M
