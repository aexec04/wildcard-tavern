-- First five minutes (Engine/FirstHandBoost, GuidedHand, FirstBuy, TutorialStart): the first hand holds a Pair, prompts are short and never
-- cover the hand, Play Hand or Discard at desktop and phone sizes, the first Patron buy is explained in one line.
local tests = {}

local ENGINE = script.Parent.Parent.Engine

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

table.insert(tests, { name = "FirstHandBoost: a guided first hand always holds a Pair, uses no rng, runs once, and never touches a played or later hand", fn = function()
	local Boost = require(ENGINE.FirstHandBoost)
	local RunState = require(ENGINE.RunState)
	local Guided = require(ENGINE.GuidedHand)
	local function C(r, s) return { rank = r, suit = s } end
	local function fresh()
		return {
			handsPlayedTotal = 0,
			hand = { C(2, "Hearts"), C(5, "Clubs"), C(9, "Spades"), C(11, "Diamonds"), C(13, "Hearts"), C(4, "Clubs"), C(7, "Spades"), C(3, "Hearts") },
			deck = { C(6, "Hearts"), C(13, "Clubs"), C(8, "Spades") },
		}
	end
	local s = fresh()
	assert(Boost.apply(s) == true, "a pairless hand is changed")
	assert(#s.hand == 8 and #s.deck == 3, "card counts are unchanged")
	assert(Guided.bestPlay(s.hand).name == "Pair", "the hand now plays a Pair")
	assert(Boost.apply(s) == false, "it never runs twice")
	local played = fresh()
	played.handsPlayedTotal = 1
	assert(Boost.apply(played) == false and Guided.bestPlay(played.hand).name == "High Card", "after a played hand nothing changes")
	local paired = fresh()
	paired.hand[2] = C(9, "Hearts")
	local before = paired.hand[2]
	assert(Boost.apply(paired) == false and paired.hand[2] == before, "a hand that already pairs is left alone")
	assert(Boost.apply(nil) == false and Boost.apply({}) == false, "bad input is ignored")
	-- real runs: across many seeds the first hand of a guided run holds at least a Pair, and the card set is still the 52 once the deck is counted
	for seed = 1, 60 do
		local n = seed * 7919
		local rng = function(k) n = (n * 48271) % 2147483647 return (n % k) + 1 end
		local ok, state = pcall(RunState.new, nil, rng)
		if ok and type(state) == "table" and state.hand and #state.hand >= 5 then
			local total = #state.hand + #state.deck
			Guided.apply(state)
			Boost.apply(state)
			assert(Guided.bestPlay(state.hand).name ~= "High Card", "seed " .. seed .. " first hand has a Pair or better")
			assert(#state.hand + #state.deck == total, "seed " .. seed .. " keeps every card")
		end
	end
end })

local function words(s)
	local n = 0
	for _ in tostring(s):gmatch("%S+") do n = n + 1 end
	return n
end

table.insert(tests, { name = "First five minutes: every tutorial caption is 8 words or fewer and every guided hint line 7 or fewer (a kid reads each in 3 seconds), no dashes", fn = function()
	local Steps = require(ENGINE.TutorialSteps)
	local G = require(ENGINE.GuidedHand)
	for _, s in ipairs(Steps.Steps) do
		assert(words(s.text) <= 8, s.id .. " caption has " .. words(s.text) .. " words")
		assert(not s.text:find("\226\128\148") and not s.text:find("%-%-"), s.id .. " has no dash")
	end
	for played = 0, 3 do
		for picked = 0, 2 do
			local h = G.hint(true, played, picked, false)
			if h then
				assert(words(h.line1) <= 7 and words(h.line2) <= 7, "hint " .. played .. "/" .. picked .. " lines are short")
			end
		end
	end
end })

table.insert(tests, { name = "First five minutes: the guided hint plate and its Skip never cover the hand, Play Hand, Discard or the Patron seats at 1920x1080, 1280x720 and the phone landscape 844x390", fn = function()
	local G = require(ENGINE.GuidedHand)
	local L = require(ENGINE.Gameplay2Layout)
	for _, v in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 844, 390 } }) do
		local r = L.rects(v[1], v[2])
		local p = G.plateRect(r, v[2])
		local sk = G.skipRect(p, v[1], r.hand.y)
		for bi, box in ipairs({ p, sk }) do
			local tag = (bi == 1 and "plate " or "skip ") .. v[1] .. " " .. box.x .. "," .. box.y .. "," .. box.w .. "," .. box.h
			assert(box.x >= 0 and box.x + box.w <= v[1] and box.y >= 0 and box.y + box.h <= v[2], "on screen: " .. tag)
			for _, nm in ipairs({ "hand", "play", "discard" }) do
				local o = r[nm]
				assert(not overlap(box, o), "clear of " .. nm .. " " .. o.x .. "," .. o.y .. "," .. o.w .. "," .. o.h .. ": " .. tag)
			end
			for i = 1, 5 do assert(not overlap(box, r.slots[i].card), "clear of seat " .. i .. " at " .. v[1]) end
		end
	end
end })

