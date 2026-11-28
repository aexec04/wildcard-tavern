--[[
	RunBeats.lua
	Rules for the three short story beats of a run, as plain data (Client/RunBeats draws them):

	  (the Boss Round intro already lives in Client/Gameplay2MomentsFX.introCinematic with the boss_intro cue; not repeated here)
	  night_clear  the last Night is won: confetti, lanterns, "You cleared <boss>" plate before the Run Over summary
	  run_start    a new run begins: the door opens and the player sits down, before the first Round Select

	Every beat: one click or Escape skips, it ends by itself in under 4 seconds (HARD_TIMEOUT is the safety net), Calm mode and
	Reduce motion snap to the end, and it plays once per key (so a rejoin or a repeated state never replays it).
	Pure Lua. Kid safe, no em dashes.

	RunBeats.plan(kind, data) -> { kind, cue, seconds, title, line, sub } | nil
	RunBeats.newTracker() -> { claim(key) -> bool, reset() }   claim is true the first time only
	RunBeats.key(kind, state) -> string | nil
	RunBeats.effectiveSeconds(plan, calm) -> 0 when calm (snap), else plan.seconds
]]

local RunBeats = {}

RunBeats.MAX_SECONDS = 4 -- a beat's own length stays under this
RunBeats.HARD_TIMEOUT = 6 -- the client destroys a beat after this no matter what

-- Cue names go through Client/Cue, which stays silent for a name with no id.
RunBeats.CUES = { night_clear = "night_clear", run_start = "run_start" }
RunBeats.SECONDS = { night_clear = 3.4, run_start = 3.0 }

local function clean(s, fallback)
	if type(s) ~= "string" or s == "" then return fallback end
	return (s:gsub("%-%-", " "):gsub("\226\128\148", " "))
end

function RunBeats.key(kind, state)
	if type(state) ~= "table" then return nil end
	local night = tostring(state.night or 1)
	if kind == "night_clear" then
		return state.wonRun == true and ("won:" .. night) or nil
	elseif kind == "run_start" then
		if (tonumber(state.night) or 1) ~= 1 or (tonumber(state.round) or 1) ~= 1 then return nil end
		return "start:" .. tostring(state.runId or state.seed or "run")
	end
	return nil
end

function RunBeats.plan(kind, data)
	local seconds = RunBeats.SECONDS[kind]
	if not seconds then return nil end
	data = data or {}
	local p = { kind = kind, cue = RunBeats.CUES[kind], seconds = math.min(seconds, RunBeats.MAX_SECONDS - 0.1) }
	if kind == "night_clear" then
		p.title = "You cleared " .. clean(data.name, "the Gilded Knave")
		p.line = "The whole tavern is cheering."
		p.sub = "Night cleared"
	else
		p.title = "Welcome to the tavern"
		p.line = "Take a seat. Your first Night is waiting."
		p.sub = "A new run"
	end
	return p
end

function RunBeats.effectiveSeconds(plan, calm)
	if not plan then return 0 end
	return calm and 0 or plan.seconds
end

function RunBeats.newTracker()
	local seen = {}
	return {
		claim = function(key)
			if key == nil or seen[key] then return false end
			seen[key] = true
			return true
		end,
		reset = function() seen = {} end,
	}
end

return RunBeats
