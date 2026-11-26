--[[
	Shared/Engine/BossRoom.lua
	Pure numbers and words (tested) for how a Boss Round changes the room, and for the Blind text around it.
	Client/BossRoomFX plays the room change; Client/RoundSelect and Client/BossCardFX read the words.

	BossRoom.tint(calm)           -> { color, transparency, fadeIn, fadeOut, edge }   crimson wash over the table, edge vignette strength
	BossRoom.bannedNow(state)     -> true when this Night's Boss was banned with a Rule Ban
	BossRoom.ruleLine(state, boss)-> the rule text the Blind shows: the rule, or a plain "banned" line once it is gone
	BossRoom.publicRule(state, mod) -> id/name/description for the client, blank and banned = true once banned
	BossRoom.publicScout(state, card) -> the Scout card with name and line removed once banned
	BossRoom.banFade(calm)        -> seconds the rule text fades in with, 0 in Calm mode (no tween at all)
	BossRoom.keyNote(state)       -> the line Round Select shows when winning this Night earns a Key, or nil
	BossRoom.outMarksOn(state)    -> true only while a round is being played under a Boss rule
]]

local M = {}

M.COLOR = { 58, 10, 18 }
M.TRANSPARENCY = 0.74
M.EDGE_STRENGTH = 0.38
M.FADE_IN = 0.7
M.FADE_OUT = 0.45
M.BAN_FADE = 0.35
M.BANNED_LINE = "Rule banned. This Boss has no rule tonight."

function M.tint(calm)
	return {
		color = { M.COLOR[1], M.COLOR[2], M.COLOR[3] },
		transparency = M.TRANSPARENCY,
		edge = M.EDGE_STRENGTH,
		fadeIn = calm and 0 or M.FADE_IN, -- 0 means place it at once, no tween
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

function M.outMarksOn(state)
	return type(state) == "table" and state.phase == "playing" and state.bossModifier ~= nil
end

return M
