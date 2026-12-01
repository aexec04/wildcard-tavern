--[[
	Shared/Engine/GuideTopics.lua
	The content of the How to Play guide, in ONE table. Client/HowToPlay draws it, Shared/Engine/GuideLayout sizes it.
	Pure Lua, no Roblox APIs.

	To add a topic: add one entry to GuideTopics.Topics.
	  { id, label (index button, short), title (panel title), kind, items = function() -> list of items }
	kind decides how the items are drawn: tiles, hands, pairs (before and after card), list (picture and text rows),
	patrons, boss, tags, keys. A new kind needs a planner in GuideLayout and a drawer in Client/HowToPlay.

	Garnishes, Specials, Stamps and Marks are built from Card.Garnishes / Card.Specials / Card.Stamps / Card.Marks, so a number changed in the
	rules changes the page. Their copy is in GuideTopics.Copy (best-when tip per id); the tests fail when an id has none.

	GuideTopics.pages(vw, vh) -> { pages, firstPage = { [topicId] = index }, layout }
	  page = { topic, title, kind, items, plan, n (page in topic), of (pages in topic) }
]]

local Engine = script.Parent
local Card = require(Engine.Card)
local CardWords = require(Engine.CardWords)
local HandEvaluator = require(Engine.HandEvaluator)
local Scoring = require(Engine.Scoring)
local Tags = require(Engine.Tags)
local BossRounds = require(Engine.BossRounds)
local Patrons = require(Engine.Patrons)
local Recipes = require(Engine.Recipes)
local HowToPlayText = require(Engine.HowToPlayText)
local TableKeyMap = require(Engine.TableKeyMap)
local GuideLayout = require(Engine.GuideLayout)

local M = {}

-- The card every before and after picture is drawn on.
M.SAMPLE = { rank = 7, suit = "Hearts" }

local function n(v)
	if v == math.floor(v) then return string.format("%d", v) end
	return string.format("%g", v)
end

-- One short line per id (6 to 12 words), numbers read from the Card tables.
M.Lines = {
	garnish = {
		sweet = function(d) return "Adds +" .. n(d.chips) .. " Chips each time this card scores." end,
		zesty = function(d) return "Adds +" .. n(d.mult) .. " Mult each time this card scores." end,
		houseBlend = function() return "Counts as every suit at once." end,
		brittle = function(d) return "x" .. n(d.xmult) .. " Mult when scored. 1 in " .. n(d.breakOneInN) .. " chance it shatters." end,
		iron = function(d) return "x" .. n(d.heldXMult) .. " Mult while held in your hand, not played." end,
		houseToken = function(d) return "+" .. n(d.chips) .. " Chips when scored. Keeps its own rank and suit." end,
		golden = function(d) return "Earns " .. n(d.heldEndOfRoundTips) .. " Tips if held in hand at round end." end,
		lucky = function(d) return "1 in " .. n(d.luckyMultOneInN) .. " for +" .. n(d.luckyMult) .. " Mult, 1 in " .. n(d.luckyTipsOneInN) .. " for " .. n(d.luckyTips) .. " Tips." end,
	},
	special = {
		silver = function(d) return "Adds +" .. n(d.chips) .. " Chips each time this card scores." end,
		gold = function(d) return "Adds +" .. n(d.mult) .. " Mult each time this card scores." end,
		rainbow = function(d) return "x" .. n(d.xmult) .. " Mult each time this card scores." end,
		reserved = function(d) return "Patron only: opens +" .. n(d.patronSlotDelta) .. " seat at your table." end,
	},
	stamp = {
		gold = function(d) return "Earns " .. n(d.scoreTips) .. " Tips each time this card scores." end,
		encore = function() return "Repeats this card's own finishes one extra time." end,
		blue = function() return "If held at round end, makes a Menu Recipe." end,
		purple = function() return "Discard it to create a random House Recipe." end,
	},
	mark = {
		gilded = function(d) return "Adds +" .. n(d.chips) .. " Chips each time this card scores." end,
		lucky = function(d) return "Adds +" .. n(d.mult) .. " Mult each time this card scores." end,
		lively = function(d) return "x" .. n(d.xmult) .. " Mult each time this card scores." end,
	},
}

