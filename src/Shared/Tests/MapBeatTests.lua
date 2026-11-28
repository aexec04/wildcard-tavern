--[[
	Shared/Tests/MapBeatTests.lua
	Tests for Engine/MapBeatRules (the map beat after a cleared Night and the road fork data) and for the client files that use it.
	Registered by one line near the end of EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local function readFile(path)
	if not (io and io.open) then return nil end
	local f = io.open(path, "r")
	if not f then return nil end
	local s = f:read("a")
	f:close()
	return s
end

table.insert(tests, { name = "MapBeat: one beat per new Night, never Night 1, never mid choice, a new run starts again", fn = function()
	local R = require(Engine.MapBeatRules)
	local t = R.newTracker()
	eq(t.claim({ phase = "roundSelect", night = 1, round = 1 }), nil, "no beat on Night 1")
	eq(t.claim({ phase = "playing", night = 2, round = 1 }), nil, "no beat while playing")
	eq(t.claim({ phase = "roundSelect", night = 2, round = 2 }), nil, "only the first Round Select of a Night")
	eq(t.claim({ phase = "roundSelect", night = 2, round = 1, choice = {} }), nil, "never over a pending choice")
	eq(t.claim({ phase = "roundSelect", night = 2, round = 1 }), 1, "Night 2 plays the walk away from Night 1")
	eq(t.claim({ phase = "roundSelect", night = 2, round = 1 }), nil, "a repeated state never replays it")
	eq(t.claim({ phase = "roundSelect", night = 3, round = 1 }), 2, "Night 3 plays again")
	eq(t.claim(nil), nil, "no state, no beat")
	t.claim({ phase = "roundSelect", night = 1, round = 1 })
	eq(t.claim({ phase = "roundSelect", night = 3, round = 1 }), 2, "a new run counts from the start")
end })

table.insert(tests, { name = "MapBeat: sequencing runs walk then name then hold, finishes once, under the hard timeout", fn = function()
	local R = require(Engine.MapBeatRules)
	local done, reason = 0, nil
	local b = R.newBeat(false, function(r) done = done + 1 reason = r end)
	ok(R.HARD_TIMEOUT == 6, "hard timeout is 6 s")
	ok(b.plan.total < R.HARD_TIMEOUT and b.plan.total > b.plan.walk, "plan is shorter than the timeout and longer than the walk")
	local v = b.view()
	eq(v.hero, 0, "hero starts at the cleared Night")
	eq(v.name, 0, "name starts hidden")
	b.tick(b.plan.walk / 2)
	v = b.view()
	ok(v.hero > 0 and v.hero < 1, "hero is on the road")
	b.tick(b.plan.walk)
	v = b.view()
	eq(v.hero, 1, "hero arrives")
	ok(v.name > 0, "the region name has started to show")
	b.tick(b.plan.total)
	eq(done, 1, "finishes once")
	eq(reason, "finished")
	b.tick(10)
	b.skip()
	b.finish("timeout")
	eq(done, 1, "nothing finishes it twice")
	local v2 = b.view()
	ok(v2.done and v2.hero == 1 and v2.name == 1, "a finished beat reads as the end picture")
end })

table.insert(tests, { name = "MapBeat: one click skips at once, a stalled beat is cut at the hard timeout, bad ticks are ignored", fn = function()
	local R = require(Engine.MapBeatRules)
	local reason
	local b = R.newBeat(false, function(r) reason = r end)
	b.tick(0.3)
	b.skip()
	eq(reason, "skipped", "skip ends it")
	ok(b.done, "done after skip")
	-- a beat whose plan never completes still ends at the timeout (the plan total is only the happy path)
	local c = R.newBeat(false, function(r) reason = r end)
	c.plan.total = 99
	c.tick(R.HARD_TIMEOUT - 0.01)
	ok(not c.done, "still running just before the timeout")
	c.tick(0.02)
	eq(reason, "timeout", "ends at the hard timeout")
	local d = R.newBeat(false)
	d.tick(-5) d.tick("x") d.tick(nil)
	eq(d.t, 0, "negative or non number ticks add nothing")
	d.finish()
	ok(d.done, "finish works without a callback")
end })

table.insert(tests, { name = "MapBeat: Calm mode and Reduce motion plan no movement and show the end picture", fn = function()
	local R = require(Engine.MapBeatRules)
	ok(R.isCalm({ reduceShake = true }) and R.isCalm({ reduceMotion = true }), "either setting is calm")
	ok(not R.isCalm({}) and not R.isCalm(nil) and not R.isCalm({ reduceShake = false }), "neither is not calm")
	local p = R.plan(true)
	eq(p.walk, 0, "no walk")
	eq(p.fade, 0, "no fade")
	ok(p.total <= 1.5 and p.total > 0, "the end picture holds briefly")
	local b = R.newBeat(true)
	local v = b.view()
	ok(v.hero == 1 and v.name == 1, "snapped to the end at the very first frame")
	b.tick(p.total)
	ok(b.done, "ends by itself")
end })

table.insert(tests, { name = "MapBeat: region names come from the road when known, else the Night's map name, and read clean", fn = function()
	local R = require(Engine.MapBeatRules)
	local JourneyMap = require(Engine.JourneyMap)
	eq(R.regionName(1), JourneyMap.getNight(1).name, "no road falls back to the Night name")
	eq(R.regionName(2, { "dusty_road", "wildflower_meadow" }), "Wildflower Meadow", "a chosen stop names its region")
	eq(R.regionName(3, { "dusty_road", "wildflower_meadow" }), JourneyMap.getNight(3).name, "an unchosen Night falls back")
	for n = 1, 12 do
		local s = R.regionName(n)
		ok(type(s) == "string" and s ~= "" and not s:find("--", 1, true) and not s:find("\226\128\148", 1, true) and not s:lower():find("balatro", 1, true), "clean name for Night " .. n)
	end
end })

table.insert(tests, { name = "Road fork: both roads show name, region and a reward icon with its name, only for a pending fork", fn = function()
	local R = require(Engine.MapBeatRules)
	local WorldMap = require(Engine.WorldMap)
	local state = { night = 3, worldRoute = { "dusty_road", "wildflower_meadow" } }
	local routes = R.forkRoutes(state)
	ok(routes and #routes == #WorldMap.choicesAfter("wildflower_meadow") and #routes >= 2, "every road of the fork is listed")
	for i, r in ipairs(routes) do
		eq(r.stopId, WorldMap.choicesAfter("wildflower_meadow")[i], "same order as the server's choices")
		ok(r.name ~= "" and r.regionName ~= "" and r.rewardIcon ~= "" and r.rewardName ~= "", "name, region, reward icon and reward name for " .. r.stopId)
		for _, str in ipairs({ r.name, r.regionName, r.rewardName, r.hint }) do
			ok(not str:find("--", 1, true) and not str:find("\226\128\148", 1, true) and not str:lower():find("balatro", 1, true), "clean text: " .. str)
		end
	end
	ok(routes[1].rewardName ~= routes[2].rewardName, "the two roads pay differently, so the choice has a payoff")
	eq(R.forkRoutes({ night = 3, worldRoute = { "dusty_road", "wildflower_meadow", "garden_terrace" } }), nil, "a road already picked has no fork")
	eq(R.forkRoutes({ night = 2, worldRoute = { "dusty_road" } }), nil, "a plain road has no fork")
	eq(R.forkRoutes(nil), nil)
	eq(R.forkRoutes({ night = "x", worldRoute = 5 }), nil)
end })

table.insert(tests, { name = "Road fork: the server only accepts plain stop ids and WorldMap still decides which road is taken", fn = function()
	local R = require(Engine.MapBeatRules)
	local WorldMap = require(Engine.WorldMap)
	ok(R.validRoadId("garden_terrace"), "a real id passes")
	for _, bad in ipairs({ 5, true, {}, "", "a b", "../x", ("x"):rep(41), "id;drop", "caf\195\169" }) do
		ok(not R.validRoadId(bad), "rejects " .. tostring(bad))
	end
	local state = { night = 3, worldRoute = { "dusty_road", "wildflower_meadow" } }
	local good, why = WorldMap.chooseRoad(state, "mountain_pass", "roundSelect")
	ok(not good and why == "not_next", "a well formed id that is not on the fork is still refused by the rules")
	ok(WorldMap.chooseRoad(state, "desert_dunes", "roundSelect"), "an id on the fork is taken")
	eq(state.worldRoute[3], "desert_dunes", "the server's route holds the pick")
	local src = readFile("src/Server/init.server.lua")
	if src then
		local a = src:find("Rem.ChooseRoad.OnServerEvent", 1, true)
		local seg = src:sub(a, a + 900)
		ok(seg:find("RateLimit.allow", 1, true) and seg:find("validRoadId", 1, true) and seg:find("WorldMap.chooseRoad", 1, true), "handler rate limits, validates the payload, then asks the road rules")
	end
end })

table.insert(tests, { name = "MapBeat client: skip by click or Escape, no tweens, 6 s watchdog, destroyed on end, text 15 px or larger", fn = function()
	local src = readFile("src/Client/MapBeat.lua")
	if not src then return end
	for _, needle in ipairs({ "MouseButton1Click:Connect(beat.skip)", "PopupDismiss", "Rules.HARD_TIMEOUT", "Rules.isCalm", "gui:Destroy()", "MapBeatBackdrop", "RunService.Heartbeat" }) do
		ok(src:find(needle, 1, true) ~= nil, "client beat has " .. needle)
	end
	ok(not src:find("TweenService", 1, true) and not src:find(":Create(", 1, true), "creates no tweens at all, so Calm mode and Reduce motion cannot")
	ok(not src:find("FireServer", 1, true), "only reads state")
	for size in src:gmatch("TextSize = (%d+)") do ok(tonumber(size) >= 15, "text 15 px or larger, found " .. size) end
	for _, str in ipairs({ "Night %d cleared", "Click to skip", "The road splits: " }) do
		ok(src:find(str, 1, true) ~= nil, "wording " .. str)
	end
	local rc = readFile("src/Client/RoadChoice.lua")
	ok(rc:find("forkRoutes", 1, true) and rc:find("RewardIcon", 1, true), "fork cards show the reward icon and name")
	ok(rc:find("FireServer(stopId)", 1, true), "the card still only asks the server")
end })

return tests
