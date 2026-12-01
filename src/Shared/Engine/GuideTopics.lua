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

-- "Best when:" tips, one per id.
M.Copy = {
	garnish = {
		sweet = "Best when: it is one of your five played cards",
		zesty = "Best when: you play it with a high Chip hand",
		houseBlend = "Best when: you chase a Flush or suit bonuses",
		brittle = "Best when: you can afford to lose the card",
		iron = "Best when: you hold it in hand, not played",
		houseToken = "Best when: you want Chips without a rank",
		golden = "Best when: you keep it in hand for tips",
		lucky = "Best when: you play it every round",
	},
	special = {
		silver = "Best when: you play many low cards",
		gold = "Best when: your hand is already strong",
		rainbow = "Best when: your Mult is already high",
		reserved = "Best when: all your seats are full",
	},
	stamp = {
		gold = "Best when: you play it often",
		encore = "Best when: the card also has a Garnish",
		blue = "Best when: you hold it through the round",
		purple = "Best when: you have cards you want to dump",
	},
	mark = {
		gilded = "Best when: you play the card every round",
		lucky = "Best when: you want steady extra Mult",
		lively = "Best when: your Mult is already high",
	},
}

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
		out[#out + 1] = {
			kind = kind, id = id, name = def.name,
			line = lineFn and lineFn(def) or def.description,
			best = M.Copy[kind][id] or FALLBACK_BEST,
			before = { rank = M.SAMPLE.rank, suit = M.SAMPLE.suit },
			after = { rank = M.SAMPLE.rank, suit = M.SAMPLE.suit, [kind] = id },
			art = kind == "mark" and { "mark_badges", id } or nil,
			patronOnly = (kind == "special" and id == "reserved") or nil,
		}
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
			out[#out + 1] = { name = name, cards = cards, score = string.format("%d Chips x %d Mult", math.floor(base.chips), math.floor(base.mult)) }
		end
	end
	return out
end

local function firstOf(list, pred)
	for _, d in ipairs(list) do if not pred or pred(d) then return d end end
	return nil
end

local function recipeItems()
	local function firstId(list) local d = list and list[1]; return d and d.id end
	return {
		{ key = "house", art = { "recipes", firstId(Recipes.HouseRecipes) }, icon = "🍳", name = "House Recipes",
			line = "Change cards in your hand: add a Garnish or Stamp." },
		{ key = "menu", art = { "recipes", firstId(Recipes.MenuRecipes) }, icon = "📜", name = "Menu Recipes",
			line = "Level up one poker hand for good." },
		{ key = "secret", art = { "recipes", firstId(Recipes.SecretRecipes) }, icon = "🗝️", name = "Secret Recipes",
			line = "Rare and risky, with bigger rewards." },
	}
end

local function counterItems()
	local patron = firstOf(Patrons.Definitions)
	return {
		{ key = "patrons", art = { "patrons", patron and patron.id }, icon = patron and patron.icon or "☕", name = "Patrons",
			line = "Buy a Patron to score every hand." },
		{ key = "packs", art = { "tutorial_icons", "shop" }, icon = "🎁", name = "Packs",
			line = "Open a Pack and pick a card or a Recipe." },
		{ key = "reroll", art = { "guide_icons", "counter_reroll" }, icon = "🔄", name = "Reroll", line = "Pay Tips for a new row of offers." },
		{ key = "next", art = { "guide_icons", "counter_next" }, icon = "▶️", name = "Next Round", line = "Done shopping? Go to the next round." },
	}
end

local function patronData()
	local p = firstOf(Patrons.Definitions)
	return { {
		patron = p and { id = p.id, name = p.name, icon = p.icon },
		seats = 5,
		explain = {
			{ key = "Chips", color = { 70, 130, 220 }, text = "Chips are your base points." },
			{ key = "Mult", color = { 205, 70, 60 }, text = "Mult multiplies Chips. Chips x Mult is your score." },
			{ key = "Tips", color = { 220, 170, 60 }, text = "Tips are coins. Spend them at The Counter." },
		},
	} }
end

local function bossData()
	local b = firstOf(BossRounds.Definitions)
	return { {
		boss = b and { id = b.id, name = b.name, rule = b.description },
		line = "One rule changes the round. Beat it for Tips.",
	} }
end

local function tagData()
	local rows = {}
	for _, t in ipairs(Tags.Definitions) do rows[#rows + 1] = { id = t.id, name = t.name, icon = t.icon, short = t.short or t.description, art = { "guide_icons", "tag_" .. t.id } } end
	local first = Tags.Definitions[1]
	return { {
		caption = "Skip a round to take its Tag instead.",
		skipLabel = "Skip",
		tagIcon = first and first.icon or "💰",
		tagArt = { "guide_icons", first and ("tag_" .. first.id) or "tag_tip_jar" },
		skipArt = { "guide_icons", "skip_plate" },
		tags = rows,
	} }
end

local function keyRows()
	local kb, gp = TableKeyMap.guideRows("keyboard"), TableKeyMap.guideRows("gamepad")
	local out = {}
	for i = 1, math.max(#kb, #gp) do out[i] = { keyboard = kb[i], gamepad = gp[i] } end
	return out
end

M.Topics = {
	{ id = "basics", label = "Basics", title = "The Basics", kind = "tiles", items = function() return HowToPlayText.Tiles end },
	{ id = "hands", label = "Hand Rankings", title = "Hand Rankings", kind = "hands", items = handItems },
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
