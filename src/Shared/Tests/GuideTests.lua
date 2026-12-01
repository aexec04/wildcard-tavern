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

local function abs(r, dx, dy) return { x = r.x + (dx or 0), y = r.y + (dy or 0), w = r.w, h = r.h } end

-- Every rect the live guide draws on the panel (Client/HowToPlay uses these same functions), in panel coordinates.
local function panelRects(GT, GL, W, H, p)
	local view = GT.pages(W, H)
	local L = view.layout
	local page = p or view.pages[1]
	local head = GL.headRects(L, page.title, page.of)
	local labels = {}
	for i, t in ipairs(GT.Topics) do labels[i] = t.label end
	local tiles = GL.indexTiles(L, labels)
	local nav = GL.navRects(L)
	local r = { title = head.title, indicator = head.indicator, dots = head.dots, body = L.body, index = L.index,
		back = nav.back, next = nav.next, replay = nav.replay, banner = L.banner, ribbon = head.ribbon, finder = L.finder }
	return view, L, head, tiles, r
end

table.insert(tests, { name = "Guide noticeboard: at four sizes the banner, ribbon, dots, plaques, finder slot and nav buttons never overlap, taps are 44 px and text is 15 px", fn = function()
	local GT, GL, TF = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout), require(ENGINE.TextFit)
	expectTrue(GL.MIN_TEXT >= 14 and GL.NAME_SIZE >= 14, "text sizes are at least 14")
	for _, finderOn in ipairs({ false, true }) do
		GL.FINDER_SLOT = finderOn
		local ok, err = pcall(function()
			for _, s in ipairs(SIZES) do
				local W, H = s[1], s[2]
				local tag = W .. "x" .. H .. (finderOn and " finder" or "")
				local view0 = GT.pages(W, H)
				for _, pg in ipairs({ view0.pages[1], view0.pages[view0.firstPage.garnishes], view0.pages[#view0.pages] }) do
					local view, L, head, tiles, r = panelRects(GT, GL, W, H, pg)
					local pw, ph = L.panel.w, L.panel.h
					expectTrue((L.banner ~= nil) == (H >= 560), tag .. " banner only when there is room")
					expectTrue((L.finder ~= nil) == finderOn, tag .. " finder slot follows FINDER_SLOT")
					local names, list = {}, {}
					for k, v in pairs(r) do names[#names + 1] = k; list[#list + 1] = v end
					for i, a in ipairs(list) do
						expectTrue(inside(a, pw, ph), tag .. " " .. names[i] .. " inside the panel")
						for j = i + 1, #list do
							local b = list[j]
							local nested = (names[i] == "ribbon" or names[i] == "dots") and names[j] == "banner" or (names[j] == "ribbon" or names[j] == "dots") and names[i] == "banner"
							if not nested then expectTrue(not overlap(a, b), string.format("%s %s overlaps %s", tag, names[i], names[j])) end
						end
					end
					if r.ribbon then
						expectTrue(inside(r.ribbon, pw, ph) and r.ribbon.x >= L.banner.x and r.ribbon.x + r.ribbon.w <= L.banner.x + L.banner.w, tag .. " ribbon inside the banner")
						expectTrue(inside(r.dots, pw, ph) and r.dots.x >= L.banner.x and r.dots.x + r.dots.w <= L.banner.x + L.banner.w, tag .. " dots inside the banner")
						expectTrue(not overlap(r.ribbon, r.dots), tag .. " ribbon and dots overlap")
						expectTrue(TF.width(pg.title, 20) * 1.12 + 20 <= r.ribbon.w, tag .. " ribbon fits " .. pg.title)
					end
					for _, nm in ipairs({ "back", "next", "replay" }) do expectTrue(r[nm].h >= 44 and r[nm].w >= 44, tag .. " " .. nm .. " tap target") end
					if r.finder then expectTrue(r.finder.h >= 44 and r.finder.w >= 44, tag .. " finder tap target") end
					-- plaques (index coordinates): 44 px taps, no overlap, labels fit, inside the index cross axis
					local box = { x = 0, y = 0, w = L.index.w, h = L.index.h }
					for i, t in ipairs(tiles) do
						expectTrue(t.h >= 44 and t.w >= 44, string.format("%s plaque %d tap target %dx%d", tag, i, t.w, t.h))
						expectTrue(t.icon.w >= 30 and t.label.w >= 40, tag .. " plaque " .. i .. " icon and label")
						expectTrue(not overlap(t.icon, t.label), tag .. " plaque icon and label overlap")
						expectTrue(GL.textH(GT.Topics[i].label, GL.MIN_TEXT, t.label.w) <= t.h - 6, tag .. " plaque label " .. GT.Topics[i].label .. " fits")
						if L.index.vertical then expectTrue(t.x + t.w <= box.w and t.h == GL.PLAQUE_H, tag .. " plaque fits the list width")
						else expectTrue(t.y + t.h <= box.h, tag .. " strip tile fits the strip height") end
						if i > 1 then expectTrue(not overlap(t, tiles[i - 1]), tag .. " plaques overlap") end
					end
				end
			end
		end)
		GL.FINDER_SLOT = false
		if not ok then error(err, 0) end
	end
end })

table.insert(tests, { name = "Guide cards: at four sizes each Before and After card keeps picture, arrow, seal, name, line and tip tag inside its parchment cell without overlap", fn = function()
	local GT, GL = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout)
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local tag = W .. "x" .. H
		local view = GT.pages(W, H)
		for _, id in ipairs({ "garnishes", "specials", "stamps", "marks" }) do
			local pg = view.pages[view.firstPage[id]]
			local plan, m = pg.plan, pg.plan.m
			for i, it in ipairs(pg.items) do
				local cell = GL.cellRect(plan, i)
				local cw, ch = cell.w, cell.h
				local top = math.floor((m.mainH - m.cardH) / 2)
				local before = { x = GL.PAD, y = top, w = m.cardW, h = m.cardH }
				local arrow = { x = GL.PAD + m.cardW, y = top, w = GL.ARROW_W, h = m.cardH }
				local after = { x = GL.PAD + m.cardW + GL.ARROW_W, y = top, w = m.cardW, h = m.cardH }
				local nameW = m.textW - GL.SEAL - 4
				local nh, lh = GL.textH(it.name, GL.NAME_SIZE, nameW), GL.textH(it.line, GL.MIN_TEXT, m.textW)
				local sideH = m.sideTipH or 0
				local row = math.max(nh, GL.SEAL)
				local y = math.max(2, math.floor((m.mainH - row - lh - 4 - (sideH > 0 and sideH + 4 or 0)) / 2))
				local seal = { x = m.textX, y = y, w = GL.SEAL, h = GL.SEAL }
				local name = { x = m.textX + GL.SEAL + 4, y = y, w = nameW, h = row }
				local line = { x = m.textX, y = y + row + 4, w = m.textW, h = lh }
				local tip, bh
				if sideH > 0 then -- short windows: the ribbon sits in the text column
					bh = GL.tipH(it, m.textW, plan.m.tips)
					tip = { x = m.textX, y = y + row + 4 + lh + 4, w = m.textW, h = bh }
				else -- the ribbon runs the full cell width along the bottom
					bh = GL.tipH(it, cw - 2 * GL.PAD, plan.m.tips)
					tip = { x = GL.PAD, y = ch - bh - 6, w = cw - 2 * GL.PAD, h = bh }
				end
				expectTrue(bh > 6, tag .. " " .. it.id .. " has a tip ribbon")
				local parts = { before = before, arrow = arrow, after = after, seal = seal, name = name, line = line, tip = tip }
				local names, list = {}, {}
				for k, v in pairs(parts) do names[#names + 1] = k; list[#list + 1] = v end
				for a = 1, #list do
					expectTrue(inside(list[a], cw, ch), string.format("%s %s %s %s leaves its cell (%dx%d at %d,%d in %dx%d)", tag, id, it.id, names[a], list[a].w, list[a].h, list[a].x, list[a].y, cw, ch))
					for b = a + 1, #list do
						if not (names[a] == "seal" and names[b] == "name" or names[a] == "name" and names[b] == "seal") then
							expectTrue(not overlap(list[a], list[b]), string.format("%s %s %s %s overlaps %s", tag, id, it.id, names[a], names[b]))
						end
					end
				end
				expectTrue(seal.x + seal.w <= name.x, tag .. " seal sits left of the name")
				expectTrue(seal.h >= 24 and GL.MIN_TEXT >= 14, tag .. " seal and text sizes")
			end
		end
	end
end })

table.insert(tests, { name = "Guide tips: tiles, lists, hands and the picture pages keep their tip ribbon inside the cell, under the text, at four sizes", fn = function()
	local GT, GL = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout)
	local drawn = 0
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local view = GT.pages(W, H)
		for _, pg in ipairs(view.pages) do
			local plan, tag = pg.plan, W .. "x" .. H .. " " .. pg.topic
			if pg.kind == "tiles" or pg.kind == "list" or pg.kind == "hands" then
				for i, it in ipairs(pg.items) do
					local cell = GL.cellRect(plan, i)
					local th = (plan.m.tipH or 0) > 0 and GL.tipH(it, cell.w - 2 * GL.PAD, plan.m.tips) or 0
					if th > 0 then
						drawn = drawn + 1
						local tip = { x = GL.PAD, y = cell.h - th - 6, w = cell.w - 2 * GL.PAD, h = th }
						expectTrue(inside(tip, cell.w, cell.h), tag .. " tip ribbon inside its cell")
						local textBottom = pg.kind == "tiles" and (8 + plan.m.icon + 4 + plan.m.textH) or (plan.m.mainH or 0)
						expectTrue(tip.y >= textBottom - 0.5, string.format("%s tip ribbon (y %d) overlaps the text above it (bottom %d)", tag, tip.y, textBottom))
					end
				end
			elseif pg.kind == "patrons" or pg.kind == "boss" or pg.kind == "tags" then
				local sc = GL.scene(pg.kind, view.layout, pg.items[1])
				if sc.tip then
					drawn = drawn + 1
					expectTrue(inside(sc.tip, view.layout.body.w, view.layout.body.h), tag .. " scene tip inside the body")
					if pg.kind == "patrons" then expectTrue(sc.tip.y >= sc.rows[3].y + sc.rows[3].h - 0.5, tag .. " tip under the explain rows") end
					if pg.kind == "tags" then expectTrue(sc.tip.y >= sc.rows[#sc.rows].y + sc.rows[#sc.rows].h - 0.5, tag .. " tip under the Tag rows") end
				end
			end
		end
	end
	expectTrue(drawn > 20, "tips are drawn on many cells (" .. drawn .. ")")
end })

table.insert(tests, { name = "Guide art and motion: guide_scenes is registered like guide_icons, keyed by topic id, never in the preload plan; page turn and glow go through GameSpeed and stop in Calm mode", fn = function()
	local GT, CA, GS = require(ENGINE.GuideTopics), require(ENGINE.ContentArt), require(ENGINE.GameSpeed)
	expectTrue(type(CA.guide_scenes) == "table" and CA.guide_scenes == require(ENGINE.GuideSceneArt), "guide_scenes maps to GuideSceneArt")
	local ids = {}
	for _, t in ipairs(GT.Topics) do ids[t.id] = true end
	for key in pairs(CA.guide_scenes) do expectTrue(ids[key], "scene art key " .. key .. " is a topic id") end
	for _, k in ipairs(CA.planKeys()) do expectTrue(k[1] ~= "guide_scenes", "guide scenes must not load at startup") end
	expectTrue(GS.timing("guideTurn", false, false) == 0.18, "page turn is 0.18 s at normal speed")
	expectTrue(GS.timing("guideTurn", false, true) == 0 and GS.timing("guideGlow", false, true) == 0, "Calm mode: no page turn, no glow")
	expectTrue(math.abs(GS.timing("guideTurn", true, false) - 0.12) < 1e-9, "Fast Forward divides the page turn by 1.5")
	expectTrue(GS.timing("guideGlow", false, false) > 0, "the glow has a duration")
end })

-- ===== hero banner, tip ribbon rows and guide_picks art (the same layout functions Client/HowToPlay and Client/GuideDecor draw) =====
local BANNER_SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }

table.insert(tests, { name = "Guide hero banner: about 130 px tall on tall screens, a 72 px medallion, a big ribbon title and the dots inside it, nothing overlapping, at 390x844, 844x390, 1280x720 and 1920x1080", fn = function()
	local GT, GL, TF = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout), require(ENGINE.TextFit)
	for _, s in ipairs(BANNER_SIZES) do
		local W, H = s[1], s[2]
		local tag = W .. "x" .. H
		local view = GT.pages(W, H)
		local L = view.layout
		if H < 560 then
			expectTrue(L.banner == nil, tag .. " short windows have no banner")
		else
			local b = L.banner
			expectTrue(b ~= nil, tag .. " has a banner")
			if W == 1920 then expectTrue(b.h == 130, tag .. " tall screens get a 130 px hero banner, got " .. b.h) end
			expectTrue(b.h >= 96, tag .. " banner is at least 96 px tall")
			expectTrue(not overlap(b, L.body) and b.y + b.h <= L.body.y, tag .. " the body starts under the banner")
			expectTrue(not overlap(b, L.index), tag .. " the banner stays clear of the index")
			for _, topic in ipairs(GT.Topics) do
				local pg = view.pages[view.firstPage[topic.id]]
				local head = GL.headRects(L, pg.title, pg.of)
				local ttag = tag .. " " .. topic.id
				local m, r, d = head.medal, head.ribbon, head.dots
				expectTrue(m and r and d, ttag .. " banner pieces")
				expectTrue(m.w >= 72 and m.w == m.h, ttag .. " medallion is 72 px, got " .. m.w)
				for nm, p in pairs({ medal = m, ribbon = r, dots = d }) do
					expectTrue(p.x >= b.x and p.y >= b.y and p.x + p.w <= b.x + b.w and p.y + p.h <= b.y + b.h, ttag .. " " .. nm .. " inside the banner")
				end
				expectTrue(not overlap(m, r) and not overlap(m, d) and not overlap(r, d), ttag .. " medallion, ribbon and dots overlap")
				expectTrue(r.x >= m.x + m.w, ttag .. " the ribbon sits right of the medallion")
				expectTrue(head.ribbonSize >= 20 and head.ribbonSize <= 30, ttag .. " ribbon text size " .. tostring(head.ribbonSize))
				expectTrue(r.h >= 44, ttag .. " ribbon height")
				expectTrue(TF.width(pg.title, head.ribbonSize) * 1.12 + 20 <= r.w, ttag .. " ribbon fits the title")
				if b.h >= 120 then expectTrue(head.ribbonSize >= 24 or W < 700, ttag .. " big ribbon text on a tall banner") end
			end
		end
	end
end })

table.insert(tests, { name = "Guide finder: picture first, 64 px icons, 16 px labels, 2 to 3 rows filling the height on tall screens, a subtitle, 44 px taps and no overlaps at 390x844, 844x390, 1280x720 and 1920x1080", fn = function()
	local GF, GL, GT, TF = require(ENGINE.GuideFinder), require(ENGINE.GuideLayout), require(ENGINE.GuideTopics), require(ENGINE.TextFit)
	expectTrue(GF.SUBTITLE == "Tap the one that sounds like you", "subtitle line under the title")
	expectTrue(GF.ICON == 64 and GF.TEXT_SIZE == 16 and GF.SUB_SIZE >= 15 and GF.TITLE_SIZE >= 15, "icon 64, label 16, other text 15 or more")
	for _, s in ipairs(BANNER_SIZES) do
		local W, H = s[1], s[2]
		local tag = W .. "x" .. H
		local A = GL.finderArea(GL.layout(W, H))
		local L = GF.layout(A.w, A.h)
		local pw, ph = A.w, A.h
		expectTrue(#L.cells == #GF.Cards, tag .. " one rect per card")
		expectTrue(L.title.y + L.title.h <= L.subtitle.y and L.subtitle.y + L.subtitle.h <= L.cells[1].y, tag .. " title, subtitle, then cards")
		expectTrue(L.subtitle.h >= GF.SUB_SIZE + 4 and L.title.h >= GF.TITLE_SIZE + 4, tag .. " title and subtitle rows fit their text")
		for i, a in ipairs(L.cells) do
			expectTrue(a.w >= 44 and a.h >= 44, tag .. " card " .. i .. " is a 44 px tap target")
			expectTrue(a.icon.w == 64 and a.icon.h == 64, tag .. " card " .. i .. " icon is 64 px")
			expectTrue(a.x >= 0 and a.x + a.w <= pw and a.y + a.h <= L.contentH, tag .. " card " .. i .. " inside the canvas")
			expectTrue(inside({ x = a.icon.x - a.x, y = a.icon.y - a.y, w = a.icon.w, h = a.icon.h }, a.w, a.h), tag .. " icon " .. i .. " inside its card")
			expectTrue(inside({ x = a.text.x - a.x, y = a.text.y - a.y, w = a.text.w, h = a.text.h }, a.w, a.h), tag .. " text " .. i .. " inside its card")
			expectTrue(not overlap(a.icon, a.text), tag .. " icon and label " .. i .. " overlap")
			expectTrue(GL.textH(GF.Cards[i].label, GF.TEXT_SIZE, a.text.w) <= a.text.h + 4, tag .. " label " .. i .. " fits its box")
			for j = i + 1, #L.cells do expectTrue(not overlap(a, L.cells[j]), tag .. " cards " .. i .. " and " .. j .. " overlap") end
		end
		if H >= 700 and W >= 700 then
			expectTrue(L.rows >= 2 and L.rows <= 3, tag .. " 2 to 3 rows tall, got " .. L.rows)
			expectTrue(L.mode == "top" and L.cellH >= 120, tag .. " picture on top, tall cards (" .. L.mode .. " " .. L.cellH .. ")")
			expectTrue(not L.scrolls, tag .. " no scrolling on a tall screen")
			expectTrue(L.contentH >= ph - 50, tag .. " the cards fill the height (" .. L.contentH .. " of " .. ph .. ")")
		end
		expectTrue(L.scrolls == (L.contentH > ph), tag .. " scroll flag")
	end
end })

local function checkTipGeom(it, w, withBest, tag)
	local GL, TF = require(ENGINE.GuideLayout), require(ENGINE.TextFit)
	local g = GL.tipGeom(it, w, withBest)
	expectTrue(g.h > 0 and #g.rows >= 1 and #g.rows <= 2, tag .. " one or two rows")
	expectTrue(g.rows[1].tag == "WHEN" and (g.rows[2] == nil or g.rows[2].tag == "WITH"), tag .. " WHEN first, then WITH")
	local box = { x = 0, y = 0, w = w, h = g.h }
	expectTrue(inside(g.bulb, w, g.h), tag .. " lightbulb inside the ribbon")
	local prevBottom = 0
	for _, r in ipairs(g.rows) do
		expectTrue(r.lines >= 1 and r.lines <= 2, tag .. " row is never 3 lines")
		expectTrue(TF.lines(r.text, GL.MIN_TEXT, r.textRect.w / 1.12) <= 2, tag .. " row text wraps to 2 lines at most: " .. r.text)
		expectTrue(not r.text:find("^Best"), tag .. " the label word lives on the chip, not in the text")
		expectTrue(r.badge.w >= TF.width(r.tag, GL.MIN_TEXT) and r.badge.h >= GL.MIN_TEXT + 4, tag .. " chip fits its label at 15 px")
		expectTrue(inside(r.badge, w, g.h) and inside(r.textRect, w, g.h), tag .. " row inside the ribbon")
		expectTrue(not overlap(r.badge, r.textRect) and not overlap(r.badge, g.bulb) and not overlap(r.textRect, g.bulb), tag .. " chip, text and bulb overlap")
		expectTrue(r.textRect.h >= r.lines * (GL.MIN_TEXT + 4), tag .. " text box holds its lines")
		expectTrue(r.y >= prevBottom, tag .. " rows overlap")
		prevBottom = r.y + r.h
		expectTrue(not r.text:find("\226\128\148"), "no em dashes")
	end
	expectTrue(prevBottom <= g.h, tag .. " rows end inside the ribbon")
end

table.insert(tests, { name = "Guide tip ribbons: WHEN and WITH are separate chip rows with a lightbulb, 15 px text, at most 2 wrapped lines each, inside the ribbon on every page of every topic at four sizes", fn = function()
	local GT, GL = require(ENGINE.GuideTopics), require(ENGINE.GuideLayout)
	local checked, withRows = 0, 0
	for _, s in ipairs(BANNER_SIZES) do
		local W, H = s[1], s[2]
		local view = GT.pages(W, H)
		for _, pg in ipairs(view.pages) do
			local m, tag = pg.plan.m, W .. "x" .. H .. " " .. pg.topic
			if pg.kind == "tiles" or pg.kind == "list" or pg.kind == "hands" or pg.kind == "pairs" then
				for i, it in ipairs(pg.items) do
					local cw = GL.cellRect(pg.plan, i).w
					local w = (m.sideTipH or 0) > 0 and m.textW or (cw - 2 * GL.PAD)
					if (m.tipH or 0) > 0 or (m.sideTipH or 0) > 0 then
						checkTipGeom(it, w, m.tips, tag .. " " .. tostring(it.id or it.key))
						checked = checked + 1
						if #GL.tipRows(it, m.tips) == 2 then withRows = withRows + 1 end
					end
				end
			elseif pg.kind == "patrons" or pg.kind == "boss" or pg.kind == "tags" then
				local sc = GL.scene(pg.kind, view.layout, pg.items[1])
				if sc.tip then checkTipGeom(pg.items[1], sc.tip.w, nil, tag .. " scene"); checked = checked + 1 end
			end
		end
	end
	expectTrue(checked > 40, "many ribbons checked (" .. checked .. ")")
	expectTrue(withRows > 10, "WITH rows appear on many ribbons (" .. withRows .. ")")
end })

table.insert(tests, { name = "Guide art: guide_picks is registered like guide_scenes, its keys are topic_<id>, step_<key> or finder_<id>, never in the preload plan; every topic has an emoji fallback", fn = function()
	local GT, CA, GF, GL = require(ENGINE.GuideTopics), require(ENGINE.ContentArt), require(ENGINE.GuideFinder), require(ENGINE.GuideLayout)
	expectTrue(type(CA.guide_picks) == "table" and CA.guide_picks == require(ENGINE.GuidePickArt), "guide_picks maps to GuidePickArt")
	local want = {}
	for _, t in ipairs(GT.Topics) do
		want["topic_" .. t.id] = true
		expectTrue(GL.TOPIC_EMOJI[t.id] and GL.TOPIC_EMOJI[t.id] ~= "" and GL.TOPIC_EMOJI[t.id] ~= "?", "topic " .. t.id .. " has an emoji fallback")
	end
	expectTrue(GL.topicEmoji("firstnight") == "\240\159\140\133", "Your First Night wears a sunrise")
	expectTrue(GL.topicEmoji("scoringmath") ~= "?" and GL.topicEmoji("scoringmath") ~= GL.topicEmoji("nope") and GL.topicEmoji("scoringmath") ~= "\240\159\147\150", "Scoring Math wears a math symbol")
	for _, st in ipairs(GT.FirstNightSteps) do want[st.icon] = true; expectTrue(st.icon:find("^step_") and st.emoji, "step " .. st.key .. " has a step_ key and emoji") end
	for _, c in ipairs(GF.Cards) do want["finder_" .. c.id] = true end
	for key in pairs(CA.guide_picks) do expectTrue(want[key], "guide_picks key " .. key .. " is not a topic, step or finder card") end
	for _, k in ipairs(CA.planKeys()) do expectTrue(k[1] ~= "guide_picks", "guide pictures must not load at startup") end
	expectTrue(CA.getImageId("guide_picks", "topic_basics") == nil or type(CA.getImageId("guide_picks", "topic_basics")) == "string", "lookup is safe")
end })

return tests
