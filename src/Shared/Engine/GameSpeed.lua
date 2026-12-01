--[[
	Shared/Engine/GameSpeed.lua
	ONE place for the pace of the table. Pure numbers (tested), presentation only: nothing here touches a score, a Patron or the server.

	Normal speed is relaxed and readable (BASE below). Fast Forward (the Fast Forward Game Pass, Settings > Animation Speed > Fast) is
	exactly FAST_FACTOR (1.5) times faster: every duration it touches is BASE / 1.5, applied ONCE, at the point where the number is read.
	Nothing else may divide a duration again (no second divisor, no "fast" constant of its own). Calm mode (Reduce motion or Calm) stays
	instant: every duration is 0.

	GameSpeed.FAST_FACTOR          1.5
	GameSpeed.BASE                 { name = seconds } the normal pace of every timing the pace touches
	GameSpeed.isFast(animSpeed, owns)  true only when the setting is "fast" AND the player owns Fast Forward
	GameSpeed.factor(fast)         1 or FAST_FACTOR (the divisor ScorePopup.pace uses)
	GameSpeed.dur(seconds, fast, calm)   seconds / factor, 0 in calm mode
	GameSpeed.timing(name, fast, calm)   BASE[name] through dur
	GameSpeed.all(fast, calm)      every BASE timing at that pace
]]

local M = {}

M.FAST_FACTOR = 1.5

M.BASE = {
	beat = 0.45, -- one Patron beat, and how long one scoring card or extra line holds before the next
	entryHold = 0.9, -- a base hand line (hand name, Chips x Mult) stays up
	flight = 0.4, -- a card flying: lift off the hand, to the table, to the discard pile
	anticipation = 0.4, -- a short breath before a big xmult lands
	finale = 1.0, -- the tally lingers on the final number before the cards clear
	tallyHold = 1.0, -- the centre score stays after the slam
	slam = 0.45, -- the centre score slams in (up 0.2, settle 0.25)
	bannerHold = 1.5, -- the Round Complete banner stays up
	bannerFadeIn = 0.25,
	bannerFadeOut = 0.4,
	guideTurn = 0.18, -- How to Play: a page slides and fades in
	guideGlow = 0.7, -- How to Play: the one soft glow on an After card
	roadBounce = 0.5, -- the Tavern Road 'You are here' arrow bobs one way
	roadGlow = 0.9, -- the Tavern Road current stop glow breathes one way
	winHoldMax = 3.0, -- a win sound plays this long before it fades out for the Shop sting and bed (Engine/AudioSequencer)
	winFade = 0.4, -- the fade out of a win sound that ran past winHoldMax
	winGap = 0.25, -- quiet between the end of a win sound and the Shop sting or music
	winSkipFade = 0.25, -- a skipped win screen fades its sound out this fast
	tipFade = 0.1, -- the Boss portrait tooltip fades in and out (Engine/BossTooltipLayout)
}

function M.isFast(animSpeed, owns)
	return animSpeed == "fast" and owns == true
end

function M.factor(fast)
	return fast and M.FAST_FACTOR or 1
end

function M.dur(seconds, fast, calm)
	if calm then return 0 end
	return (tonumber(seconds) or 0) / M.factor(fast)
end

function M.timing(name, fast, calm)
	local base = M.BASE[name]
	if base == nil then return nil end
	return M.dur(base, fast, calm)
end

function M.all(fast, calm)
	local out = {}
	for k in pairs(M.BASE) do out[k] = M.timing(k, fast, calm) end
	return out
end

return M
