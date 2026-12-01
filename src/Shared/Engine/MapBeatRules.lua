--[[
	Shared/Engine/MapBeatRules.lua
	Pure rules for the map beat: the short "Night N cleared" toast after a cleared Night (Client/MapBeat draws it, at most TOAST_MAX seconds), and the
	data of a road fork (Client/RoadChoice draws it). No Roblox types.

	Beat
	  newTracker()        -> { claim(state) -> clearedNight | nil, reset() }   one beat per new Night, never for Night 1, never mid choice
	  plan(calm)          -> { walk, nameStart, fade, hold, total }   seconds; Calm mode and Reduce motion plan 0 walk and 0 fade (snap to the end)
	  newBeat(calm, onDone) -> beat with tick(dt), skip(), finish(reason), view() -> { hero, name, done, reason }
	                          hero 0..1 is how far along the road, name 0..1 is the region name's opacity.
	                          Ends by itself at plan.total, on skip, or at HARD_TIMEOUT whatever happens; onDone(reason) runs exactly once.
	  regionName(night, route) -> the name shown for a Night: its road stop's region when the road is known, else the Night's map name
	  isCalm(settings)    -> true when reduceShake or reduceMotion is on

	Fork
	  forkRoutes(state)   -> list of { stopId, name, icon, region, regionName, rewardIcon, rewardName, hint } for a pending fork, or nil
	  validRoadId(id)     -> true for a plausible stop id string (the server checks this before WorldMap.chooseRoad)
]]

local JourneyMap = require(script.Parent.JourneyMap)
local WorldMap = require(script.Parent.WorldMap)
local BiomeRewards = require(script.Parent.BiomeRewards)

local M = {}

M.HARD_TIMEOUT = 6 -- seconds: the beat is destroyed after this no matter what
M.TOAST_MAX = 1.5 -- seconds: the Night cleared toast never stays longer
M.WALK = 0.6
M.FADE = 0.3
M.HOLD = 0.6
M.CALM_HOLD = 1.0 -- Calm: the end picture shows still for this long

local function clean(s, fallback)
	if type(s) ~= "string" or s == "" then return fallback end
	return (s:gsub("%-%-", " "):gsub("\226\128\148", " "))
end

function M.isCalm(settings)
	return type(settings) == "table" and (settings.reduceShake == true or settings.reduceMotion == true)
end

function M.regionName(night, route)
	night = math.max(1, math.floor(tonumber(night) or 1))
	local id = type(route) == "table" and route[night] or nil
	local stop = id and WorldMap.Stops[id]
	local region = stop and WorldMap.Regions[stop.region]
	if region then return region.name end
	local def = JourneyMap.getNight(night)
	return clean(def and def.name, "The Endless Road")
end

function M.newTracker()
	local last = 0
	local t = {}
	function t.claim(state)
		if type(state) ~= "table" or state.phase ~= "roundSelect" then return nil end
		local night = math.floor(tonumber(state.night) or 1)
		if night <= 1 then last = 0 return nil end -- a new run starts the count again
		if state.round ~= 1 or state.choice or last == night then return nil end
		last = night
		return night - 1
	end
	function t.reset() last = 0 end
	return t
end

function M.plan(calm)
	if calm then
		return { walk = 0, nameStart = 0, fade = 0, hold = M.CALM_HOLD, total = M.CALM_HOLD }
	end
	local nameStart = M.WALK * 0.6
	local total = math.max(M.WALK, nameStart + M.FADE) + M.HOLD
	return { walk = M.WALK, nameStart = nameStart, fade = M.FADE, hold = M.HOLD, total = math.min(total, M.HARD_TIMEOUT - 0.5) }
end

local function ease(t)
	t = math.max(0, math.min(1, t))
	return t * t * (3 - 2 * t)
end

function M.newBeat(calm, onDone)
	local p = M.plan(calm)
	local b = { plan = p, t = 0, done = false, reason = nil }
	function b.finish(reason)
		if b.done then return end
		b.done, b.reason = true, reason or "finished"
		if onDone then onDone(b.reason) end
	end
	function b.skip() b.finish("skipped") end
	function b.tick(dt)
		if b.done then return end
		b.t = b.t + math.max(0, tonumber(dt) or 0)
		if b.t >= M.HARD_TIMEOUT then
			b.finish("timeout")
		elseif b.t >= p.total then
			b.finish("finished")
		end
	end
	function b.view()
		if b.done or p.walk == 0 then return { hero = 1, name = 1, done = b.done, reason = b.reason } end
		local name = p.fade > 0 and ease((b.t - p.nameStart) / p.fade) or 1
		return { hero = ease(b.t / p.walk), name = name, done = false }
	end
	return b
end

-- ===== Fork =====

local KIND_ICON = { cardBack = "\240\159\131\143", set = "\240\159\142\180", patron = "\240\159\167\153", recipe = "\240\159\141\178", badge = "\240\159\143\133", title = "\240\159\147\156" }
M.KIND_ICON = KIND_ICON

function M.validRoadId(id)
	return type(id) == "string" and #id >= 1 and #id <= 40 and id:match("^[%w_]+$") ~= nil
end

local function headline(regionKey)
	local row = BiomeRewards.Rows[regionKey]
	local first = row and row.reward and row.reward[1]
	if not first then return "\240\159\151\186", "A quiet road, no keepsake" end
	return KIND_ICON[first.kind] or "\240\159\142\129", BiomeRewards.label(first)
end

function M.forkRoutes(state)
	local choices = WorldMap.pendingChoices(state)
	if type(choices) ~= "table" or #choices < 2 then return nil end
	local out = {}
	for _, id in ipairs(choices) do
		local stop = WorldMap.Stops[id]
		if stop then
			local region = WorldMap.Regions[stop.region]
			local icon, name = headline(stop.region)
			out[#out + 1] = { stopId = id, name = stop.name, icon = stop.icon, region = stop.region,
				regionName = region and region.name or "", rewardIcon = icon, rewardName = name, hint = stop.hint or "" }
		end
	end
	return #out >= 2 and out or nil
end

return M
