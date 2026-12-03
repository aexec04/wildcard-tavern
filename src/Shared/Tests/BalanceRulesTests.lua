--[[
	Shared/Tests/BalanceRulesTests.lua
	Balance and rules verification on the pure engine: every Boss rule does what its fields say (and never helps the player),
	every skip Tag grants correctly, and extreme stacks never give NaN, infinity or an endless loop.
	Registered by one line near the end of EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local Card = require(Engine.Card)
local HandEvaluator = require(Engine.HandEvaluator)
local Scoring = require(Engine.Scoring)
local Patrons = require(Engine.Patrons)
local RunState = require(Engine.RunState)
local BossRounds = require(Engine.BossRounds)
local Tags = require(Engine.Tags)
local EndlessRules = require(Engine.EndlessRules)

local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end
local function finite(x) return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge end

local function cardsOf(list)
	local out = {}
	for i, rs in ipairs(list) do out[i] = Card.new(rs[1], rs[2]) end
	return out
end

local function one() return 1 end

-- A fresh run at the start of a Boss Round (nil id = the same round with no boss rule), Night `night`.
local function roundWith(bossId, night)
	local state = RunState.new(nil, one)
	state.night = night or 4
	state.round = state.config.roundsPerNight
	state.nightBossModifier = bossId and BossRounds.getById(bossId) or nil
	state.bossRoundsEnabled = bossId ~= nil
	RunState.startRound(state)
	state.targetScore = 10 ^ 12
	return state
end

local function setHand(state, list)
	state.hand = cardsOf(list)
end

local function indices(n)
	local t = {}
	for i = 1, n do t[i] = i end
	return t
end

-- ===== Boss rules =====

table.insert(tests, { name = "Boss rules: ids are unique, tiered 1/3/6/7, each reachable, each has rule lines and a description", fn = function()
	local seen = {}
	for _, def in ipairs(BossRounds.Definitions) do
		ok(not seen[def.id], "duplicate boss id " .. def.id)
		seen[def.id] = true
		ok(def.minNight == 1 or def.minNight == 3 or def.minNight == 6 or def.minNight == 7, def.id .. " tier " .. tostring(def.minNight))
		ok(type(def.description) == "string" and #def.description > 0, def.id .. " description")
		eq(BossRounds.getById(def.id), def, def.id .. " getById")
	end
	-- every boss can be drawn at some Night (BossRounds.pick, rng sweep over the pool)
	local reachable = {}
	for night = 1, 12 do
		for k = 1, 80 do
			local roll = k
			local pick = BossRounds.pick(function(n) return ((roll * 7919) % n) + 1 end, night)
			ok(pick and pick.minNight <= night, "pick returned a boss above its minNight")
			reachable[pick.id] = true
		end
	end
	for _, def in ipairs(BossRounds.Definitions) do
		ok(reachable[def.id], def.id .. " is never drawn by BossRounds.pick (dead boss)")
	end
end })

table.insert(tests, { name = "Boss rules: every boss sets up its round exactly as its fields say", fn = function()
	for _, def in ipairs(BossRounds.Definitions) do
		local night = math.max(def.minNight, 1)
		local boss = roundWith(def.id, night)
		local control = roundWith(nil, night)
		eq(boss.bossModifier and boss.bossModifier.id, def.id, def.id .. " is the live rule")
		ok(control.bossModifier == nil, "control has no rule")
		local wantHand = math.max(5, control.config.handSize + (def.handSizeDelta or 0))
		eq(#boss.hand, wantHand, def.id .. " hand size")
		local wantHands = def.handsPerRoundOverride or control.handsRemaining
		eq(boss.handsRemaining, math.max(1, wantHands), def.id .. " hands")
		local wantDiscards = math.max(0, control.discardsRemaining + (def.discardsDelta or 0))
		if def.minDiscards then wantDiscards = math.max(wantDiscards, math.min(def.minDiscards, control.discardsRemaining)) end
		eq(boss.discardsRemaining, wantDiscards, def.id .. " discards")
		-- target: the boss's own multiplier on the same Night's boss target
		local baseBoss = RunState.targetForRound(roundWith(nil, night), control.config.roundsPerNight)
		boss.bossRoundsEnabled = true
		local target = RunState.targetForRound(boss, boss.config.roundsPerNight)
		local wantTarget = math.floor(baseBoss * (def.targetScoreMultiplier or 1))
		ok(math.abs(target - wantTarget) <= 1, def.id .. " target " .. target .. " vs " .. wantTarget)
	end
end })

-- Hand used to trigger every score rule at once: a Flush of King, Queen, Jack, 9, 3 of Hearts (face cards, odd ranks, Hearts).
local FLUSH = { { 13, "Hearts" }, { 12, "Hearts" }, { 11, "Hearts" }, { 9, "Hearts" }, { 3, "Hearts" } }

local function playFlush(bossId, patrons)
	local state = roundWith(bossId, 7)
	for _, p in ipairs(patrons or {}) do table.insert(state.ownedPatrons, p) end
	local def = bossId and BossRounds.getById(bossId)
	local list = {}
	for i = 1, 5 do list[i] = FLUSH[i] end
	local need = def and def.requiredCardsPerHand
	local count = need or 5
	local pick = {}
	for i = 1, count do pick[i] = FLUSH[i] end
	-- pad the hand with filler so the played indices are the first `count` cards
	local filler = { { 2, "Clubs" }, { 4, "Spades" }, { 6, "Diamonds" }, { 8, "Clubs" }, { 10, "Spades" }, { 5, "Diamonds" }, { 7, "Clubs" }, { 14, "Spades" } }
	for _, f in ipairs(filler) do pick[#pick + 1] = f end
	setHand(state, pick)
	local result = RunState.playHand(state, indices(count))
	return result.score, state, result
end

table.insert(tests, { name = "Boss rules: no boss rule ever raises a hand's score, and each score rule really lowers it", fn = function()
	local base = playFlush(nil)
	ok(base > 0, "control Flush scores")
	for _, def in ipairs(BossRounds.Definitions) do
		if not (def.requiredCardsPerHand and def.requiredCardsPerHand < 5 and def.requiredCardsPerHand ~= 5) then
			local score = playFlush(def.id)
			ok(finite(score) and score >= 0, def.id .. " score is a plain number")
			ok(score <= base + 1e-9, def.id .. " scored MORE than no rule (" .. score .. " vs " .. base .. ")")
			local lowers = (def.chipsMultiplier and def.chipsMultiplier < 1) or (def.multMultiplier and def.multMultiplier < 1)
				or (def.firstHandMultiplier and def.firstHandMultiplier < 1) or def.firstCardOut
				or (def.noScoreHandTypes and def.noScoreHandTypes["Flush"])
				or def.debuff == "Hearts" or def.debuff == "FaceCards" or def.debuff == "OddRanks"
			if lowers then
				ok(score < base, def.id .. " should lower this Flush but did not (" .. score .. " vs " .. base .. ")")
			else
				eq(score, base, def.id .. " should not touch this Flush")
			end
		end
	end
end })

table.insert(tests, { name = "Boss rules: suit and hand-type blocks score exactly 0 where the text says", fn = function()
	-- Picky Eater: Flush, Straight, Straight Flush score 0; a Pair still scores
	local function playExample(bossId, handName)
		local state = roundWith(bossId, 7)
		local cards = {}
		for i, rs in ipairs(HandEvaluator.Examples[handName]) do cards[i] = rs end
		setHand(state, cards)
		return RunState.playHand(state, indices(#cards)).score
	end
	eq(playExample("picky_eater", "Flush"), 0)
	eq(playExample("picky_eater", "Straight"), 0)
	ok(playExample("picky_eater", "Pair") > 0, "Pair still scores under Picky Eater")
	eq(playExample("pair_patrol", "High Card"), 0)
	ok(playExample("pair_patrol", "Pair") > 0, "Pair passes Pair Patrol")
	-- Heavy Hands: fewer than 3 cards is refused
	local heavy = roundWith("heavy_hands", 4)
	setHand(heavy, { { 5, "Hearts" }, { 5, "Clubs" }, { 9, "Spades" }, { 2, "Clubs" }, { 3, "Clubs" }, { 4, "Clubs" }, { 6, "Clubs" }, { 8, "Clubs" } })
	ok(not pcall(RunState.playHand, heavy, { 1, 2 }), "Heavy Hands refuses 2 cards")
	ok(pcall(RunState.playHand, heavy, { 1, 2, 3 }), "Heavy Hands takes 3 cards")
end })

table.insert(tests, { name = "Boss rules: Quiet Tavern, Crowded Counter, Short Table and Penny Wise act on Patrons and Tips", fn = function()
	-- pick Patrons that pay Chips on a Flush with a bare context
	local chipPatrons = {}
	local hand = HandEvaluator.evaluate(cardsOf(FLUSH))
	for _, def in ipairs(Patrons.Definitions) do
		local okCall, bonus = pcall(def.effect, hand, { allPlayedCards = cardsOf(FLUSH), heldCards = {}, handLevels = {}, night = 4, round = 3, tips = 5, handsRemaining = 2, discardsRemaining = 2, rng = Scoring.noLuck, ownedPatrons = {}, patronIndex = 1 })
		if okCall and type(bonus) == "table" and (bonus.chips or 0) > 0 and not bonus.multMultiplier and not bonus.tips then
			chipPatrons[#chipPatrons + 1] = def
			if #chipPatrons == 5 then break end
		end
	end
	ok(#chipPatrons == 5, "found five plain Chips Patrons for the test, got " .. #chipPatrons)
	local control = playFlush(nil, chipPatrons)
	local quiet = playFlush("quiet_tavern", chipPatrons)
	ok(quiet < control, "Quiet Tavern lowers Patron Chips")
	local noPatrons = playFlush(nil)
	local cap = playFlush("crowded_counter", chipPatrons)
	ok(cap < control and cap > noPatrons, "Crowded Counter keeps the first four Patrons")
	local sit = playFlush("short_table", chipPatrons)
	ok(sit < control and sit > noPatrons, "Short Table sits the last Patron out")
	eq(sit, cap, "Short Table with five Patrons equals a cap of four")
	-- Penny Wise: Tips from scoring are not paid
	local tipPatron
	for _, def in ipairs(Patrons.Definitions) do
		local okCall, bonus = pcall(def.effect, hand, { allPlayedCards = cardsOf(FLUSH), heldCards = {}, handLevels = {}, night = 4, round = 3, tips = 5, handsRemaining = 2, discardsRemaining = 2, rng = Scoring.noLuck, ownedPatrons = {}, patronIndex = 1 })
		if okCall and type(bonus) == "table" and (bonus.tips or 0) > 0 then tipPatron = def break end
	end
	ok(tipPatron ~= nil, "found a Patron that pays Tips on a Flush")
	local _, s1 = playFlush(nil, { tipPatron })
	local _, s2 = playFlush("penny_wise", { tipPatron })
	local startTips = roundWith(nil, 7).tips
	ok(s1.tips > startTips, "control pays Tips for the Flush")
	eq(s2.tips, startTips, "Penny Wise pays no scoring Tips")
end })

table.insert(tests, { name = "Boss rules: Tips rules (The Tab, Steep Tab, Double Tab, Cold Start, Empty Pockets) never take Tips below 0", fn = function()
	for _, id in ipairs({ "the_tab", "steep_tab", "double_tab" }) do
		local def = BossRounds.getById(id)
		local state = roundWith(id, 4)
		state.tips = 3
		setHand(state, { { 2, "Hearts" }, { 3, "Clubs" }, { 4, "Spades" }, { 5, "Diamonds" }, { 7, "Hearts" }, { 9, "Clubs" }, { 10, "Clubs" }, { 12, "Spades" } })
		RunState.playHand(state, indices(5))
		eq(state.tips, math.max(0, 3 - def.tipsLostPerCardPlayed * 5), id .. " Tips lost per card")
		ok(state.tips >= 0, id .. " never negative")
	end
	local cold = RunState.new(nil, one)
	cold.tips = 1
	cold.round = cold.config.roundsPerNight
	cold.nightBossModifier = BossRounds.getById("cold_start")
	RunState.startRound(cold)
	eq(cold.tips, 0)
	-- Empty Pockets: only the most played hand type wipes Tips
	local pockets = roundWith("empty_pockets", 4)
	pockets.tips = 9
	setHand(pockets, { { 5, "Hearts" }, { 5, "Clubs" }, { 9, "Spades" }, { 2, "Clubs" }, { 3, "Diamonds" }, { 4, "Clubs" }, { 6, "Clubs" }, { 8, "Clubs" } })
	RunState.playHand(pockets, { 1, 2, 3, 4, 5 })
	eq(pockets.tips, 0, "the first play of a hand type is the most played, so the wipe fires")
end })

table.insert(tests, { name = "Boss rules: exact card count, forced discards and no repeats", fn = function()
	for id, need in pairs({ full_table = 5, four_top = 4, one_at_a_time = 1 }) do
		local state = roundWith(id, 6)
		setHand(state, { { 2, "Hearts" }, { 3, "Clubs" }, { 4, "Spades" }, { 5, "Diamonds" }, { 7, "Hearts" }, { 9, "Clubs" }, { 10, "Clubs" }, { 12, "Spades" } })
		ok(not pcall(RunState.playHand, state, indices(need == 5 and 4 or need + 1)), id .. " refuses the wrong count")
		ok(pcall(RunState.playHand, state, indices(need)), id .. " takes exactly " .. need)
	end
	for id, n in pairs({ rowdy_crowd = 2, wild_crowd = 3, slow_night = 1 }) do
		local state = roundWith(id, 6)
		local before = #state.hand
		setHand(state, { { 2, "Hearts" }, { 3, "Clubs" }, { 4, "Spades" }, { 5, "Diamonds" }, { 7, "Hearts" }, { 9, "Clubs" }, { 10, "Clubs" }, { 12, "Spades" } })
		local pile = #state.discardPile
		RunState.playHand(state, { 1 })
		eq(#state.hand, before, id .. " keeps the hand full")
		eq(#state.discardPile, pile + 1 + n, id .. " tosses " .. n .. " extra cards")
	end
	local rep = roundWith("no_repeats", 4)
	setHand(rep, { { 5, "Hearts" }, { 5, "Clubs" }, { 9, "Spades" }, { 2, "Clubs" }, { 3, "Diamonds" }, { 4, "Clubs" }, { 6, "Clubs" }, { 8, "Clubs" } })
	ok(RunState.playHand(rep, { 1, 2 }).score > 0, "first Pair scores")
	setHand(rep, { { 7, "Hearts" }, { 7, "Clubs" }, { 9, "Spades" }, { 2, "Clubs" }, { 3, "Diamonds" }, { 4, "Clubs" }, { 6, "Clubs" }, { 8, "Clubs" } })
	eq(RunState.playHand(rep, { 1, 2 }).score, 0, "second Pair scores 0")
end })

-- ===== Tags =====

table.insert(tests, { name = "Tags: every Tag is well formed and Tags.pick can reach each one", fn = function()
	local seen = {}
	for _, tag in ipairs(Tags.Definitions) do
		ok(not seen[tag.id], "duplicate tag " .. tag.id)
		seen[tag.id] = true
		ok(type(tag.name) == "string" and #tag.name > 0 and type(tag.description) == "string" and type(tag.apply) == "function", tag.id)
		ok(type(tag.short) == "string" and #tag.short <= 40, tag.id .. " short line fits the Skip plate")
		eq(Tags.getById(tag.id), tag)
	end
	local reached = {}
	for i = 1, #Tags.Definitions do reached[Tags.pick(function() return i end).id] = true end
	for _, tag in ipairs(Tags.Definitions) do ok(reached[tag.id], tag.id .. " is unreachable from Tags.pick") end
end })

table.insert(tests, { name = "Tags: Tip Jar pays 1 to (win reward - 1) Tips, never decreasing with the Night, at any Night", fn = function()
	local tag = Tags.getById("tip_jar")
	local last = 0
	for night = 1, 200 do
		local state = RunState.new(nil, one)
		state.night = night
		local before = state.tips
		local result = tag.apply(state)
		eq(result.kind, "tips")
		eq(state.tips - before, result.amount, "Tips granted equal the reported amount")
		ok(result.amount >= 1 and result.amount <= state.config.tipsPerRoundWin - 1, "Night " .. night .. " amount " .. result.amount)
		ok(result.amount >= last, "Tip Jar never shrinks as Nights climb")
		last = result.amount
	end
end })

table.insert(tests, { name = "Tags: Tip Jar and the On the House fallback never pay 0 Tips, even when a run pays only 1 Tip per round", fn = function()
	for win = 1, 8 do
		local state = RunState.new(nil, one)
		state.config.tipsPerRoundWin = win
		local before = state.tips
		local r = Tags.getById("tip_jar").apply(state)
		ok(r.amount >= 1 and state.tips - before == r.amount, "win " .. win .. " Tip Jar paid " .. r.amount)
		local full = RunState.new(nil, one)
		full.config.tipsPerRoundWin = win
		local r2 = Tags.getById("on_the_house").apply(full)
		ok(r2.kind == "tips" and r2.amount >= 1, "win " .. win .. " fallback paid " .. tostring(r2.amount))
	end
end })

table.insert(tests, { name = "Tags: On the House grants one unowned Patron, and falls back to Tips when full or when none are left", fn = function()
	local tag = Tags.getById("on_the_house")
	local state = RunState.new(nil, one)
	local result = tag.apply(state, { rng = one, patronSlotLimit = RunState.patronSlotLimit(state) })
	eq(result.kind, "patron")
	eq(#state.ownedPatrons, 1)
	eq(state.ownedPatrons[1], result.patron)
	-- a second grant never duplicates
	tag.apply(state, { rng = one, patronSlotLimit = 5 })
	ok(state.ownedPatrons[1].id ~= state.ownedPatrons[2].id, "no duplicate Patron")
	-- full table: Tips instead, table unchanged
	local full = RunState.new(nil, one)
	for i = 1, 5 do table.insert(full.ownedPatrons, Patrons.Definitions[i]) end
	local tips = full.tips
	local r = tag.apply(full, { rng = one, patronSlotLimit = 5 })
	eq(r.kind, "tips"); ok(r.fallback, "fallback flagged"); eq(#full.ownedPatrons, 5); ok(full.tips > tips)
	-- no ctx at all behaves as full (never over the cap)
	local bare = RunState.new(nil, one)
	local r2 = tag.apply(bare)
	eq(r2.kind, "tips"); eq(#bare.ownedPatrons, 0)
	-- every Patron owned
	local all = RunState.new(nil, one)
	for _, p in ipairs(Patrons.Definitions) do table.insert(all.ownedPatrons, p) end
	eq(tag.apply(all, { rng = one, patronSlotLimit = #Patrons.Definitions + 1 }).kind, "tips")
	-- a Reserved slot raises the cap: the grant honours the real limit
	local wide = RunState.new(nil, one)
	for i = 1, 5 do table.insert(wide.ownedPatrons, Patrons.Definitions[i]) end
	eq(tag.apply(wide, { rng = one, patronSlotLimit = 6 }).kind, "patron")
	eq(#wide.ownedPatrons, 6)
end })

table.insert(tests, { name = "Tags: Sale Day takes 3 Tips off Patron and Pack prices (floor 1), stacks, and ends with the shop visit", fn = function()
	local tag = Tags.getById("sale_day")
	local state = RunState.new(nil, one)
	local cheap = { price = 2, id = "x" }
	local dear = { price = 9, id = "y" }
	eq(RunState.patronPrice(state, dear), 9)
	local r = tag.apply(state)
	eq(r.kind, "discount"); eq(r.amount, 3)
	eq(RunState.patronPrice(state, dear), 6)
	eq(RunState.patronPrice(state, cheap), 1, "never below 1 Tip")
	eq(RunState.packPrice(state, { price = 4, id = "p" }), 1)
	tag.apply(state)
	eq(state.nextShopDiscount, 6, "two Sale Days stack")
	eq(RunState.patronPrice(state, dear), 3)
	state.roundOver = true
	RunState.advanceToNextRound(state)
	ok(state.nextShopDiscount == nil, "the discount ends with the visit")
	eq(RunState.patronPrice(state, dear), 9)
end })

-- ===== Extreme stacks =====

local function stackContext(levels, rng)
	local hl = {}
	for _, name in ipairs(HandEvaluator.HandOrder) do hl[name] = levels end
	local specials = {}
	for _, p in ipairs(Patrons.Definitions) do specials[p.id] = "rainbow" end
	return {
		allPlayedCards = nil, heldCards = {}, handLevels = hl, ownedPatronSpecials = specials, rng = rng,
		night = 99, round = 3, tips = 1000, handsRemaining = 1, discardsRemaining = 0, isLastHand = true,
		handStatsBefore = {},
	}
end

table.insert(tests, { name = "Extreme stacks: all Patrons seated, every hand type, huge levels and luck always hitting stay finite", fn = function()
	local cardPool = {}
	for _, g in ipairs({ "chips", "mult", "xmult", "lucky", "iron", "brittle", "glass" }) do cardPool[#cardPool + 1] = g end
	for _, name in ipairs(HandEvaluator.HandOrder) do
		for _, levels in ipairs({ 0, 50, 10000, 1000000 }) do
			local cards = cardsOf(HandEvaluator.Examples[name])
			-- put every garnish, special, stamp and mark that exists on the played cards and some held cards
			local garnishIds, specialIds, stampIds = {}, {}, {}
			for id in pairs(Card.Garnishes) do garnishIds[#garnishIds + 1] = id end
			for id in pairs(Card.Specials) do specialIds[#specialIds + 1] = id end
			for id in pairs(Card.Stamps) do stampIds[#stampIds + 1] = id end
			table.sort(garnishIds); table.sort(specialIds); table.sort(stampIds)
			for i, c in ipairs(cards) do
				c.garnish = garnishIds[(i % #garnishIds) + 1]
				c.special = specialIds[(i % #specialIds) + 1]
				c.stamp = stampIds[(i % #stampIds) + 1]
			end
			local held = {}
			for i = 1, 8 do held[i] = Card.new(2 + i, "Clubs"); held[i].garnish = garnishIds[(i % #garnishIds) + 1] end
			for _, rngPick in ipairs({ one, Scoring.noLuck }) do
				local ctx = stackContext(levels, rngPick)
				ctx.allPlayedCards = cards
				ctx.heldCards = held
				local result = HandEvaluator.evaluate(cards)
				-- the table cap is 5 seats, but Scoring takes any list: stress with every Patron at once
				local score, chips, mult, extra = Scoring.calculate(result, Patrons.Definitions, ctx)
				ok(finite(score) and finite(chips) and finite(mult), name .. " level " .. levels .. " gave " .. tostring(score))
				ok(score >= 0, name .. " score is not negative")
				ok(finite(extra.tipsEarned), name .. " Tips are finite")
				ok(#extra.breakdown < 5000, "breakdown stays bounded")
			end
		end
	end
end })

table.insert(tests, { name = "Extreme stacks: playHand caps the round score and targets stay whole numbers below 2^53", fn = function()
	local state = roundWith(nil, 4)
	state.targetScore = math.huge
	state.handLevels = {}
	for _, name in ipairs(HandEvaluator.HandOrder) do state.handLevels[name] = 1e12 end
	for i = 1, 5 do table.insert(state.ownedPatrons, Patrons.Definitions[i]) end
	setHand(state, { { 14, "Hearts" }, { 14, "Clubs" }, { 14, "Spades" }, { 14, "Diamonds" }, { 7, "Hearts" }, { 2, "Clubs" }, { 3, "Clubs" }, { 4, "Clubs" } })
	local before = os.clock()
	RunState.playHand(state, indices(5))
	ok(os.clock() - before < 2, "one hand resolves quickly")
	ok(finite(state.roundScore) and state.roundScore <= EndlessRules.TARGET_CAP, "round score finite and capped")
	-- Night 1 to 500, every round and boss: target a positive whole number within the cap
	for night = 1, 500, 7 do
		for round = 1, 3 do
			local s = RunState.new(nil, one)
			s.night = night
			local t = RunState.targetForRound(s, round)
			ok(finite(t) and t > 0 and t <= EndlessRules.TARGET_CAP and t == math.floor(t), "Night " .. night .. " round " .. round .. " target " .. tostring(t))
		end
	end
end })

table.insert(tests, { name = "Extreme stacks: a run of 400 hands with every Patron rule never produces NaN, negative Tips or a stuck round", fn = function()
	local state = roundWith(nil, 8)
	state.targetScore = 10 ^ 15
	state.handsRemaining = 400
	for i = 1, 5 do table.insert(state.ownedPatrons, Patrons.Definitions[i * 3]) end
	for k = 1, 400 do
		if #state.hand < 5 then break end
		local result = RunState.playHand(state, indices(5))
		ok(finite(result.score) and result.score >= 0, "hand " .. k .. " score")
		ok(finite(state.tips) and state.tips >= 0, "hand " .. k .. " Tips")
		ok(finite(state.roundScore), "hand " .. k .. " round score")
		if state.roundOver then break end
	end
end })

for _, t in ipairs(require(script.Parent.EndlessVarietyTests)) do table.insert(tests, t) end -- Endless twists, curve bands, Face Cards Deck, Daily variety
for _, t in ipairs(require(script.Parent.FuzzRegressionTests)) do table.insert(tests, t) end -- one test per bug tools/fuzz_engine.lua found

-- ===== Balance pass (Dec 1): weak Patron reworks and the Night 8 to 12 curve =====
-- The sim numbers behind these are in claude/BALANCE-REPORT.md (tools/test_balance_bands.lua re-runs them); here the rules themselves are pinned.
local function effectOf(id, cards, ctx)
	local result = HandEvaluator.evaluate(cardsOf(cards))
	local copy = {}
	for k, v in pairs(ctx or {}) do copy[k] = v end
	ctx = copy
	ctx.allPlayedCards = ctx.allPlayedCards or cardsOf(cards)
	ctx.handLevels = ctx.handLevels or {}
	return Patrons.getById(id).effect(result, ctx), result
end

table.insert(tests, { name = "Balance pass: weak Patron reworks pay their second effect and keep their old trigger", fn = function()
	-- All Matching: Flush as before, and a hand with 3 of one suit still pays +6 Mult
	local flush = { { 2, "Hearts" }, { 5, "Hearts" }, { 7, "Hearts" }, { 9, "Hearts" }, { 12, "Hearts" } }
	eq((effectOf("all_matching", flush)).mult, 22, "Flush")
	local three = { { 2, "Hearts" }, { 5, "Hearts" }, { 7, "Hearts" }, { 9, "Clubs" }, { 13, "Spades" } }
	eq((effectOf("all_matching", three)).mult, 6, "three of a suit")
	eq(effectOf("all_matching", { { 2, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 9, "Diamonds" }, { 13, "Hearts" } }), nil, "no suit trio")
	-- Double Down: Pair now pays a little
	eq((effectOf("double_down", { { 5, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 9, "Diamonds" }, { 13, "Hearts" } })).mult, 4, "Pair")
	eq((effectOf("double_down", { { 5, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 7, "Diamonds" }, { 13, "Hearts" } })).mult, 10, "Two Pair")
	-- Three's Company: 32 Mult and 1 Tip on a plain Three of a Kind
	local trips = effectOf("threes_company", { { 5, "Hearts" }, { 5, "Clubs" }, { 5, "Spades" }, { 9, "Diamonds" }, { 13, "Hearts" } })
	eq(trips.mult, 32); eq(trips.tips, 1)
	-- All Hands In: Full House +10
	eq((effectOf("all_hands_in", { { 5, "Hearts" }, { 5, "Clubs" }, { 5, "Spades" }, { 9, "Diamonds" }, { 9, "Hearts" } })).mult, 10)
	-- Fair Share: 6 Chips a scoring card, +4 Mult when all 5 score
	local fs = effectOf("fair_share", flush)
	eq(fs.chips, 30); eq(fs.mult, 4)
	-- Discard Special: Mult and Chips per Discard left
	local ds = effectOf("discard_special", flush, { discardsRemaining = 3 })
	eq(ds.mult, 6); eq(ds.chips, 15)
	-- Spare Shuffle 3 per Discard, Trail Boss 3 per Discard used (max 45) on a Flush too
	eq((effectOf("spare_shuffle", flush, { discardsRemaining = 2 })).mult, 6)
	eq((effectOf("trail_boss", flush, { discardsUsedTotal = 99 })).mult, 45)
	-- Full Palette: x1.6 Flush, x1.25 Straight
	eq((effectOf("full_palette", flush)).multMultiplier, 1.6)
	eq((effectOf("full_palette", { { 5, "Hearts" }, { 6, "Clubs" }, { 7, "Spades" }, { 8, "Diamonds" }, { 9, "Hearts" } })).multMultiplier, 1.25)
	-- The Apprentice: +3 Mult of its own even with nobody on its left
	eq((effectOf("the_apprentice", flush, { ownedPatrons = {}, patronIndex = 1 })).mult, 3)
end })

table.insert(tests, { name = "Balance pass: level scalers start at x1.5 and Pair and Two Pair scalers start above x1", fn = function()
	local ctx = { handLevels = {}, handStatsBefore = {} }
	local straight = { { 5, "Hearts" }, { 6, "Clubs" }, { 7, "Spades" }, { 8, "Diamonds" }, { 13, "Hearts" } }
	ok(math.abs((effectOf("express_line", straight, ctx)).multMultiplier - 1.3) < 1e-9, "Express Line at Level 0")
	local pair = { { 5, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 9, "Diamonds" }, { 13, "Hearts" } }
	ok(math.abs((effectOf("matchmaker", pair, ctx)).multMultiplier - 1.2) < 1e-9, "Matchmaker starts x1.2")
	local twoPair = { { 5, "Hearts" }, { 5, "Clubs" }, { 7, "Spades" }, { 7, "Diamonds" }, { 13, "Hearts" } }
	ok(math.abs((effectOf("double_feature", twoPair, ctx)).multMultiplier - 1.3) < 1e-9, "Double Feature starts x1.3")
	ok(math.abs((effectOf("triple_crown", twoPair, ctx)).multMultiplier - 1.3) < 1e-9, "Triple Crown at Level 0")
	local flush = { { 2, "Hearts" }, { 5, "Hearts" }, { 7, "Hearts" }, { 9, "Hearts" }, { 12, "Hearts" } }
	eq((effectOf("grand_larder", flush, ctx)).multMultiplier, 1.5, "Grand Larder at Level 0")
	for _, id in ipairs({ "express_line", "matchmaker", "double_feature", "triple_crown", "grand_larder" }) do
		ok(Patrons.getById(id).description:find("x1%.[2-5]"), id .. " text names its starting Mult")
	end
end })

table.insert(tests, { name = "Balance pass: Night 8 step 1.75 and Endless Nights 9 to 12 each grow targets by 3x, Nights 1 to 7 unchanged", fn = function()
	local old = { [2] = 2.67, [3] = 2.5, [4] = 2.5, [5] = 2.2, [6] = 1.82, [7] = 1.75 }
	local base = 100
	for n = 2, 7 do
		base = base * old[n]
		ok(math.abs(RunState.nightBaseScoreFor(n) - base) < 1e-6 * base, "Night " .. n .. " base is unchanged")
	end
	ok(math.abs(RunState.nightBaseScoreFor(8) / RunState.nightBaseScoreFor(7) - 1.75) < 1e-9, "Night 8 step")
	for n = 9, 12 do
		ok(math.abs(RunState.nightBaseScoreFor(n) / RunState.nightBaseScoreFor(n - 1) - 3.0) < 1e-9, "Night " .. n .. " step")
	end
end })


return tests