-- One tip per id: tip = when to use it (under 10 words), with = the real partner ("kind:id", checked against the engine by
-- tests/GuideContentTests), bestWith = how to get the most out of it (built from the partner's real name, under 10 words).
M.Tips = {
	garnish = {
		sweet = { tip = "you play it in most hands", with = "stamp:encore" },
		zesty = { tip = "you play it with a high Chip hand", with = "special:rainbow" },
		houseBlend = { tip = "you chase a Flush or suit bonuses", with = "patron:suit_yourself" },
		brittle = { tip = "you can afford to lose the card", with = "stamp:encore" },
		iron = { tip = "you hold it in hand, not played", with = "patron:house_favorite" },
		houseToken = { tip = "you want Chips without a rank", with = "recipe:house_token_order" },
		golden = { tip = "you keep it in hand for tips", with = "patron:nest_egg" },
		lucky = { tip = "you play it every round", with = "stamp:encore" },
	},
	special = {
		silver = { tip = "you play many low cards", with = "garnish:houseToken" },
		gold = { tip = "your hand is already strong", with = "stamp:encore" },
		rainbow = { tip = "your Mult is already high", with = "garnish:zesty" },
		reserved = { tip = "all your seats are full", with = "patron:full_house_crowd" },
	},
	stamp = {
		gold = { tip = "you play it often", with = "patron:tab_regulars" },
		encore = { tip = "the card also has a Garnish", with = "garnish:sweet" },
		blue = { tip = "you hold it through the round", with = "recipe:level_pair" },
		purple = { tip = "you have cards you want to dump", with = "patron:discard_special" },
	},
	mark = {
		gilded = { tip = "you play the card every round", with = "patron:duke_goldleaf" },
		lucky = { tip = "you want steady extra Mult", with = "stamp:encore" },
		lively = { tip = "your Mult is already high", with = "garnish:zesty" },
	},
	hand = {
		["High Card"] = { tip = "nothing better is in your hand", with = "patron:the_regular" },
		["Pair"] = { tip = "you need a quick, cheap score", with = "patron:regulars_round" },
		["Two Pair"] = { tip = "you hold two matching sets", with = "patron:double_down" },
		["Three of a Kind"] = { tip = "three cards share a rank", with = "patron:threes_company" },
		["Straight"] = { tip = "you hold five ranks in a row", with = "patron:straight_shooter" },
		["Flush"] = { tip = "five cards share one suit", with = "patron:all_matching" },
		["Full House"] = { tip = "you hold three and two together", with = "patron:house_special" },
		["Four of a Kind"] = { tip = "four cards share a rank", with = "patron:all_hands_in" },
		["Straight Flush"] = { tip = "a run shares one suit", with = "patron:straight_shooter" },
	},
	recipe = {
		house = { tip = "a card you play often needs a boost", with = "garnish:sweet" },
		menu = { tip = "level the hand you play most", with = "patron:regulars_round" },
		secret = { tip = "you can risk it for a big swing", with = "garnish:lucky" },
	},
	counter = {
		patrons = { tip = "buy one early so it scores all night", with = "patron:the_regular" },
		packs = { tip = "you have room for a new card", with = "tag:sale_day" },
		reroll = { tip = "no offer fits your build", with = "patron:bargain_hunter" },
		next = { tip = "your build feels ready", with = "patron:nest_egg" },
	},
	tag = {
		tip_jar = { tip = "you are short on Tips", with = "patron:nest_egg" },
		on_the_house = { tip = "you have an empty seat", with = "special:reserved" },
		sale_day = { tip = "you plan to buy a Patron", with = "patron:house_favorite" },
	},
	tile = {
		select_cards = { tip = "five cards make the biggest hand", with = "hand:Flush" },
		play_hand = { tip = "your best hand beats the target", with = "hand:Full House" },
		discard = { tip = "your hand is one card from a combo", with = "stamp:purple" },
		target = { tip = "check the target before every play", with = "patron:the_regular" },
		shop = { tip = "after every round you clear", with = "counter:patrons" },
		endless = { tip = "you clear all eight Nights", with = "patron:nest_egg" },
	},
	patron = { patrons = { tip = "fill every seat before hard Nights", with = "special:reserved" } },
	boss = { boss = { tip = "read the rule before you play", with = "patron:boss_bane" } },
}

local function find(list, id)
	for _, d in ipairs(list) do if d.id == id then return d end end
	return nil
end

-- "kind:id" -> the real engine definition, or nil. Used to build the bestWith line and by the tests.
function M.partner(ref)
	local kind, id = tostring(ref):match("^(%w+):(.+)$")
	if kind == "garnish" then return Card.Garnishes[id], "Garnish" end
	if kind == "special" then return Card.Specials[id], "Special" end
	if kind == "stamp" then return Card.Stamps[id], "Stamp" end
	if kind == "mark" then return Card.Marks[id], "Mark" end
	if kind == "patron" then return Patrons.getById(id), "Patron" end
	if kind == "tag" then return Tags.getById(id), "Tag" end
	if kind == "hand" then return Scoring.HandBase[id] and { name = id }, "Hand" end
	if kind == "counter" then return ({ patrons = { name = "Patrons" } })[id], "Counter" end
	if kind == "recipe" then
		return find(Recipes.HouseRecipes, id) or find(Recipes.MenuRecipes, id) or find(Recipes.SecretRecipes, id), "Recipe"
	end
	return nil
end

-- Adds tip, bestWith and with (the partner ref) to an item, from M.Tips[group][key].
local function addTip(item, group, key)
	local t = M.Tips[group] and M.Tips[group][key]
	if not t then return item end
	local def = M.partner(t.with)
	item.tip = t.tip
	item.with = t.with
	item.bestWith = def and ("Best with " .. def.name) or nil
	return item
end

-- "Best when:" copy for the cards, built from the tips (kept for the old readers).
M.Copy = {}
for _, kind in ipairs({ "garnish", "special", "stamp", "mark" }) do
	M.Copy[kind] = {}
	for id, t in pairs(M.Tips[kind]) do M.Copy[kind][id] = "Best when: " .. t.tip end
end

local FALLBACK_BEST = "Best when: it scores in your hand"

local KIND_TABLE = { garnish = "Garnishes", special = "Specials", stamp = "Stamps", mark = "Marks" }

local function cardItems(kind)
	local defs = Card[KIND_TABLE[kind]]
	local ids, seen = {}, {}
	for _, id in ipairs(CardWords.KINDS[kind].order) do
		if defs[id] then ids[#ids + 1] = id; seen[id] = true end
	end
	local extra = {}
	for id in pairs(defs) do if not seen[id] then extra[#extra + 1] = id end end
	table.sort(extra)
	for _, id in ipairs(extra) do ids[#ids + 1] = id end
	local out = {}
	for _, id in ipairs(ids) do
		local def = defs[id]
		local lineFn = M.Lines[kind][id]
		out[#out + 1] = addTip({
			kind = kind, id = id, name = def.name,
			line = lineFn and lineFn(def) or def.description,
			best = M.Copy[kind][id] or FALLBACK_BEST,
			before = { rank = M.SAMPLE.rank, suit = M.SAMPLE.suit },
			after = { rank = M.SAMPLE.rank, suit = M.SAMPLE.suit, [kind] = id },
			art = kind == "mark" and { "mark_badges", id } or nil,
			patronOnly = (kind == "special" and id == "reserved") or nil,
		}, kind, id)
	end
	return out
end

local function handItems()
	local out = {}
	local order = HandEvaluator.HandOrder
	for i = #order, 1, -1 do -- strongest first
		local name = order[i]
		local base = Scoring.HandBase[name]
		local spec = HandEvaluator.Examples and HandEvaluator.Examples[name]
		if base and spec then
			local cards = {}
			for _, c in ipairs(spec) do cards[#cards + 1] = { rank = c[1], suit = c[2] } end
			out[#out + 1] = addTip({ name = name, cards = cards, score = string.format("%d Chips x %d Mult", math.floor(base.chips), math.floor(base.mult)) }, "hand", name)
		end
	end
	return out
end


-- Basics: the six rule tiles with a tip each.
local function tileItems()
	local out = {}
	for _, t in ipairs(HowToPlayText.Tiles) do
		out[#out + 1] = addTip({ key = t.key, icon = t.icon, title = t.title, text = t.text }, "tile", t.key)
	end
	return out
end

-- Your First Night: six pictures in order. icon = the picture key, caption = five words. No numbers, so nothing can drift.
M.FirstNightSteps = {
	{ key = "deal", icon = "step_deal", emoji = "🃏", title = "Deal", caption = "A fresh hand is dealt." },
	{ key = "pick", icon = "step_pick", emoji = "👆", title = "Pick Cards", caption = "Tap up to five cards." },
	{ key = "play", icon = "step_play", emoji = "▶️", title = "Play Hand", caption = "Press Play Hand to score." },
	{ key = "score", icon = "step_score", emoji = "✨", title = "Score", caption = "Chips times Mult is points." },
	{ key = "shop", icon = "step_shop", emoji = "🪙", title = "Shop", caption = "Spend Tips at The Counter." },
	{ key = "next", icon = "step_next", emoji = "🌙", title = "Next Night", caption = "Clear the target, keep going." },
}

local function firstNightItems()
	local out = {}
	for i, st in ipairs(M.FirstNightSteps) do
		out[#out + 1] = { key = st.key, step = i, iconKey = st.icon, icon = st.emoji, title = st.title, text = st.caption }
	end
	return out
end

-- Scoring Math: a Pair of 7s worked through the real scoring function. Every number below is returned by
-- Scoring.calculate, never typed.
M.MATH_CARDS = { { 7, "Hearts" }, { 7, "Clubs" }, { 13, "Spades" }, { 6, "Diamonds" }, { 3, "Hearts" } }

function M.mathExample(garnishOnFirst)
	local cards = {}
	for i, c in ipairs(M.MATH_CARDS) do cards[i] = Card.new(c[1], c[2]) end
	if garnishOnFirst then cards[1].garnish = garnishOnFirst end
	local hand = HandEvaluator.evaluate(cards)
	local score, chips, mult = Scoring.calculate(hand, {}, { rng = Scoring.noLuck })
	local base = Scoring.HandBase[hand.name]
	return { hand = hand.name, baseChips = base.chips, baseMult = base.mult, chips = chips, mult = mult, score = score,
		cardChips = chips - base.chips, cards = hand.scoringCards }
end

local function mathItems()
	local plain, zesty = M.mathExample(nil), M.mathExample("zesty")
	local function pic(list) local out = {} for i, c in ipairs(list) do out[i] = { rank = c.rank, suit = c.suit, garnish = c.garnish } end return out end
	return {
		{ key = "base", icon = "🃏", name = plain.hand .. " starts here", math = plain, cards = pic(plain.cards),
			line = n(plain.baseChips) .. " Chips x " .. n(plain.baseMult) .. " Mult.",
			tip = "learn each hand's start", bestWith = "Best with Hand Rankings" },
		{ key = "cards", icon = "➕", name = "Scoring cards add Chips", math = plain, cards = pic(plain.cards),
			line = "Your cards add " .. n(plain.cardChips) .. ". Now " .. n(plain.chips) .. " Chips.",
			tip = "play high cards for more Chips", bestWith = "Best with Sweet Garnish" },
		{ key = "total", icon = "✖️", name = "Chips x Mult", math = plain, cards = pic(plain.cards),
			line = n(plain.chips) .. " x " .. n(plain.mult) .. " = " .. n(plain.score) .. " points.",
			tip = "Mult is the bigger lever", bestWith = "Best with Zesty Garnish" },
		{ key = "boost", icon = "🌶️", name = "Add a Zesty Garnish", math = zesty, cards = pic(zesty.cards),
			line = n(zesty.chips) .. " x " .. n(zesty.mult) .. " = " .. n(zesty.score) .. " points.",
			tip = "add Mult before Chips", bestWith = "Best with Rainbow Special" },
	}
end

local function firstOf(list, pred)
	for _, d in ipairs(list) do if not pred or pred(d) then return d end end
	return nil
end

local function recipeItems()
	local function firstId(list) local d = list and list[1]; return d and d.id end
	return {
		addTip({ key = "house", art = { "recipes", firstId(Recipes.HouseRecipes) }, icon = "🍳", name = "House Recipes",
			line = "Change cards in your hand: add a Garnish or Stamp." }, "recipe", "house"),
		addTip({ key = "menu", art = { "recipes", firstId(Recipes.MenuRecipes) }, icon = "📜", name = "Menu Recipes",
			line = "Level up one poker hand for good." }, "recipe", "menu"),
		addTip({ key = "secret", art = { "recipes", firstId(Recipes.SecretRecipes) }, icon = "🗝️", name = "Secret Recipes",
			line = "Rare and risky, with bigger rewards." }, "recipe", "secret"),
	}
end

local function counterItems()
	local patron = firstOf(Patrons.Definitions)
	return {
		addTip({ key = "patrons", art = { "patrons", patron and patron.id }, icon = patron and patron.icon or "☕", name = "Patrons",
			line = "Buy a Patron to score every hand." }, "counter", "patrons"),
		addTip({ key = "packs", art = { "tutorial_icons", "shop" }, icon = "🎁", name = "Packs",
			line = "Open a Pack and pick a card or a Recipe." }, "counter", "packs"),
		addTip({ key = "reroll", art = { "guide_icons", "counter_reroll" }, icon = "🔄", name = "Reroll", line = "Pay Tips for a new row of offers." }, "counter", "reroll"),
		addTip({ key = "next", art = { "guide_icons", "counter_next" }, icon = "▶️", name = "Next Round", line = "Done shopping? Go to the next round." }, "counter", "next"),
	}
end

local function patronData()
	local p = firstOf(Patrons.Definitions)
	return { addTip({
		patron = p and { id = p.id, name = p.name, icon = p.icon },
		seats = 5,
		explain = {
			{ key = "Chips", color = { 70, 130, 220 }, text = "Chips are your base points." },
			{ key = "Mult", color = { 205, 70, 60 }, text = "Mult multiplies Chips. Chips x Mult is your score." },
			{ key = "Tips", color = { 220, 170, 60 }, text = "Tips are coins. Spend them at The Counter." },
		},
	}, "patron", "patrons") }
end

local function bossData()
	local b = firstOf(BossRounds.Definitions)
	return { addTip({
		boss = b and { id = b.id, name = b.name, rule = b.description },
		line = "One rule changes the round. Beat it for Tips.",
	}, "boss", "boss") }
end

local function tagData()
	local rows = {}
	for _, t in ipairs(Tags.Definitions) do rows[#rows + 1] = addTip({ id = t.id, name = t.name, icon = t.icon, short = t.short or t.description, art = { "guide_icons", "tag_" .. t.id } }, "tag", t.id) end
	local first = Tags.Definitions[1]
	return { addTip({
		caption = "Skip a round to take its Tag instead.",
		skipLabel = "Skip",
		tagIcon = first and first.icon or "💰",
		tagArt = { "guide_icons", first and ("tag_" .. first.id) or "tag_tip_jar" },
		skipArt = { "guide_icons", "skip_plate" },
		tags = rows,
	}, "tag", "tip_jar") }
end

local function keyRows()
	local kb, gp = TableKeyMap.guideRows("keyboard"), TableKeyMap.guideRows("gamepad")
	local out = {}
	for i = 1, math.max(#kb, #gp) do out[i] = { keyboard = kb[i], gamepad = gp[i] } end
	return out
end

M.Topics = {
	{ id = "basics", label = "Basics", title = "The Basics", kind = "tiles", items = tileItems },
	{ id = "firstnight", label = "Your First Night", title = "Your First Night", kind = "tiles", steps = M.FirstNightSteps, items = firstNightItems },
	{ id = "hands", label = "Hand Rankings", title = "Hand Rankings", kind = "hands", items = handItems },
	{ id = "scoringmath", label = "Scoring Math", title = "Scoring Math", kind = "list", items = mathItems },
	{ id = "garnishes", label = "Garnishes", title = "Garnishes", kind = "pairs", items = function() return cardItems("garnish") end },
	{ id = "specials", label = "Specials", title = "Specials", kind = "pairs", items = function() return cardItems("special") end },
	{ id = "stamps", label = "Stamps", title = "Stamps", kind = "pairs", items = function() return cardItems("stamp") end },
	{ id = "marks", label = "Marks", title = "Marks", kind = "pairs", items = function() return cardItems("mark") end },
	{ id = "patrons", label = "Patrons", title = "Patrons", kind = "patrons", items = patronData },
	{ id = "recipes", label = "Recipes", title = "Recipes", kind = "list", items = recipeItems },
	{ id = "counter", label = "The Counter", title = "The Counter", kind = "list", items = counterItems },
	{ id = "boss", label = "Boss Rounds", title = "Boss Rounds", kind = "boss", items = bossData },
	{ id = "tags", label = "Tags and Skipping", title = "Tags and Skipping", kind = "tags", items = tagData },
	{ id = "controls", label = "Controls", title = "Controls", kind = "keys", items = keyRows },
}

function M.topicIndex(id)
	for i, t in ipairs(M.Topics) do if t.id == id then return i end end
	return nil
end

function M.pages(vw, vh)
	local L = GuideLayout.layout(vw, vh)
	local pages, first = {}, {}
	for _, topic in ipairs(M.Topics) do
		local items = topic.items()
		local plan = GuideLayout.plan(topic.kind, L, items)
		local per = plan and plan.perPage or 1
		local count = math.max(1, math.ceil(#items / per))
		first[topic.id] = #pages + 1
		for p = 1, count do
			local chunk = {}
			for i = (p - 1) * per + 1, math.min(#items, p * per) do chunk[#chunk + 1] = items[i] end
			pages[#pages + 1] = { topic = topic.id, title = topic.title, kind = topic.kind, items = chunk, plan = plan, n = p, of = count }
		end
	end
	return { pages = pages, firstPage = first, layout = L }
end

return M
