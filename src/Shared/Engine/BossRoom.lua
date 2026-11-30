--[[
	Shared/Engine/BossRoom.lua
	Pure numbers and words (tested) for how a Boss Round changes the room, and for the Blind text around it.
	Client/BossRoomFX plays the room change; Client/RoundSelect and Client/BossCardFX read the words.

	BossRoom.tint(calm)           -> { color, transparency, fadeIn, fadeOut, edge }   crimson wash over the table, edge vignette strength
	BossRoom.bannedNow(state)     -> true when this Night's Boss was banned with a Rule Ban
	BossRoom.ruleLine(state, boss)-> the rule text the Blind shows: the rule, or a plain "banned" line once it is gone
	BossRoom.publicRule(state, mod) -> id/name/description for the client, blank and banned = true once banned
	BossRoom.publicScout(state, card) -> the Scout card with name and line removed once banned
	BossRoom.bannedCard(state)    -> name, rule for the in-round Boss card and plate once banned ("Boss Round", "Rule banned"), else nil, nil
	BossRoom.banFade(calm)        -> seconds the rule text fades in with, 0 in Calm mode (no tween at all)
	BossRoom.keyNote(state)       -> the line Round Select shows when winning this Night earns a Key, or nil
	BossRoom.outMarksOn(state)    -> true only while a round is being played under a Boss rule
	BossRoom.dress(calm)          -> the big room change: stronger wash and edges, two ember corner lights, a crimson rope around the table
	                                 (Client/BossRoomDress draws it); pulse = seconds of one breath of the lights, nil in Calm mode (no tween)
	BossRoom.branchKeyNote(state) -> the line Round Select shows on the last round of a region's last Night (a Key for the first clear), or nil
]]

local M = {}

M.COLOR = { 58, 10, 18 }
M.TRANSPARENCY = 0.6 -- a clearly red table, cards and plates stay on top of it
M.EDGE_STRENGTH = 0.55
M.FADE_IN = 0.7
M.FADE_OUT = 0.45
M.BAN_FADE = 0.35
M.BANNED_LINE = "Rule banned. This Boss has no rule tonight."
M.RULE_BANNED = "Rule banned" -- what the in-round Boss card and plate say in place of the rule
M.BANNED_NAME = "Boss Round" -- the rule's name is gone with it: the card is titled by the round

function M.tint(calm)
	return {
		color = { M.COLOR[1], M.COLOR[2], M.COLOR[3] },
		transparency = M.TRANSPARENCY,
		edge = M.EDGE_STRENGTH,
		fadeIn = calm and 0 or M.FADE_IN, -- 0 means place it at once, no tween
		fadeOut = calm and 0 or M.FADE_OUT,
	}
end

-- The bigger room change of a Boss Round (tint lives in M.tint). Lights are soft diagonal glows in the top corners (size = fraction of the
-- table width and height), the rope is a thin crimson frame just inside the table edge. Everything is display only and sits under the cards.
M.DRESS = {
	lightColor = { 220, 56, 36 },
	lightStrength = 0.5, -- opacity of the glow at the corner
	lightSize = { w = 0.34, h = 0.42 },
	lightPulse = 2.8, -- seconds for one breath (there and back); Calm mode holds still
	ropeColor = { 150, 24, 28 },
	ropeThickness = 3,
	ropeTransparency = 0.35,
	ropeInset = 6, -- pixels in from the table edge
}

function M.dress(calm)
	local d = M.DRESS
	return {
		lightColor = { d.lightColor[1], d.lightColor[2], d.lightColor[3] },
		lightStrength = d.lightStrength,
		lightSize = { w = d.lightSize.w, h = d.lightSize.h },
		ropeColor = { d.ropeColor[1], d.ropeColor[2], d.ropeColor[3] },
		ropeThickness = d.ropeThickness,
		ropeTransparency = d.ropeTransparency,
		ropeInset = d.ropeInset,
		pulse = (not calm) and d.lightPulse or nil, -- nil means no tween at all
		pulseTo = 0.72, -- the lights breathe between lightStrength and this much of it
		fadeIn = calm and 0 or M.FADE_IN,
		fadeOut = calm and 0 or M.FADE_OUT,
	}
