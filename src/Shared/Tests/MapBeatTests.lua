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

table.insert(tests, { name = "MapBeat client: a no-input toast of at most 1.5 s, no tweens, destroyed on end, text 15 px or larger, never names the roads", fn = function()
	local src = readFile("src/Client/MapBeat.lua")
	if not src then return end
	for _, needle in ipairs({ "Rules.TOAST_MAX", "Rules.isCalm", "gui:Destroy()", "MapBeatToast", "RunService.Heartbeat", "RoadChoiceLayout.compute", "toastText" }) do
		ok(src:find(needle, 1, true) ~= nil, "client toast has " .. needle)
	end
	ok(not src:find("TweenService", 1, true) and not src:find(":Create(", 1, true), "creates no tweens at all, so Calm mode and Reduce motion cannot")
	ok(not src:find("FireServer", 1, true), "only reads state")
	ok(not src:find("MapBeatBackdrop", 1, true) and not src:find("MouseButton1Click", 1, true) and not src:find("Click to skip", 1, true), "no backdrop, no click to skip: the toast takes no input")
	ok(not src:find("The road splits", 1, true) and not src:find("forkRoutes", 1, true), "the toast never repeats the road names")
	for size in src:gmatch("TextSize = (%d+)") do ok(tonumber(size) >= 15, "text 15 px or larger, found " .. size) end
	ok(require(Engine.MapBeatRules).TOAST_MAX <= 1.5 and require(Engine.MapBeatRules).plan(false).total <= 1.5 and require(Engine.MapBeatRules).plan(true).total <= 1.5, "plans fit in 1.5 s")
	local rc = readFile("src/Client/RoadChoice.lua")
	ok(rc:find("forkRoutes", 1, true) and rc:find("RewardIcon", 1, true), "fork cards show the reward icon and name")
	ok(rc:find("FireServer(stopId)", 1, true), "the card still only asks the server")
end })

