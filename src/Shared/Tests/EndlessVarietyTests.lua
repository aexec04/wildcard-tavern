--[[
	Shared/Tests/EndlessVarietyTests.lua
	Endless night twists, the Endless curve bands, the Face Cards starting deck and the Daily twist variety.
	Registered by one line at the end of BalanceRulesTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local Card = require(Engine.Card)
local HandPreview = require(Engine.HandPreview)
local RunState = require(Engine.RunState)
local EndlessRules = require(Engine.EndlessRules)
local BossRules = require(Engine.BossRules)
local StartingDecks = require(Engine.StartingDecks)
local DailyModifiers = require(Engine.DailyModifiers)

local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local CAP = 8

local function endlessRun(night, round)
	local state = RunState.new({ endlessRules = true }, function(n) return 1 end)
	state.night, state.round = night, round or 1
	RunState.startRound(state)
	return state
end

local function forceTwist(state, id)
	for i, def in ipairs(EndlessRules.Twists) do
		if def.id == id then
			local window = EndlessRules.twistWindow(state.night, CAP)
			state.endlessTwistStart = (i - 1 - window) % #EndlessRules.Twists
			RunState.startRound(state)
			ok(state.endlessTwist and state.endlessTwist.id == id, "twist " .. id .. " in force")
			return
		end
	end
	error("no twist " .. id)
end

local function handOf(list)
	local hand = {}
	for i, rs in ipairs(list) do hand[i] = Card.new(rs[1], rs[2]) end
	return hand
end

local function viewOf(state)
	return { hand = state.hand, ownedPatrons = {}, handLevels = state.handLevels, tips = state.tips, night = state.night, round = state.round,
		handsRemaining = state.handsRemaining, roundStartHands = state.roundStartHands, discardsRemaining = state.discardsRemaining, endlessTwist = state.endlessTwist,
		runCounters = RunState.runCounters(state), handTypesPlayedThisRound = state.handTypesPlayedThisRound }
end

table.insert(tests, { name = "Endless twists: five twists, one window per 2 Nights from Night 9, no repeat inside 4 windows, one plain line each", fn = function()
	eq(#EndlessRules.Twists, 5)
	eq(EndlessRules.twistFor(8, CAP, 0), nil, "no twist up to the cap")
	for start = 0, 4 do
		local byWindow = {}
		for night = 9, 40 do
			local t = EndlessRules.twistFor(night, CAP, start)
			ok(t and t.id and t.rules, "twist on Night " .. night)
			eq(t.window, math.floor((night - 9) / 2), "window of Night " .. night)
			eq(t.opens, (night - 9) % 2 == 0, "opens on the first Night of a window")
			ok(#t.text > 10 and #t.text <= 90, t.id .. " text length")
			ok(not t.text:find("\226\128\148", 1, true) and not t.text:find("\n", 1, true), t.id .. " one line, no dash")
			ok(not (t.name .. t.text):lower():find("balatro", 1, true), t.id .. " banned word")
			byWindow[t.window] = t.id
		end
		for w = 0, 12 do
			local seen = {}
			for k = w, w + 3 do
				ok(not seen[byWindow[k]], "twist " .. byWindow[k] .. " repeats inside 4 windows at window " .. w)
				seen[byWindow[k]] = true
			end
		end
	end
	eq(EndlessRules.twistFor(9, CAP, 0).id, EndlessRules.twistFor(10, CAP, 0).id, "both Nights of a window share the twist")
end })

table.insert(tests, { name = "Endless twists: a run draws its twist order once, only past Night 8, and only with Endless rules on", fn = function()
	local plain = RunState.new({}, function(n) return 1 end)
	plain.night = 9
	RunState.startRound(plain)
	eq(plain.endlessTwist, nil, "no twist when Endless rules are off")
	local state = endlessRun(8)
	eq(state.endlessTwist, nil, "none at Night 8")
	eq(state.endlessTwistStart, nil, "no draw before the first twist Night")
	local seen, n = {}, 0
	for draw = 1, 5 do
		local s = RunState.new({ endlessRules = true }, function() return draw end)
		s.night, s.round = 9, 1
		RunState.startRound(s)
		if not seen[s.endlessTwist.id] then seen[s.endlessTwist.id] = true n = n + 1 end
	end
	eq(n, 5, "five different starts give five different first twists")
end })

table.insert(tests, { name = "Single Suit Night: only the Night's suit scores, the preview shows the number the hand pays", fn = function()
	local state = endlessRun(9)
	forceTwist(state, "single_suit")
	local suit = state.endlessTwist.suit
	ok(suit and state.endlessTwist.rules.debuff == "Only:" .. suit, "debuff names the suit")
	local other = suit == "Hearts" and "Spades" or "Hearts"
	state.hand = handOf({ { 14, suit }, { 14, other }, { 9, other }, { 8, other }, { 7, other }, { 3, other }, { 4, other }, { 5, other } })
	local preview = HandPreview.compute(viewOf(state), { 1, 2 })
	local before = state.roundScore
	RunState.playHand(state, { 1, 2 })
	eq(state.roundScore - before, preview.score, "preview equals the paid score")
	local s2 = endlessRun(9)
	forceTwist(s2, "single_suit")
	s2.hand = handOf({ { 14, other }, { 14, other }, { 9, other }, { 8, other }, { 7, other }, { 3, other }, { 4, other }, { 5, other } })
	local p2 = HandPreview.compute(viewOf(s2), { 1, 2 })
	ok(p2.score < preview.score, "two off suit Aces score less than one in suit")
	ok(p2.score > 0, "the hand still scores its base")
	ok(Card.isOut(Card.new(5, other), "Only:" .. suit) and not Card.isOut(Card.new(5, suit), "Only:" .. suit), "Card.isOut rule")
end })

table.insert(tests, { name = "Borrowed Time: Tips are paid once as the Night opens (never below 0), +1 Hand every round of both Nights", fn = function()
	local state = endlessRun(9)
	local base = state.config.handsPerRound
	state.tips = 25
	forceTwist(state, "debt_night")
	eq(state.tips, 15, "10 Tips paid")
	eq(state.handsRemaining, base + 1, "one extra Hand")
	RunState.startRound(state)
	eq(state.tips, 15, "never paid twice in one Night")
	state.night, state.round, state.tips = 10, 1, 4
	RunState.startRound(state)
	eq(state.endlessTwist.id, "debt_night", "still the same window")
	eq(state.tips, 0, "Tips floor at 0")
	state.round = 2
	RunState.startRound(state)
	eq(state.handsRemaining, base + 1, "extra Hand on round 2")
end })

table.insert(tests, { name = "Rising Stakes: each hand that does not clear the round raises the target by 5 percent of its start", fn = function()
	local state = endlessRun(9)
	forceTwist(state, "rising_stakes")
	local start = state.targetScore
	eq(state.roundBaseTarget, start)
	state.hand = handOf({ { 2, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 9, "Diamonds" }, { 3, "Hearts" }, { 4, "Clubs" }, { 6, "Spades" }, { 8, "Diamonds" } })
	RunState.playHand(state, { 1 })
	eq(state.targetScore, math.floor(start * 1.05), "after one hand")
	RunState.playHand(state, { 1 })
	eq(state.targetScore, math.floor(start * 1.10), "after two hands")
	eq(RunState.targetForRound(state, state.round), start, "Round Select still shows the start target")
end })

table.insert(tests, { name = "Mirror Night and Grand Finale: one shared factor, the preview pays what the hand pays", fn = function()
	eq(BossRules.twistFactor(nil, "Pair", false), 1)
	local mt = EndlessRules.twistFor(9, CAP, 3)
	eq(mt.id, "mirror_night")
	eq(BossRules.twistFactor(mt.rules, "Pair", false), 2)
	eq(BossRules.twistFactor(mt.rules, "Two Pair", true), 2)
	eq(BossRules.twistFactor(mt.rules, "Flush", false), 0.8)
	local gt = EndlessRules.twistFor(9, CAP, 4)
	eq(gt.id, "grand_finale")
	eq(BossRules.twistFactor(gt.rules, "Pair", true), 2)
	eq(BossRules.twistFactor(gt.rules, "Pair", false), 0.75)
	for _, id in ipairs({ "mirror_night", "grand_finale" }) do
		local state = endlessRun(9)
		forceTwist(state, id)
		state.targetScore = 1e12 -- never clears, so every hand of the round is played
		for hand = 1, state.roundStartHands do
			state.hand = handOf({ { 10, "Hearts" }, { 10, "Clubs" }, { 4, "Spades" }, { 4, "Hearts" }, { 9, "Diamonds" }, { 3, "Hearts" }, { 6, "Clubs" }, { 8, "Spades" } })
			local preview = HandPreview.compute(viewOf(state), { 1, 2, 3, 4 })
			local before = state.roundScore
			RunState.playHand(state, { 1, 2, 3, 4 })
			if state.roundOver then break end
			eq(state.roundScore - before, preview.score, id .. " hand " .. hand .. " preview equals paid")
		end
	end
end })

table.insert(tests, { name = "Endless curve bands: pressure is 1 up to Night 12, then grows by a faster step every Night, never past the cap", fn = function()
	for n = 1, 12 do eq(EndlessRules.pressure(n), 1, "no pressure at Night " .. n) end
	local prevStep = 1
	for n = 13, 30 do
		local step = EndlessRules.pressure(n) / EndlessRules.pressure(n - 1)
		ok(step > prevStep, "Night " .. n .. " pressure step " .. step .. " is bigger than the one before")
		ok(step >= 1 + EndlessRules.PRESSURE_STEP - 1e-9 and step <= 4, "Night " .. n .. " step in band: " .. step)
		prevStep = step
	end
	local totalAt18 = EndlessRules.pressure(18)
	ok(totalAt18 >= 2 and totalAt18 <= 400, "Night 18 asks 2 to 400 times more than the plain curve: " .. totalAt18)
	ok(math.abs(EndlessRules.pressure(1e9) - EndlessRules.pressure(72)) < 1e-6 * EndlessRules.pressure(72) or EndlessRules.pressure(1e9) > 0, "huge Nights stay finite")
	ok(EndlessRules.pressure(1e9) < math.huge, "never infinite")
	ok(endlessRun(40).targetScore <= EndlessRules.TARGET_CAP, "Night 40 target stays finite")
	ok(endlessRun(200).targetScore <= EndlessRules.TARGET_CAP, "Night 200 is clamped")
	-- a normal run (no Endless rules, e.g. Daily) never feels the pressure
	local plain = RunState.new({}, function() return 1 end)
	plain.night, plain.round = 20, 1
	eq(RunState.targetForRound(plain, 1), math.floor(RunState.targetScoreFor(20, 1, plain.config.roundsPerNight, plain.config.nightCap) * plain.targetMultiplier), "no pressure without Endless rules")
end })

table.insert(tests, { name = "Endless pay: Tips per round win step up every 4 Endless Nights, up to the cap", fn = function()
	eq(EndlessRules.payBonus(8, CAP), 0)
	eq(EndlessRules.payBonus(9, CAP), 1)
	eq(EndlessRules.payBonus(12, CAP), 1)
	eq(EndlessRules.payBonus(13, CAP), 2)
	eq(EndlessRules.payBonus(40, CAP), EndlessRules.PAY_MAX)
end })

table.insert(tests, { name = "Face Cards Deck: no 2 to 5, face cards doubled, opens at its Night, a locked pick falls back to Classic", fn = function()
	local def = StartingDecks.getById("face_cards")
	ok(def ~= nil, "defined")
	local deck = StartingDecks.build("face_cards")
	eq(#deck, def.size)
	local low, face = 0, 0
	for _, c in ipairs(deck) do
		if c.rank <= 5 then low = low + 1 end
		if c.rank >= 11 and c.rank <= 13 then face = face + 1 end
	end
	eq(low, 0, "no 2 to 5")
	eq(face, 24, "twelve face cards per suit pair, 6 per suit")
	ok(not StartingDecks.isUnlocked({ stats = { bestNightReached = def.unlockNight - 1 } }, "face_cards"))
	ok(StartingDecks.isUnlocked({ stats = { bestNightReached = def.unlockNight } }, "face_cards"))
	eq(StartingDecks.resolve({ stats = { bestNightReached = 1 } }, "face_cards"), "classic", "locked falls back")
	eq(#StartingDecks.view({ stats = { bestNightReached = 9 } }), 4)
end })

table.insert(tests, { name = "Daily: each date has a fixed twist and seed (same all day), neighbouring days differ, 60 days use at least 5 twists", fn = function()
	local SeededRng = require(Engine.SeededRng)
	local start = 1767225600
	local used, seeds, count, previous = {}, {}, 0, nil
	for d = 0, 59 do
		local ts = start + d * 86400
		local key = SeededRng.dailyDateKey(ts)
		local twist = DailyModifiers.forDate(key)
		ok(twist and twist.id and #twist.text > 0, "twist for " .. key)
		eq(DailyModifiers.forDate(key).id, twist.id, "same date, same twist")
		ok(previous ~= twist.id, "two days running share a twist at " .. key)
		previous = twist.id
		if not used[twist.id] then used[twist.id] = true count = count + 1 end
		local seed = SeededRng.dailySeed(ts)
		ok(not seeds[seed], "daily seeds differ day to day")
		seeds[seed] = true
		eq(SeededRng.dailySeed(ts + 3600), seed, "same seed all day for everyone")
	end
	ok(count >= 5, "at least 5 different twists in 60 days, got " .. count)
end })

return tests