table.insert(tests, { name = "First five minutes: the first Patron buy has a one line header, and a returning profile (3 runs started) no longer sees the Tutorial ribbon", fn = function()
	local FB = require(ENGINE.FirstBuy)
	local TS = require(ENGINE.TutorialStart)
	assert(words(FB.HEADER) <= 6 and not FB.HEADER:find("\226\128\148") and not FB.HEADER:find("%-%-"), "header is one short line")
	assert(TS.showNewRibbon({ hasSeenTutorial = false, stats = { runsStarted = 0 } }, false) == true, "a new profile sees the ribbon")
	assert(TS.isReturning({ stats = { runsStarted = 3 } }) and not TS.isReturning({ stats = { runsStarted = 2 } }) and not TS.isReturning(nil), "three runs makes a returning profile")
	assert(TS.showNewRibbon({ hasSeenTutorial = false, stats = { runsStarted = 5 } }, false) == false, "a returning profile never sees the ribbon")
	if io and io.open then
		local f = assert(io.open("src/Client/Shop.lua", "r"))
		local s = f:read("*a")
		f:close()
		assert(s:find(FB.HEADER, 1, true), "the Counter draws the FirstBuy header")
	end
end })

table.insert(tests, { name = "First five minutes: on a phone portrait screen (390x844) the guided plate and Skip sit on screen, clear of the hand, Play Hand and Discard, and 44 px tall to tap", fn = function()
	local G = require(ENGINE.GuidedHand)
	for _, v in ipairs({ { 390, 844, 520, 640 }, { 360, 640, 360, 470 }, { 412, 915, 560, 700 } }) do
		local hand = { x = 0, y = v[3], w = v[1], h = 130 }
		local actions = { x = 0, y = v[4], w = v[1], h = 56 }
		local pr = G.portraitRects(v[1], v[2], hand, actions, 47)
		for name, box in pairs(pr) do
			assert(box.x >= 0 and box.x + box.w <= v[1] and box.y >= 47 and box.y + box.h <= v[2], name .. " on screen at " .. v[1])
			assert(not overlap(box, hand) and not overlap(box, actions), name .. " clear of the hand and buttons at " .. v[1])
		end
		assert(pr.skip.h >= 44 and pr.skip.w >= 44, "Skip is at least 44 px")
		assert(not overlap(pr.plate, pr.skip), "plate and Skip do not touch")
	end
end })

table.insert(tests, { name = "First five minutes: the freshsave debug reset deals a new session, so a new profile gets the guided starter and never the draft", fn = function()
	local PlayerProfile = require(ENGINE.PlayerProfile)
	local G = require(ENGINE.GuidedHand)
	-- a session start records one run, so a new profile is at 1 when the guided check runs
	assert(G.isGuided(PlayerProfile.new().stats.runsStarted + 1, false, false, false) == true, "run one of a new profile is guided")
	assert(G.isGuided(PlayerProfile.new().stats.runsStarted + 2, false, false, false) == false, "run two is not")
	if io and io.open then
		local f = io.open("src/Server/init.server.lua", "r")
		if f then
			local s = f:read("*a")
			f:close()
			local a = s:find("Rem.DebugFreshSave.OnServerEvent", 1, true)
			local b = a and s:find("Rem.PreviewMode", a, true)
			assert(a and b and s:sub(a, b):find("startNewSession", 1, true), "DebugFreshSave starts a fresh session")
		end
	end
end })

table.insert(tests, { name = "First five minutes: the guided gold ring strokes the card border (not its empty text) and the Skip words are not dimmed by the skin gradient", fn = function()
	if not (io and io.open) then return end
	local f = io.open("src/Client/GuidedHint.lua", "r")
	if not f then return end
	local s = f:read("*a")
	f:close()
	assert(s:find("outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border", 1, true), "ring uses Border mode")
	assert(s:find('skipBtn:FindFirstChild("Shade")', 1, true), "Skip drops the skin's Shade gradient")
	assert(s:find('f.Name = "GuidedRing"', 1, true) and s:find("stroke.Parent = f", 1, true), "the ring is a stroke on its own Frame child of the card (a stroke on the card button itself never painted, proven live)")
	assert(not s:find("outline.Parent = target", 1, true), "no stroke is parented straight onto the card button")
end })

table.insert(tests, { name = "First five minutes: Marlo says the gold one line on the first Counter, short, no dashes, and his plate fits it (two 16 px lines) at the phone sizes", fn = function()
	local FB, SL = require(ENGINE.FirstBuy), require(ENGINE.ShopSceneLayout)
	assert(#FB.BUBBLE <= 60 and not FB.BUBBLE:find("\226\128\148") and not FB.BUBBLE:find("%-"), "short and clean")
	assert(FB.BUBBLE_SECONDS >= 4, "long enough to read")
	for _, s in ipairs({ { 390, 844 }, { 844, 390 }, { 640, 360 }, { 360, 640 } }) do
		local r = SL.rects(s[1], s[2], { offers = 3, packs = 1 })
		assert(r.bubble and r.bubble.h >= 2 * 16, s[1] .. "x" .. s[2] .. " has room for two lines")
		local perLine = r.bubble.w - 16
		local lines, cur = 1, 0
		for word in FB.BUBBLE:gmatch("%S+") do
			local w = #word * 9 + 5
			if cur > 0 and cur + w > perLine then lines = lines + 1; cur = 0 end
			cur = cur + w
		end
		assert(lines <= 2, s[1] .. "x" .. s[2] .. " fits in two lines")
	end
end })

return tests