end

function M.bannedNow(state)
	return type(state) == "table" and state.bannedBossNight ~= nil and state.bannedBossNight == state.night
end

function M.ruleLine(state, boss)
	if M.bannedNow(state) then return M.BANNED_LINE end
	return type(boss) == "table" and tostring(boss.description or "") or ""
end

-- What the client may see of the Night's boss rule. A banned rule is gone from the data itself: no name, no text, only the
-- id (for the portrait) and banned = true, so no screen (card, banner, Counter, Journey) can show it by accident.
function M.publicRule(state, mod)
	if type(mod) ~= "table" then return nil end
	if M.bannedNow(state) then
		return { id = mod.id, name = "", description = "", banned = true }
	end
	return { id = mod.id, name = mod.name, description = mod.description }
end

-- The Boss Scout card the client gets: the same, with the rule name and line removed once banned.
function M.publicScout(state, card)
	if type(card) ~= "table" then return nil end
	local banned = M.bannedNow(state)
	if banned then
		return { id = card.id, name = "", rules = {}, line = "", icon = card.icon, banned = true }
	end
	card.banned = false
	return card
end

-- The Boss card and plate IN the round: the boss round of a Night whose rule was banned. They stay on screen (the boss round is still the
-- hard one, its target keeps the Night's base number) and say "Rule banned" instead of vanishing. Returns name, rule, or nil, nil.
function M.bannedCard(state)
	if type(state) ~= "table" or state.bossModifier ~= nil or not M.bannedNow(state) then return nil, nil end
	if (state.round or 0) < 3 or state.isBossRound == false then return nil, nil end
	return M.BANNED_NAME, M.RULE_BANNED
end

function M.banFade(calm)
	return calm and 0 or M.BAN_FADE
end

-- Keys come from winning a run and from the first clear of a new biome (Engine/Keys). The final Night's last round is the win.
function M.keyNote(state)
	if type(state) ~= "table" then return nil end
	local cap = tonumber(state.nightCap)
	if not cap or cap >= 999 or state.night ~= cap then return nil end
	local last = (state.config and state.config.roundsPerNight) or 3
	if (state.round or 1) ~= last then return nil end
	return "Clear this round to win the run and earn a Key."
end

-- Keys also come from the first clear of a region at its last Night (Engine/BiomeRewards.recordBiomeCleared). The route says which Night that is;
-- the final Night of the run keeps keyNote's win line. A region already cleared still shows this line: the line says "first".
function M.branchKeyNote(state)
	if type(state) ~= "table" or M.keyNote(state) ~= nil then return nil end
	local route, night = state.worldRoute, tonumber(state.night)
	if type(route) ~= "table" or not night or night < 1 or route[night] == nil then return nil end
	local last = (state.config and state.config.roundsPerNight) or 3
	if (state.round or 1) ~= last then return nil end
	local ok, BR = pcall(function() return require(script.Parent.BiomeRewards) end)
	if not ok or type(BR) ~= "table" or not BR.isBranchEnd then return nil end
	local okE, isEnd = pcall(BR.isBranchEnd, route, night)
	if not okE or not isEnd then return nil end
	local okW, WM = pcall(function() return require(script.Parent.WorldMap) end)
	local region = okW and WM.regionOf and WM.regionOf(route[night]) or nil
	local row = region and BR.Rows and BR.Rows[region] or nil
	if not row or #(row.reward or {}) == 0 then return nil end -- the road itself pays nothing, so it earns no Key
	return "Last stop of this region. Clear it the first time to earn a Key."
end

function M.outMarksOn(state)
	return type(state) == "table" and state.phase == "playing" and state.bossModifier ~= nil
end

return M
