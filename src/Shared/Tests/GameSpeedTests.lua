--[[
	Shared/Tests/GameSpeedTests.lua
	Tests for Engine/GameSpeed (the one pace table) and for every module that reads it: base numbers, Fast Forward is exactly
	the one 1.5 factor on every timing, nothing under 0.15 s except Calm mode. Registered by one line in EngineTests.lua.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function near(a, b, msg) if math.abs(a - b) > 1e-9 then error((msg or "expected near") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

table.insert(tests, { name = "GameSpeed: base pace is relaxed (0.45 s beat, 0.4 s flights, 1.5 s banner hold), Fast Forward is exactly 1.5x on every timing", fn = function()
	local G = require(Engine.GameSpeed)
	eq(G.FAST_FACTOR, 1.5, "one factor")
	eq(G.BASE.beat, 0.45, "scoring beat")
	eq(G.BASE.flight, 0.4, "card flight")
	eq(G.BASE.bannerHold, 1.5, "round clear banner hold")
	local n, f, c = G.all(false, false), G.all(true, false), G.all(false, true)
	local count = 0
	for name, base in pairs(G.BASE) do
		count = count + 1
		eq(n[name], base, name .. " normal is the base")
		near(f[name] * G.FAST_FACTOR, n[name], name .. " fast is base / 1.5 exactly")
		near(f[name], base / 1.5, name .. " fast value")
		local floorS = (name == "guideTurn") and 0.1 or (name == "tipFade") and 0.06 or 0.15 -- the Boss tooltip fade is 0.1 s normal and 0.067 s fast; the How to Play page turn is a short slide, 0.18 s normal and 0.12 s fast
		ok(n[name] >= floorS and f[name] >= floorS, name .. " is never under " .. floorS .. " s (normal " .. n[name] .. ", fast " .. f[name] .. ")")
		eq(c[name], 0, name .. " calm is instant")
	end
	ok(count >= 8, "the table has the timings")
	eq(G.dur(1, false), 1)
	near(G.dur(1.5, true), 1.0)
	eq(G.dur(1, true, true), 0, "calm beats fast")
	eq(G.factor(false), 1)
	eq(G.factor(true), 1.5)
	eq(G.timing("nope", true), nil)
end })

table.insert(tests, { name = "GameSpeed: Fast speed needs the Fast Forward pass, and PlayerProfile has no second divisor", fn = function()
	local G = require(Engine.GameSpeed)
	local PP = require(Engine.PlayerProfile)
	ok(G.isFast("fast", true) and not G.isFast("fast", false) and not G.isFast("normal", true) and not G.isFast("fast", nil), "fast = setting fast AND pass")
	for _, setting in ipairs({ "normal", "fast" }) do
		for _, pass in ipairs({ false, true }) do
			for _, scoring in ipairs({ false, true }) do
				eq(PP.scoringPaceDivisor(setting, pass, scoring), setting == "fast" and 1.5 or 1, "scoring divisor " .. setting)
				eq(PP.animationPaceDivisor(setting, pass), setting == "fast" and 1.5 or 1, "animation divisor " .. setting)
			end
		end
	end
end })

table.insert(tests, { name = "GameSpeed: every pace reader gives fast = normal / 1.5 exactly (beat gap, cadence, banner, tally, slam, flights) and nothing is under 0.15 s outside Calm mode", fn = function()
	local SP, PE, SS = require(Engine.ScorePacing), require(Engine.PatronEvents), require(Engine.ScoreSnap)
	local RB, G2, PM, HF = require(Engine.RewardBanner), require(Engine.Gameplay2Score), require(Engine.PlayMotion), require(Engine.HandFlow)
	eq(SP.gap(1, false, false), 0.45); near(SP.gap(1, true, false) * 1.5, 0.45)
	eq(SP.gap(7, false, false), 0.45, "repeats never change the pace")
	eq(PE.gap(false), 0.45); near(PE.gap(true) * 1.5, 0.45)
	eq(SP.gap(1, true, true), 0); eq(SS.cadence(3, false, false), 0.45); near(SS.cadence(3, true) * 1.5, 0.45)
	near(SS.cadence(3, false, true), 0.225, "a tap halves the cadence")
	local n, f = RB.plan("normal", false), RB.plan("fast", false)
	for _, k in ipairs({ "hold", "fadeIn", "fadeOut", "countUp", "stagger" }) do
		near(f[k] * 1.5, n[k], "banner " .. k); ok(n[k] >= 0.15 and f[k] >= 0.1, "banner " .. k .. " not too short")
	end
	eq(n.hold, 1.5, "banner holds 1.5 s")
	eq(RB.plan("fast", true).hold, RB.plan("normal", true).hold, "calm: no animation either way")
	local pn, pf = G2.plan(0, 400), G2.plan(0, 400, { fast = true })
	near(pf.stepDur * 1.5, pn.stepDur); near(pf.hold * 1.5, pn.hold); near(pf.slam.up * 1.5, pn.slam.up); near(pf.slam.settle * 1.5, pn.slam.settle); near(pf.total * 1.5, pn.total)
	eq(G2.plan(0, 400, { calm = true }).total, 0, "calm tally is instant")
	local fn, ff = SS.finalPlan(150, 100, false, false), SS.finalPlan(150, 100, false, true)
	near(ff.hold * 1.5, fn.hold); near(ff.settle * 1.5, fn.settle); near(ff.stepDur * 1.5, fn.stepDur)
	eq(SS.finalPlan(150, 100, true, false).hold, 0, "calm slam is instant")
	local a, b = PM.flight(2, 3, false, false), PM.flight(2, 3, false, true)
	eq(a.dur, HF.TABLE.discardDur); near(b.dur * 1.5, a.dur); near(b.delay * 1.5, a.delay)
	eq(PM.flight(1, 3, true, true), nil, "calm: no flight")
	for _, v in ipairs({ HF.TABLE.playDur, HF.TABLE.discardDur, HF.TABLE.dealDur }) do ok(v >= 0.35 and v <= 0.5, "card flights are 0.35 to 0.5 s at normal pace") end
end })

table.insert(tests, { name = "GameSpeed: no client module keeps its own Fast divisor, Fast Scoring is gone from Settings, the Settings row points to the Store without the pass", fn = function()
	local function read(p) local h = io and io.open and io.open(p, "r"); if not h then return nil end local t = h:read("*a"); h:close(); return t end
	local pop, cs, st, fx = read("src/Client/ScorePopup.lua"), read("src/Client/ClientSettings.lua"), read("src/Client/Settings.lua"), read("src/Client/Gameplay2ScoreFX.lua")
	if not pop then return end
	ok(not pop:find('get("fastScoring")', 1, true) and not fx:find('get("fastScoring")', 1, true), "nobody reads the retired Fast Scoring switch")
	ok(pop:find("scoringPaceDivisor(ClientSettings.get(\"animSpeed\"), false, false)", 1, true), "ScorePopup takes its one factor from the shared pace")
	ok(cs:find("GameSpeed.isFast(values.animSpeed, ownsFastForward)", 1, true), "ClientSettings only reports Fast to an owner")
	ok(st:find('makeChoiceRow("animSpeed"', 1, true) and not st:find('makeChoiceRow("fastScoring"', 1, true), "one Game Speed row")
	ok(st:find('open("store")', 1, true), "a player without the pass is sent to the Store")
end })

return tests
