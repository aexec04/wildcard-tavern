-- Guide content: every guide item is checked against the real engine so the guide can never drift from the game.
-- Item ids exist in the engine, every item has a tip, bestWith is optional and names a real partner, text length limits,
-- no banned words, the First Night is a 6 step picture sequence with 5 word captions, and the Scoring Math numbers equal what
-- Scoring.calculate returns for the same cards.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local function words(s)
	local c = 0
	for _ in tostring(s):gmatch("%S+") do c = c + 1 end
	return c
end

local function hasBanned(s)
	s = tostring(s)
	return s:find("\226\128\148") or s:find("\226\128\147") or s:lower():find("balatro")
end

-- Every player-facing string of an item, with a label.
local TEXT_FIELDS = { "line", "text", "caption", "tip", "bestWith", "best", "score", "short", "name", "title" }
local function eachItem(GT, fn)
	for _, topic in ipairs(GT.Topics) do
		for _, it in ipairs(topic.items()) do
			fn(topic, it)
			for _, row in ipairs(it.tags or {}) do fn(topic, row) end
		end
	end
end

table.insert(tests, { name = "Guide content: every item id exists in the engine (cards, hands, tags, patron, boss)", fn = function()
	local Card, GT = require(ENGINE.Card), require(ENGINE.GuideTopics)
	local Scoring, Tags, Patrons, BossRounds = require(ENGINE.Scoring), require(ENGINE.Tags), require(ENGINE.Patrons), require(ENGINE.BossRounds)
	local tables = { garnishes = Card.Garnishes, specials = Card.Specials, stamps = Card.Stamps, marks = Card.Marks }
	for topicId, defs in pairs(tables) do
		for _, it in ipairs(GT.Topics[GT.topicIndex(topicId)].items()) do
			expectTrue(defs[it.id], topicId .. " item " .. tostring(it.id) .. " is not in the engine")
		end
	end
	for _, it in ipairs(GT.Topics[GT.topicIndex("hands")].items()) do
		expectTrue(Scoring.HandBase[it.name], "hand " .. it.name .. " is not in Scoring.HandBase")
	end
	for _, tag in ipairs(GT.Topics[GT.topicIndex("tags")].items()[1].tags) do
		expectTrue(Tags.getById(tag.id), "tag " .. tag.id .. " is not in Tags")
	end
	local pat = GT.Topics[GT.topicIndex("patrons")].items()[1].patron
	expectTrue(Patrons.getById(pat.id), "guide patron is not in Patrons")
	local boss = GT.Topics[GT.topicIndex("boss")].items()[1].boss
	local found = false
	for _, b in ipairs(BossRounds.Definitions) do if b.id == boss.id then found = true end end
	expectTrue(found, "guide boss is not in BossRounds")
end })

