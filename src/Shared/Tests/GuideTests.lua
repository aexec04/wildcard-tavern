-- How to Play guide: every topic's pages come from Engine/GuideTopics.pages (the same function Client/HowToPlay draws), the
-- geometry from Engine/GuideLayout. At 1920x1080, 1280x720, 844x390 and 390x844: no picture or text block leaves its cell or the
-- body, no cell overlaps another, text is 15 px or more, every topic is 1 to 3 pages, the index fits, buttons are 44 px or more.
-- Every Garnish, Special and Stamp in the Card tables has a page entry with a 6 to 12 word line and a "Best when:" tip.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }

local function words(s)
	local c = 0
	for _ in tostring(s):gmatch("%S+") do c = c + 1 end
	return c
end

table.insert(tests, { name = "Guide: every Garnish, Special and Stamp in the Card tables has a page entry with a 6 to 12 word line and a Best when tip", fn = function()
	local Card, GT = require(ENGINE.Card), require(ENGINE.GuideTopics)
	local want = { garnishes = Card.Garnishes, specials = Card.Specials, stamps = Card.Stamps }
	local kindOf = { garnishes = "garnish", specials = "special", stamps = "stamp" }
	for topicId, defs in pairs(want) do
		local topic = GT.Topics[GT.topicIndex(topicId)]
		expectTrue(topic, "topic " .. topicId)
		local items, seen = topic.items(), {}
		for _, it in ipairs(items) do
			seen[it.id] = it
			expectTrue(defs[it.id], topicId .. " lists " .. it.id .. " which is not in the Card tables")
		end
		for id in pairs(defs) do
			local it = seen[id]
			expectTrue(it, topicId .. " has no page entry for " .. id)
			expectTrue(GT.Lines[kindOf[topicId]][id], topicId .. " " .. id .. " has no authored line")
			expectTrue(GT.Copy[kindOf[topicId]][id], topicId .. " " .. id .. " has no Best when tip")
			local w = words(it.line)
			expectTrue(w >= 6 and w <= 12, topicId .. " " .. id .. " line is " .. w .. " words: " .. it.line)
			expectTrue(it.best:find("^Best when:") ~= nil, topicId .. " " .. id .. " tip must start with Best when:")
			expectTrue(not (it.line .. it.best):find("\226\128\148"), "no em dashes")
			expectTrue(not (it.line .. it.best):lower():find("balatro"), "never the word Balatro")
			expectTrue(it.before.rank == it.after.rank and it.before.suit == it.after.suit, "before and after are the same card")
			expectTrue(it.before[it.kind] == nil and it.after[it.kind] == id, "after carries the " .. it.kind .. " " .. id)
		end
	end
end })

table.insert(tests, { name = "Guide: garnish lines read their numbers from the Card tables (change a value, the line follows)", fn = function()
	local Card, GT = require(ENGINE.Card), require(ENGINE.GuideTopics)
	local function lineOf(topicId, id)
		for _, it in ipairs(GT.Topics[GT.topicIndex(topicId)].items()) do if it.id == id then return it.line end end
	end
	local old = Card.Garnishes.sweet.chips
	Card.Garnishes.sweet.chips = 77
	local ok, line = pcall(lineOf, "garnishes", "sweet")
	Card.Garnishes.sweet.chips = old
	expectTrue(ok and line:find("77", 1, true), "Sweet line follows its Chips: " .. tostring(line))
	-- every number a definition carries shows in its line
	local checks = {
		{ "garnishes", Card.Garnishes, { "chips", "mult", "xmult", "breakOneInN", "heldXMult", "heldEndOfRoundTips", "luckyMultOneInN", "luckyMult", "luckyTipsOneInN", "luckyTips" } },
		{ "specials", Card.Specials, { "chips", "mult", "xmult", "patronSlotDelta" } },
		{ "stamps", Card.Stamps, { "scoreTips" } },
	}
	for _, c in ipairs(checks) do
		for id, def in pairs(c[2]) do
			local line = lineOf(c[1], id)
			for _, f in ipairs(c[3]) do
				if def[f] then
					local s = (def[f] == math.floor(def[f])) and string.format("%d", def[f]) or string.format("%g", def[f])
					expectTrue(line:find(s, 1, true), c[1] .. " " .. id .. " line leaves out " .. f .. "=" .. s .. ": " .. line)
				end
			end
		end
	end
end })

