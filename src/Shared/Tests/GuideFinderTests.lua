-- "Lost? Tap what confuses you" finder: every card jumps to a real How to Play topic (and page and item), labels are short and
-- plain, and the card grid from Engine/GuideFinder.layout (the function Client/GuideFinder draws) never overlaps at the four sizes.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }

table.insert(tests, { name = "GuideFinder: about 12 cards, each jumps to an existing topic, page and item", fn = function()
	local GF, GT = require(ENGINE.GuideFinder), require(ENGINE.GuideTopics)
	expectTrue(#GF.Cards >= 10 and #GF.Cards <= 14, "about 12 cards, got " .. #GF.Cards)
	local seen = {}
	for _, c in ipairs(GF.Cards) do
		expectTrue(not seen[c.id], "duplicate card id " .. c.id)
		seen[c.id] = true
		expectTrue(GT.topicIndex(c.topic), c.id .. " jumps to missing topic " .. tostring(c.topic))
		expectTrue(type(c.icon) == "table" and c.icon[1] and c.icon[2] and c.emoji, c.id .. " needs an icon key and emoji")
		expectTrue(c.page >= 1, c.id .. " page")
		local topic = GT.Topics[GT.topicIndex(c.topic)]
		if c.item then
			local found = false
			for _, it in ipairs(topic.items()) do
				if it.id == c.item or it.key == c.item then found = true end
			end
			expectTrue(found, c.id .. " item " .. tostring(c.item) .. " is not in topic " .. c.topic)
		end
		for _, s in ipairs(SIZES) do
			local P = GT.pages(s[1], s[2])
			local pages = 0
			for _, p in ipairs(P.pages) do if p.topic == c.topic then pages = pages + 1 end end
			expectTrue(c.page <= pages, c.id .. " page " .. c.page .. " does not exist at " .. s[1] .. "x" .. s[2])
		end
		local words = 0
		for _ in c.label:gmatch("%S+") do words = words + 1 end
		expectTrue(words <= 6, c.id .. " label is " .. words .. " words")
		expectTrue(not c.label:find("\226\128\148"), "no em dashes")
		expectTrue(not c.label:lower():find("balatro"), "never the word Balatro")
	end
end })

table.insert(tests, { name = "GuideFinder: layout has no overlaps, stays inside the width, 44 px cards and 15 px text at four sizes", fn = function()
	local GF, GL = require(ENGINE.GuideFinder), require(ENGINE.GuideLayout)
	expectTrue(GF.TEXT_SIZE >= 15 and GF.TITLE_SIZE >= 15, "text is 15 px or more")
	for _, s in ipairs(SIZES) do
		local body = GL.finderArea(GL.layout(s[1], s[2])) -- the area the live finder fills
		local L = GF.layout(body.w, body.h)
		local tag = s[1] .. "x" .. s[2]
		expectTrue(#L.cells == #GF.Cards, tag .. " one rect per card")
		expectTrue(L.cellW >= GF.MIN_TAP and L.cellH >= GF.MIN_TAP, tag .. " cards are 44 px or more")
		expectTrue(L.title.y + L.title.h <= L.cells[1].y, tag .. " title sits above the cards")
		for i, a in ipairs(L.cells) do
			expectTrue(a.x >= 0 and a.x + a.w <= body.w, tag .. " card " .. i .. " leaves the width")
			expectTrue(a.y + a.h <= L.contentH, tag .. " card " .. i .. " leaves the canvas")
			expectTrue(a.icon.x >= a.x and a.icon.x + a.icon.w <= a.x + a.w and a.icon.y >= a.y and a.icon.y + a.icon.h <= a.y + a.h, tag .. " icon " .. i .. " outside card")
			expectTrue(a.text.x >= a.x and a.text.x + a.text.w <= a.x + a.w and a.text.y + a.text.h <= a.y + a.h, tag .. " text " .. i .. " outside card")
			expectTrue(a.icon.x + a.icon.w <= a.text.x or a.text.x + a.text.w <= a.icon.x or a.icon.y + a.icon.h <= a.text.y or a.text.y + a.text.h <= a.icon.y, tag .. " text " .. i .. " is on the icon")
			for j = i + 1, #L.cells do
				local b = L.cells[j]
				local apart = a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
				expectTrue(apart, tag .. " cards " .. i .. " and " .. j .. " overlap")
			end
		end
		expectTrue(L.scrolls == (L.contentH > body.h), tag .. " scroll flag matches the canvas height")
	end
end })

return tests