table.insert(tests, { name = "Guide content: every item has a nonempty tip; bestWith is optional but must name a real engine partner, never the same partner twice in a row, and at most 40 percent of items carry it", fn = function()
	local GT = require(ENGINE.GuideTopics)
	local skip = { controls = true, scoringmath = true, firstnight = true }
	local count, withCount, lastTopic, lastWith = 0, 0, nil, nil
	eachItem(GT, function(topic, it)
		if skip[topic.id] or topic.kind == "keys" then return end
		if topic.kind == "tags" and it.tags then return end -- the Tags page's own tips live on its rows
		local who = topic.id .. " " .. tostring(it.id or it.key or it.name)
		expectTrue(type(it.tip) == "string" and #it.tip > 0, who .. " has no tip")
		expectTrue(words(it.tip) < 10, who .. " tip too long: " .. it.tip)
		if it.bestWith ~= nil or it.with ~= nil then
			withCount = withCount + 1
			expectTrue(type(it.bestWith) == "string" and #it.bestWith > 0, who .. " has with but no bestWith")
			expectTrue(words(it.bestWith) < 10, who .. " bestWith too long: " .. it.bestWith)
			expectTrue(it.with and GT.partner(it.with), who .. " partner " .. tostring(it.with) .. " does not exist in the engine")
			expectTrue(it.bestWith:find(GT.partner(it.with).name, 1, true), who .. " bestWith does not name its partner")
			expectTrue(not (lastTopic == topic.id and lastWith == it.with), who .. " points at the same partner as the item before it")
			lastTopic, lastWith = topic.id, it.with
		else
			lastTopic, lastWith = nil, nil
		end
		count = count + 1
	end)
	expectTrue(withCount <= count * 0.4, withCount .. " of " .. count .. " items have bestWith (cap is 40 percent)")
	expectTrue(count >= 40, "only " .. count .. " items carry tips")
	-- the tip table has no dead entries
	for group, entries in pairs(GT.Tips) do
		for key, t in pairs(entries) do
			expectTrue(t.with == nil or GT.partner(t.with), group .. " " .. key .. " partner " .. tostring(t.with) .. " is missing from the engine")
		end
	end
end })

table.insert(tests, { name = "Guide content: text limits (lines 12 words or fewer, steps 5 words) and no banned words anywhere in the guide", fn = function()
	local GT = require(ENGINE.GuideTopics)
	eachItem(GT, function(topic, it)
		for _, f in ipairs(TEXT_FIELDS) do
			local v = it[f]
			if type(v) == "string" then
				expectTrue(not hasBanned(v), topic.id .. " " .. f .. " has a banned word or dash: " .. v)
				if f == "line" or f == "text" or f == "short" or f == "caption" then
					expectTrue(words(v) <= 12, topic.id .. " " .. f .. " is " .. words(v) .. " words: " .. v)
				end
			end
		end
		for _, row in ipairs(it.explain or {}) do
			expectTrue(words(row.text) <= 12 and not hasBanned(row.text), "patron explain: " .. row.text)
		end
		if it.line and it.boss then expectTrue(words(it.line) <= 12, "boss line") end
		if it.boss then expectTrue(words(it.boss.rule) <= 12, "boss rule is " .. words(it.boss.rule) .. " words") end
		if it.caption then expectTrue(words(it.caption) <= 12, "tags caption") end
	end)
	for _, t in ipairs(GT.Topics) do expectTrue(not hasBanned(t.label .. t.title), t.id .. " title") end
end })

table.insert(tests, { name = "Guide content: Your First Night is a 6 step picture sequence with a 5 word caption and an icon key each", fn = function()
	local GT = require(ENGINE.GuideTopics)
	local topic = GT.Topics[GT.topicIndex("firstnight")]
	expectTrue(topic and topic.label == "Your First Night", "topic exists")
	expectTrue(#topic.steps == 6, "6 steps, got " .. #topic.steps)
	local want = { "deal", "pick", "play", "score", "shop", "next" }
	local items = topic.items()
	expectTrue(#items == 6, "6 items")
	for i, st in ipairs(topic.steps) do
		expectTrue(st.key == want[i], "step " .. i .. " is " .. st.key)
		expectTrue(type(st.icon) == "string" and #st.icon > 0, "step " .. i .. " icon key")
		expectTrue(words(st.caption) == 5, "step " .. i .. " caption is " .. words(st.caption) .. " words: " .. st.caption)
		expectTrue(items[i].step == i and items[i].iconKey == st.icon and items[i].text == st.caption, "item " .. i .. " mirrors its step")
		expectTrue(not st.caption:find("%d"), "no hand typed numbers in a caption")
	end
end })

table.insert(tests, { name = "Guide content: Scoring Math numbers are the real Scoring.calculate results for a Pair of 7s", fn = function()
	local Card, GT = require(ENGINE.Card), require(ENGINE.GuideTopics)
	local HE, Scoring = require(ENGINE.HandEvaluator), require(ENGINE.Scoring)
	local function real(garnish)
		local cards = {}
		for i, c in ipairs({ { 7, "Hearts" }, { 7, "Clubs" }, { 13, "Spades" }, { 6, "Diamonds" }, { 3, "Hearts" } }) do cards[i] = Card.new(c[1], c[2]) end
		if garnish then cards[1].garnish = garnish end
		return Scoring.calculate(HE.evaluate(cards), {}, { rng = Scoring.noLuck })
	end
	local score, chips, mult = real(nil)
	local zScore, zChips, zMult = real("zesty")
	local items = GT.Topics[GT.topicIndex("scoringmath")].items()
	expectTrue(#items >= 4, "at least 4 math rows")
	expectTrue(items[1].math.hand == "Pair", "example hand is a Pair")
	expectTrue(items[1].math.baseChips == Scoring.HandBase.Pair.chips and items[1].math.baseMult == Scoring.HandBase.Pair.mult, "base numbers from HandBase")
	expectTrue(items[3].math.score == score and score == chips * mult, "score is Chips x Mult from the real function")
	expectTrue(items[4].math.score == zScore and zScore == zChips * zMult and zScore > score, "Zesty example is real and higher")
	local function has(line, v) return line:find(string.format("%g", v), 1, true) ~= nil end
	expectTrue(has(items[1].line, Scoring.HandBase.Pair.chips) and has(items[1].line, Scoring.HandBase.Pair.mult), "base line shows the base numbers: " .. items[1].line)
	expectTrue(has(items[2].line, chips), "cards line shows total Chips: " .. items[2].line)
	expectTrue(has(items[3].line, chips) and has(items[3].line, mult) and has(items[3].line, score), "total line: " .. items[3].line)
	expectTrue(has(items[4].line, zChips) and has(items[4].line, zMult) and has(items[4].line, zScore), "Zesty line: " .. items[4].line)
	-- drift check: change a base value in the engine, the page follows
	local old = Scoring.HandBase.Pair.mult
	Scoring.HandBase.Pair.mult = old + 1
	local ok, again = pcall(function() return GT.Topics[GT.topicIndex("scoringmath")].items()[3].math.mult end)
	Scoring.HandBase.Pair.mult = old
	expectTrue(ok and again == mult + 1, "Scoring Math follows the engine")
end })

return tests