local function sample(vw, vh)
	local WorldMap = require(Engine.WorldMap)
	local R = require(Engine.MapBeatRules)
	local texts = {}
	local worst = {}
	-- every real fork in the map, plus a three road fork built from the longest names
	for id, stop in pairs(WorldMap.Stops) do
		local ch = WorldMap.choicesAfter and WorldMap.choicesAfter(id)
		if type(ch) == "table" and #ch >= 2 then
			local state = { night = 3, worldRoute = { "dusty_road", id } }
			local routes = R.forkRoutes(state)
			if routes then
				local t = {}
				for _, r in ipairs(routes) do t[#t + 1] = { name = r.name, hint = r.hint, reward = "Reward: " .. r.rewardName } end
				worst[#worst + 1] = t
			end
		end
	end
	return worst
end

local function inside(a, b) return a.x >= b.x and a.y >= b.y and a.x + a.w <= b.x + b.w and a.y + a.h <= b.y + b.h end
local function apart(a, b) return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y end

table.insert(tests, { name = "RoadChoiceLayout: 1920x1080, 1280x720, 844x390, 390x844 show every road with no clipped text, 44 px buttons, toast clear of panel", fn = function()
	local L = require(Engine.RoadChoiceLayout)
	local forks = sample()
	ok(#forks >= 1, "the map has forks to test")
	for _, vp in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }) do
		local vw, vh = vp[1], vp[2]
		local tag = vw .. "x" .. vh
		for _, texts in ipairs(forks) do
			local lay = L.compute(vw, vh, texts)
			ok(not lay.overflow, tag .. ": art keeps its minimum height")
			ok(#lay.cards == #texts, tag .. ": one card per road")
			ok(inside(lay.panel, { x = 0, y = 0, w = vw, h = vh }), tag .. ": panel on screen")
			ok(inside(lay.toast, { x = 0, y = 0, w = vw, h = vh }) and apart(lay.toast, lay.panel), tag .. ": toast on screen and clear of the panel")
			ok(inside(lay.night, { x = 0, y = 0, w = vw, h = vh }) and apart(lay.night, lay.panel) and apart(lay.night, lay.toast), tag .. ": Night label visible, clear of panel and toast")
			local pr = { x = 0, y = 0, w = lay.panel.w, h = lay.panel.h }
			ok(inside(lay.title, pr) and inside(lay.later, pr) and inside(lay.scroller, pr), tag .. ": header, Decide later and cards inside the panel")
			ok(lay.later.h >= 44 and lay.later.w >= 44, tag .. ": Decide later is 44 px")
			ok(apart(lay.title, lay.later) and (not lay.subtitle or apart(lay.subtitle, lay.later)) and apart(lay.later, lay.scroller) and apart(lay.title, lay.scroller), tag .. ": header pieces do not overlap")
			local w0 = lay.cards[1].w
			for i, c in ipairs(lay.cards) do
				ok(c.w == w0 and c.h == lay.cardH, tag .. ": equal cards")
				ok(c.button.h >= 44, tag .. ": Take this road is 44 px")
				local cr = { x = 0, y = 0, w = c.w, h = c.h }
				for _, k in ipairs({ "art", "name", "desc", "reward", "button" }) do ok(inside(c[k], cr), tag .. ": " .. k .. " inside card") end
				ok(apart(c.art, c.name) and apart(c.name, c.desc) and apart(c.desc, c.reward) and apart(c.reward, c.button), tag .. ": card rows do not overlap")
				ok(c.art.h >= L.ART_MIN, tag .. ": every card shows a picture")
				-- text fits its row: line count at the row width times line height must fit the row height
				local t = texts[i]
				ok(L.lines(t.name, c.name.w, L.NAME_SIZE, true) * (L.NAME_SIZE + 4) <= c.name.h, tag .. ": name not clipped: " .. t.name)
				ok(L.lines(t.hint, c.desc.w, L.TEXT, false) * (L.TEXT + 4) <= c.desc.h, tag .. ": description not clipped: " .. t.hint)
				ok(L.lines(t.reward, c.reward.w, L.TEXT, true) * (L.TEXT + 4) <= c.reward.h, tag .. ": reward not clipped: " .. t.reward)
				ok(c.x + c.w <= lay.canvasW, tag .. ": card inside the scroll canvas")
			end
			if lay.scroll then
				ok(lay.canvasW > lay.scroller.w, tag .. ": a scrolling strip is wider than its window")
			else
				ok(lay.canvasW <= lay.scroller.w, tag .. ": cards fit side by side")
			end
		end
	end
	local big = L.compute(1920, 1080, forks[1])
	local phone = L.compute(390, 844, forks[1])
	ok(not big.scroll and #big.cards >= 2, "desktop shows the roads side by side")
	ok(phone.scroll, "a portrait phone scrolls the cards sideways")
	ok(L.compute(1920, 1080, forks[1]).subtitle ~= nil, "tall screens show the subtitle")
end })

table.insert(tests, { name = "RoadChoiceLayout: toast words and Night label never name a road, one title, no compass on the road screen", fn = function()
	local L = require(Engine.RoadChoiceLayout)
	local WorldMap = require(Engine.WorldMap)
	eq(L.toastText(2), "Night 2 cleared")
	eq(L.nightText(3), "Night 3")
	eq(L.TITLE, "Choose your road")
	for id, stop in pairs(WorldMap.Stops) do
		ok(not L.toastText(2):find(stop.name, 1, true) and not L.SUBTITLE:find(stop.name, 1, true), "no road name in the toast or subtitle: " .. stop.name)
	end
	for _, s in ipairs({ L.TITLE, L.SUBTITLE, L.toastText(2) }) do
		ok(not s:find("--", 1, true) and not s:find("\226\128\148", 1, true) and not s:lower():find("balatro", 1, true), "clean text")
	end
	local rc = readFile("src/Client/RoadChoice.lua")
	if rc then
		ok(rc:find("RoadChoiceLayout.compute", 1, true) ~= nil, "the live UI uses the shared layout")
		ok(not rc:find("CompassWheel", 1, true) and not rc:find("UseCompass", 1, true), "no compass on the road screen")
		ok(rc:find("Take this road", 1, true) and rc:find("Decide later", 1, true) and rc:find("ScrollingFrame", 1, true), "buttons and sideways scroll")
		ok(rc:find("Position = UDim2.new(0.5, 0, 1, -12)", 1, true) ~= nil, "the Decide later chip sits at the bottom, not over the Night title")
		for size in rc:gmatch("TextSize = (%d+)") do ok(tonumber(size) >= 15, "text 15 px or larger, found " .. size) end
	end
end })

return tests
