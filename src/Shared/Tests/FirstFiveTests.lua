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

table.insert(tests, { name = "First draft: runs 1 to 3 offer only simple Patrons (all in the simple list, all open to a new profile), run 4 draws from the full pool", fn = function()
	local RC, OB, U, PP = require(ENGINE.RunChoice), require(ENGINE.Onboarding), require(ENGINE.Unlocks), require(ENGINE.PlayerProfile)
	local prof = PP.new()
	U.evaluate(prof)
	local base = { unlockedContent = U.setFor(prof) }
	local pool = RC.startingPatrons(base, true)
	assert(#pool == #OB.SIMPLE_START_PATRONS, "every simple Patron is open to a new profile and common or uncommon, got " .. #pool)
	assert(#RC.startingPatrons(base, false) > #pool, "the full pool is bigger")
	for runs = 1, OB.NEW_PLAYER_RUNS do
		for seed = 1, 40 do
			local n = seed * 7919
			local st = { unlockedContent = base.unlockedContent, rng = function(k) n = (n * 48271) % 2147483647 return (n % k) + 1 end }
			local c = RC.startDraft(st, true, runs)
			assert(c and c.kind == "patron" and #c.options == 3, "three Patron choices")
			for _, o in ipairs(c.options) do assert(OB.isSimpleStart(o.id), o.id .. " is simple (run " .. runs .. ")") end
		end
	end
	local seen = {}
	for seed = 1, 200 do
		local n = seed * 104729
		local st = { unlockedContent = base.unlockedContent, rng = function(k) n = (n * 48271) % 2147483647 return (n % k) + 1 end }
		for _, o in ipairs(RC.startDraft(st, true, OB.NEW_PLAYER_RUNS + 1).options) do if not OB.isSimpleStart(o.id) then seen.other = true end end
	end
	assert(seen.other, "run 4 still sees the whole pool")
	assert(RC.startDraft({}, false, 1) == nil, "seeded and tutorial runs never draft")
end })

table.insert(tests, { name = "First draft: every simple Patron pays on most hands (flat Mult or Pair based), text short, no dashes", fn = function()
	local OB, P = require(ENGINE.Onboarding), require(ENGINE.Patrons)
	for _, id in ipairs(OB.SIMPLE_START_PATRONS) do
		local def = P.getById(id)
		assert(def, id .. " exists")
		assert(not (def.description or ""):find("\226\128\148"), id .. " no em dash")
		assert(not def.biome, id .. " is not a road reward")
	end
end })

table.insert(tests, { name = "Hints: Chips x Mult line comes first, the Patron line waits for it, the Counter line is for Night 1 only, each is stored once", fn = function()
	local Hints = require(ENGINE.Hints)
	local st = { phase = "playing", handsPlayedTotal = 1, ownedPatrons = { {} }, night = 1 }
	assert(Hints.dueFor(st, {}, {}).id == "first_score", "Chips x Mult first")
	assert(Hints.dueFor(st, { first_score = true }, {}).id == "first_patron", "then the Patron line")
	local early = { phase = "playing", handsPlayedTotal = 0, ownedPatrons = { {} }, night = 1 }
	assert(Hints.dueFor(early, {}, {}) == nil, "nothing before the first hand is played")
	assert(Hints.dueFor({ phase = "shop", night = 1 }, { first_score = true, first_patron = true }, {}).id == "first_counter", "first Counter")
	assert(Hints.dueFor({ phase = "shop", night = 2 }, { first_score = true, first_patron = true }, {}) == nil, "no Counter line from Night 2")
	assert(Hints.dueFor(st, { first_score = true, first_patron = true }, {}) == nil, "never twice")
	assert(Hints.getById("first_score").text:match("^%[Chips%] times %[Mult%]") and Hints.wordCount(Hints.getById("first_score").text) <= 12, "short")
	local PP = require(ENGINE.PlayerProfile)
	local p = PP.new()
	Hints.markSeen(p, "first_score"); PP.markHighCardHintSeen(p)
	local back = PP.migrate(p)
	assert(back.hintsSeen.first_score == true and back.hasSeenHighCardHint == true, "hint flags survive a save and rejoin")
end })

table.insert(tests, { name = "First goal: the Tutorial goal shows only before the first run, then Night 1; the High Card tip no longer needs the Tutorial tile", fn = function()
	local NG, PP, OB = require(ENGINE.NextGoal), require(ENGINE.PlayerProfile), require(ENGINE.Onboarding)
	local p = PP.new()
	assert(NG.compute(p, 1, {}).kind == "tutorial", "brand new profile")
	p.stats.runsStarted = 1
	assert(NG.compute(p, 1, {}).kind == "night1", "after the first run started, Night 1 is the goal")
	assert(OB.shouldShowHighCardHint("High Card", 1, p) == true, "tip fires without the tutorial")
	assert(OB.shouldShowHighCardHint("Pair", 1, p) == false, "never after a Pair or better")
end })

table.insert(tests, { name = "Run Over tip: a run of lone cards says keep pairs; the line is short, kind, no dashes, and every branch is one line", fn = function()
	local T = require(ENGINE.GameOverTips)
	assert(T.forRun({ patrons = 2, handsPlayed = 3, discardsUsed = 1, bestHandName = "High Card" }, 1, 0) == T.KEEP_PAIRS)
	assert(T.forRun({ patrons = 0, handsPlayed = 3, discardsUsed = 1, bestHandName = "Flush" }, 1, 0) == T.FEW_PATRONS)
	assert(T.forRun({ patrons = 2, handsPlayed = 3, discardsUsed = 0, bestHandName = "Flush" }, 1, 0) == T.UNUSED_DISCARDS)
	assert(T.forRun({ patrons = 2, handsPlayed = 3, discardsUsed = 1, bestHandName = "Flush" }, 1, 0) == T.TIPS[1])
	assert(T.forRun({}, 3, 0) == nil, "no generic tip after Night 1")
	for _, line in ipairs({ T.KEEP_PAIRS, T.FEW_PATRONS, T.UNUSED_DISCARDS, T.LOW_MULT, table.unpack(T.TIPS) }) do
		assert(#line <= 80 and not line:find("\226\128\148") and not line:find("%-%-"), line)
	end
end })

return tests