table.insert(tests, { name = "Guide: topic index lists Basics, Your First Night, Hand Rankings, Scoring Math, Garnishes, Specials, Stamps, Marks, Patrons, Recipes, The Counter, Boss Rounds, Tags and Skipping, Controls in order", fn = function()
	local GT = require(ENGINE.GuideTopics)
	local want = { "Basics", "Your First Night", "Hand Rankings", "Scoring Math", "Garnishes", "Specials", "Stamps", "Marks", "Patrons", "Recipes", "The Counter", "Boss Rounds", "Tags and Skipping", "Controls" }
	expectTrue(#GT.Topics == #want, "topic count " .. #GT.Topics)
	for i, label in ipairs(want) do expectTrue(GT.Topics[i].label == label, "topic " .. i .. " is " .. tostring(GT.Topics[i].label)) end
	local seen = {}
	for _, t in ipairs(GT.Topics) do
		expectTrue(not seen[t.id], "duplicate id " .. t.id); seen[t.id] = true
		expectTrue(t.kind and t.title and t.items, t.id .. " is missing a field")
	end
end })

table.insert(tests, { name = "Guide: the Card Words wall of text is gone and the Controls rows are real mapped keys", fn = function()
	local KM = require(ENGINE.TableKeyMap)
	for _, device in ipairs({ "keyboard", "gamepad" }) do
		local rows = KM.guideRows(device)
		expectTrue(#rows >= 4, device .. " rows")
		for _, r in ipairs(rows) do
			expectTrue(#r.caps >= 1 and r.label, device .. " row shape")
			for _, key in ipairs(r.keys) do
				local act = KM.action(device, key, { tableActive = true }) or KM.action(device, key, { tableActive = true, popupOpen = true })
				expectTrue(act ~= nil, device .. " key " .. key .. " is not mapped")
			end
		end
	end
end })

local function inside(r, w, h) return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.5 and r.y + r.h <= h + 0.5 end
local function overlap(a, b)
	return a.x < b.x + b.w - 0.5 and b.x < a.x + a.w - 0.5 and a.y < b.y + b.h - 0.5 and b.y < a.y + a.h - 0.5
end

table.insert(tests, { name = "Guide layout: at four screen sizes the panel fits, the index is reachable, buttons are 44 px, every topic is 1 to 3 pages and cells never overflow", fn = function()
	local GT, GL = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout)
	expectTrue(GL.MIN_TEXT >= 15 and GL.NAME_SIZE >= 15 and GL.BTN >= 44, "constants")
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local tag = W .. "x" .. H
		local view = GT.pages(W, H)
		local L = view.layout
		expectTrue(L.panel.w <= W and L.panel.h <= H, tag .. " panel fits the screen")
		expectTrue(L.panel.w >= 300, tag .. " panel width " .. L.panel.w)
		expectTrue(L.body.w > 200 and L.body.h > 150, tag .. " body " .. L.body.w .. "x" .. L.body.h)
		expectTrue(inside(L.body, L.panel.w, L.panel.h) and inside(L.index, L.panel.w, L.panel.h), tag .. " body and index inside the panel")
		expectTrue(not overlap(L.body, L.index), tag .. " index and body overlap")
		expectTrue(L.nav.h >= GL.BTN + 4 and L.nav.y >= L.body.y + L.body.h, tag .. " nav sits under the body")
		if W >= 700 then expectTrue(L.index.vertical, tag .. " wide panels get the left list") else expectTrue(not L.index.vertical, tag .. " narrow panels get the top strip") end
		for _, t in ipairs(GT.Topics) do
			expectTrue(view.firstPage[t.id], tag .. " " .. t.id .. " has no first page")
		end
		local perTopic = {}
		for i, p in ipairs(view.pages) do
			perTopic[p.topic] = (perTopic[p.topic] or 0) + 1
			expectTrue(p.of <= 3, string.format("%s %s needs %d pages", tag, p.topic, p.of))
			local plan = p.plan
			expectTrue(plan and plan.valid, tag .. " " .. p.topic .. " plan is valid")
			expectTrue(#p.items >= 1, tag .. " " .. p.topic .. " page " .. p.n .. " is empty")
			if p.kind ~= "patrons" and p.kind ~= "boss" and p.kind ~= "tags" and p.kind ~= "keys" then
				expectTrue(#p.items <= plan.perPage, tag .. " " .. p.topic .. " page holds more than perPage")
				local rects = {}
				for k = 1, #p.items do
					local r = GL.cellRect(plan, k)
					expectTrue(inside(r, L.body.w, L.body.h), string.format("%s %s cell %d leaves the body (%d,%d %dx%d in %dx%d)", tag, p.topic, k, r.x, r.y, r.w, r.h, L.body.w, L.body.h))
					for _, o in ipairs(rects) do expectTrue(not overlap(r, o), tag .. " " .. p.topic .. " cells overlap") end
					rects[#rects + 1] = r
				end
			end
			if p.kind == "pairs" then
				local m = plan.m
				for _, it in ipairs(p.items) do
					local h = GL.textH(it.name, GL.NAME_SIZE, m.textW) + GL.textH(it.line, GL.MIN_TEXT, m.textW) + GL.textH(it.best, GL.MIN_TEXT, m.textW) + 8
					expectTrue(h <= plan.cellH, string.format("%s %s %s text %d is taller than the cell %d", tag, p.topic, it.id, h, plan.cellH))
					expectTrue(m.cardH + 12 <= plan.cellH, tag .. " pictures fit the cell")
					expectTrue(m.pictW + m.textW + GL.PAD <= plan.cellW + 0.5, tag .. " picture block and text fit the cell width")
					expectTrue(m.cardW >= 36, tag .. " cards stay readable (" .. m.cardW .. " px wide)")
				end
			elseif p.kind == "hands" then
				local m = plan.m
				for _, it in ipairs(p.items) do
					expectTrue(#it.cards <= 5 and m.cardsW + 2 * GL.PAD + m.textW <= plan.cellW + 0.5, tag .. " hand cards and text fit")
					local h = GL.textH(it.name, GL.NAME_SIZE, m.textW) + GL.textH(it.score, GL.MIN_TEXT, m.textW)
					expectTrue(h + 8 <= plan.cellH, tag .. " " .. it.name .. " text fits its row")
				end
			elseif p.kind == "tiles" then
				local m = plan.m
				for _, it in ipairs(p.items) do
					local h = GL.textH(it.title, GL.NAME_SIZE, m.textW) + GL.textH(it.text, GL.MIN_TEXT, m.textW)
					expectTrue(12 + m.icon + h <= plan.cellH, tag .. " tile text fits")
				end
			elseif p.kind == "list" then
				local m = plan.m
				for _, it in ipairs(p.items) do
					local h = GL.textH(it.name, GL.NAME_SIZE, m.textW) + GL.textH(it.line, GL.MIN_TEXT, m.textW)
					expectTrue(h + 8 <= plan.cellH and m.pic + 12 <= plan.cellH, tag .. " " .. it.name .. " row fits")
				end
			elseif p.kind == "keys" then
				expectTrue(plan.m.capH >= 30 and plan.m.rowH >= 44, tag .. " key rows")
				for _, it in ipairs(p.items) do
					for _, dev in ipairs({ "keyboard", "gamepad" }) do
						local row = it[dev]
						if row then
							local kr = GL.keyRow(row, plan.m.colW, plan.m.capH)
							expectTrue(#kr.caps >= 1 and kr.labelW >= 60, string.format("%s %s %s label width %d", tag, dev, row.label, kr.labelW))
							expectTrue(GL.textH(row.label, GL.MIN_TEXT, kr.labelW) <= plan.m.rowH, tag .. " " .. row.label .. " label fits its row")
						end
					end
				end
				expectTrue(plan.m.head + GL.GAP + #p.items * plan.m.rowH <= L.body.h + 0.5, tag .. " controls rows fit the body")
			end
		end
		for _, t in ipairs(GT.Topics) do expectTrue((perTopic[t.id] or 0) >= 1, tag .. " " .. t.id .. " has no page") end
	end
end })

table.insert(tests, { name = "Guide layout: the picture pages (Patrons, Boss Rounds, Tags) keep every block inside the body at four screen sizes", fn = function()
	local GT, GL = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout)
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local tag = W .. "x" .. H
		local L = GL.layout(W, H)
		local bw, bh = L.body.w, L.body.h
		local pat = GT.Topics[GT.topicIndex("patrons")].items()[1]
		local sc = GL.scene("patrons", L, pat)
		for i, seat in ipairs(sc.seats) do
			expectTrue(inside(seat, bw, bh), tag .. " seat " .. i .. " inside")
			if i > 1 then expectTrue(not overlap(seat, sc.seats[i - 1]), tag .. " seats overlap") end
		end
		expectTrue(sc.seatW >= 44 and sc.seatH >= 56, tag .. " seats big enough " .. sc.seatW .. "x" .. sc.seatH)
		for i, row in ipairs(sc.rows) do
			expectTrue(row.y >= sc.seatH and row.y + row.h <= bh + 0.5, tag .. " explain row " .. i .. " inside")
			expectTrue(row.pill.h >= 30, tag .. " pill height")
			local need = GL.textH(pat.explain[i].text, GL.MIN_TEXT, row.text.w)
			expectTrue(need <= row.h, string.format("%s explain %d needs %d of %d", tag, i, need, row.h))
		end
		local bossItem = GT.Topics[GT.topicIndex("boss")].items()[1]
		local bs = GL.scene("boss", L, bossItem)
		expectTrue(inside(bs.portrait, bw, bh) and inside(bs.text, bw, bh), tag .. " boss blocks inside")
		expectTrue(not overlap(bs.portrait, bs.text), tag .. " boss portrait and text overlap")
		expectTrue(bs.portrait.w >= 100, tag .. " boss portrait size " .. bs.portrait.w)
		local need = GL.textH(bossItem.boss.name, 20, bs.text.w) + GL.textH(bossItem.boss.rule, GL.MIN_TEXT, bs.text.w) + GL.textH(bossItem.line, GL.MIN_TEXT, bs.text.w) + 24
		expectTrue(need <= bs.text.h, string.format("%s boss text needs %d of %d", tag, need, bs.text.h))
		local tg = GT.Topics[GT.topicIndex("tags")].items()[1]
		local ts = GL.scene("tags", L, tg)
		expectTrue(inside(ts.skip, bw, bh) and inside(ts.arrow, bw, bh) and inside(ts.plate, bw, bh), tag .. " skip, arrow, tag inside")
		expectTrue(ts.skip.h >= 44, tag .. " skip button 44 px")
		expectTrue(not overlap(ts.skip, ts.arrow) and not overlap(ts.arrow, ts.plate), tag .. " skip row overlaps")
		expectTrue(ts.bottom <= bh + 0.5, string.format("%s tags page needs %d of %d", tag, ts.bottom, bh))
	end
end })

table.insert(tests, { name = "Guide: topic pages are reached in order, firstPage jumps to the topic, and Next and Back walk every page", fn = function()
	local GT = require(ENGINE.GuideTopics)
	for _, s in ipairs(SIZES) do
		local view = GT.pages(s[1], s[2])
		local last = 0
		for _, t in ipairs(GT.Topics) do
			local f = view.firstPage[t.id]
			expectTrue(f > last, "topics come in order")
			expectTrue(view.pages[f].topic == t.id and view.pages[f].n == 1, "first page of " .. t.id)
			last = f
		end
		expectTrue(view.pages[#view.pages].topic == "controls", "Controls is the last topic, where Replay tutorial and Got it live")
	end
end })

table.insert(tests, { name = "Guide: every Mark in Card.Marks has a Marks page entry (line, tip, before and after card with the mark), numbers read from the table", fn = function()
	local Card, GT = require(ENGINE.Card), require(ENGINE.GuideTopics)
	local topic = GT.Topics[GT.topicIndex("marks")]
	expectTrue(topic and topic.kind == "pairs", "a Marks topic drawn as before and after pairs")
	local seen = {}
	for _, it in ipairs(topic.items()) do
		seen[it.id] = true
		local def = Card.Marks[it.id]
		expectTrue(def, "marks lists " .. it.id .. " which is not in Card.Marks")
		local w = words(it.line)
		expectTrue(w >= 6 and w <= 12, it.id .. " line is " .. w .. " words")
		expectTrue(it.best:find("^Best when:") ~= nil, it.id .. " tip")
		expectTrue(it.before.mark == nil and it.after.mark == it.id, it.id .. " after card carries the mark")
		for _, f in ipairs({ "chips", "mult", "xmult" }) do
			if def[f] then
				local sv = (def[f] == math.floor(def[f])) and string.format("%d", def[f]) or string.format("%g", def[f])
				expectTrue(it.line:find(sv, 1, true), it.id .. " line leaves out " .. f .. "=" .. sv .. ": " .. it.line)
			end
		end
		expectTrue(not (it.line .. it.best):find("\226\128\148"), "no em dashes")
	end
	for id in pairs(Card.Marks) do expectTrue(seen[id], "no page entry for mark " .. id) end
end })

table.insert(tests, { name = "Guide art: guide pictures are named in the topics, the art map is registered, and none is in the startup preload plan", fn = function()
	local GT, CA = require(ENGINE.GuideTopics), require(ENGINE.ContentArt)
	local Tags = require(ENGINE.Tags)
	expectTrue(type(CA.guide_icons) == "table", "guide_icons is a ContentArt category")
	local want = { skip_plate = true, counter_reroll = true, counter_next = true }
	for _, t in ipairs(Tags.Definitions) do want["tag_" .. t.id] = true end
	local named = {}
	local function note(art) if art then expectTrue(art[1] == "guide_icons" or art[1] == "mark_badges" or art[1] == "recipes" or art[1] == "patrons" or art[1] == "tutorial_icons", "art tab " .. tostring(art[1])); if art[1] == "guide_icons" then named[art[2]] = true end end end
	for _, topic in ipairs(GT.Topics) do
		for _, it in ipairs(topic.items()) do
			note(it.art); note(it.skipArt); note(it.tagArt)
			for _, row in ipairs(it.tags or {}) do note(row.art) end
		end
	end
	for key in pairs(want) do expectTrue(named[key], "guide names art " .. key) end
	for key in pairs(CA.guide_icons) do expectTrue(want[key], "art key " .. key .. " is used by the guide") end
	for _, k in ipairs(CA.planKeys()) do expectTrue(k[1] ~= "guide_icons", "guide art must not load at startup (found in phase " .. k[3] .. ")") end
end })

return tests
