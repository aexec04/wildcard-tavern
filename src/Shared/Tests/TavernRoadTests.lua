--[[
	Shared/Tests/TavernRoadTests.lua
	Tests for the kid-first Tavern Road (Engine/TavernRoadLayout, Client/TavernRoadView): the same compute() and place() the live view
	calls, at 390x844, 844x390, 1280x720 and 1920x1080. Registered by one line in EngineTests.lua.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function ok(c, msg) if not c then error(msg or "expected true", 2) end end
local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

local function readFile(path)
	if not (io and io.open) then return nil end
	local f = io.open(path, "r")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return s
end

local function inside(r, w, h) return r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h end
local function overlap(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
local function contains(outer, r) return r.x >= outer.x and r.y >= outer.y and r.x + r.w <= outer.x + outer.w and r.y + r.h <= outer.y + outer.h end
local function circleHits(r, s) -- does rect r touch the stop's circle
	local nx = math.max(r.x, math.min(s.cx, r.x + r.w))
	local ny = math.max(r.y, math.min(s.cy, r.y + r.h))
	local dx, dy = nx - s.cx, ny - s.cy
	return dx * dx + dy * dy < s.r * s.r
end

local function names()
	local JM = require(Engine.JourneyMap)
	local out = {}
	for i = 1, 8 do out[i] = JM.Nights[i].name end
	return out, JM
end

table.insert(tests, { name = "TavernRoad: exactly 8 stops of 72 px or more, a clear gap between them, all on screen at the four sizes with no scrolling", fn = function()
	local R = require(Engine.TavernRoadLayout)
	eq(#R.SIZES, 4, "the four sizes")
	for _, sz in ipairs(R.SIZES) do
		local w, h = sz[1], sz[2]
		local L = R.compute(w, h)
		local tag = w .. "x" .. h
		eq(#L.stops, 8, tag .. " has exactly 8 stops")
		ok(L.stopSize >= 72, tag .. " stops are at least 72 px, got " .. L.stopSize)
		for i, s in ipairs(L.stops) do
			ok(inside(s.rect, w, h), tag .. " stop " .. i .. " is on screen")
			ok(contains(L.area, s.rect), tag .. " stop " .. i .. " is inside the road area")
			ok(s.rect.w >= 72 and s.rect.h >= 72 and s.rect.w >= 44, tag .. " stop " .. i .. " tap target is 72 px or more")
			eq(s.r * 2, L.stopSize, tag .. " one size for every stop")
			ok(not overlap(s.rect, L.bar) and not overlap(s.rect, L.card), tag .. " stop " .. i .. " is clear of the bar and the card")
		end
		for i = 1, 8 do
			for j = i + 1, 8 do
				local a, b = L.stops[i], L.stops[j]
				local dist = math.sqrt((a.cx - b.cx) ^ 2 + (a.cy - b.cy) ^ 2)
				ok(dist >= L.stopSize + 4, tag .. " stops " .. i .. " and " .. j .. " do not overlap (" .. math.floor(dist) .. " apart)")
			end
		end
		-- one gentle S: the cross position is not a straight line and swings both ways
		local lo, hi = math.huge, -math.huge
		for _, s in ipairs(L.stops) do
			local v = L.portrait and s.cx or s.cy
			lo, hi = math.min(lo, v), math.max(hi, v)
		end
		ok(hi - lo > L.stopSize * 0.5, tag .. " the road bends")
		ok(#L.road >= 8 * 3, tag .. " the road has points between the stops")
		for _, p in ipairs(L.road) do ok(p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h, tag .. " the road stays on screen") end
		ok(L.roadWidth >= 14, tag .. " the road is a wide path")
	end
end })

table.insert(tests, { name = "TavernRoad: the top bar has only the title, Night text, More and a close button; taps are 44 px, text 15 px, nothing overlaps", fn = function()
	local R = require(Engine.TavernRoadLayout)
	for _, sz in ipairs(R.SIZES) do
		local w, h = sz[1], sz[2]
		local L = R.compute(w, h)
		local tag = w .. "x" .. h
		ok(L.body >= 15 and L.titleSize >= 15 and L.nameSize >= 15, tag .. " text is 15 px or more")
		for _, k in ipairs({ "more", "close" }) do
			ok(L[k].w >= 44 and L[k].h >= 44, tag .. " " .. k .. " is a 44 px tap target")
		end
		for _, k in ipairs({ "title", "night", "more", "close" }) do
			ok(contains(L.bar, L[k]), tag .. " " .. k .. " sits in the bar")
		end
		local ks = { "title", "night", "more", "close" }
		for i = 1, #ks do
			for j = i + 1, #ks do ok(not overlap(L[ks[i]], L[ks[j]]), tag .. " " .. ks[i] .. " and " .. ks[j] .. " do not overlap") end
		end
		ok(L.title.w >= R.estimateWidth(R.TITLE, L.titleSize), tag .. " the title fits its rect")
		ok(L.night.w >= R.estimateWidth("Night 8 of 8", L.body), tag .. " 'Night 8 of 8' fits its rect")
		ok(L.more.w >= R.estimateWidth("More", L.body), tag .. " 'More' fits its button")
	end
end })

table.insert(tests, { name = "TavernRoad: the one card for the selected stop fits its picture, name, Target and sentence at every size", fn = function()
	local R = require(Engine.TavernRoadLayout)
	local nm, JM = names()
	for _, sz in ipairs(R.SIZES) do
		local w, h = sz[1], sz[2]
		local L = R.compute(w, h)
		local tag = w .. "x" .. h
		ok(inside(L.card, w, h), tag .. " card is on screen")
		for _, k in ipairs({ "cardPic", "cardName", "cardTarget", "cardChip", "cardText" }) do
			ok(contains(L.card, L[k]), tag .. " " .. k .. " is inside the card")
		end
		local ks = { "cardPic", "cardName", "cardTarget", "cardChip", "cardText" }
		for i = 1, #ks do
			for j = i + 1, #ks do ok(not overlap(L[ks[i]], L[ks[j]]), tag .. " " .. ks[i] .. " and " .. ks[j] .. " do not overlap") end
		end
		ok(L.cardPic.w >= 64, tag .. " the picture is big enough to see")
		for i = 1, 8 do
			ok(R.estimateWidth(nm[i], L.nameSize) <= L.cardName.w, tag .. " name '" .. nm[i] .. "' is one line (" .. R.estimateWidth(nm[i], L.nameSize) .. " of " .. L.cardName.w .. ")")
			for _, state in ipairs({ "current", "done", "locked" }) do
				local text = R.cardSentence(state, JM.Nights[i].description, i == 8)
				local lines = R.lineCount(text, L.body, L.cardText.w)
				ok(lines <= L.sentenceLines, tag .. " night " .. i .. " " .. state .. " sentence needs " .. lines .. " lines, room for " .. L.sentenceLines)
			end
		end
		ok(R.estimateWidth("Target " .. R.commas(1234567), L.body) <= L.cardTarget.w + L.cardChip.w + 6, tag .. " the Target line fits")
		ok(L.cardText.h >= L.sentenceLines * L.lineH, tag .. " the sentence rect holds its lines")
	end
end })

table.insert(tests, { name = "TavernRoad: the You are here arrow and the current and next names never touch a stop, the bar, the card or each other (every Night, four sizes)", fn = function()
	local R = require(Engine.TavernRoadLayout)
	local nm = names()
	for _, sz in ipairs(R.SIZES) do
		local w, h = sz[1], sz[2]
		local L = R.compute(w, h)
		local tag = w .. "x" .. h
		for cur = 1, 8 do
			local nxt = cur < 8 and cur + 1 or nil
			local P = R.place(L, cur, nxt, nm)
			local what = tag .. " Night " .. cur
			ok(P.marker, what .. " has a You are here arrow")
			ok(P.current, what .. " shows the current name")
			if nxt then ok(P.nextStop, what .. " shows the next name") else eq(P.nextStop, nil, what .. " has no next stop") end
			local rects = {}
			for _, k in ipairs({ "marker", "current", "nextStop" }) do
				local item = P[k]
				if item then
					rects[#rects + 1] = { k, item.rect }
					ok(inside(item.rect, w, h), what .. " " .. k .. " is on screen")
					ok(not overlap(item.rect, L.bar) and not overlap(item.rect, L.card), what .. " " .. k .. " is clear of the bar and the card")
					for i = 1, 8 do
						ok(not circleHits(item.rect, L.stops[i]), what .. " " .. k .. " does not cover stop " .. i)
					end
				end
			end
			for i = 1, #rects do
				for j = i + 1, #rects do ok(not overlap(rects[i][2], rects[j][2]), what .. " " .. rects[i][1] .. " and " .. rects[j][1] .. " do not overlap") end
			end
			if P.marker then
				ok(P.marker.pill.h >= R.MIN_TEXT + 6 or L.body >= 15, what .. " the arrow pill holds 15 px text")
				ok(P.marker.pill.w >= R.estimateWidth(R.MARKER_TEXT, L.body), what .. " 'You are here' fits its pill")
			end
			for _, k in ipairs({ "current", "nextStop" }) do
				local item = P[k]
				if item then ok(item.rect.h >= item.lines * L.lineH, what .. " " .. k .. " label holds its lines") end
			end
		end
		-- all done (run won): no arrow, no names, nothing breaks
		local P = R.place(L, nil, nil, nm)
		eq(P.marker, nil, tag .. " all done has no arrow")
	end
end })

table.insert(tests, { name = "TavernRoad: stop states, Night text, commas and plain card sentences", fn = function()
	local R = require(Engine.TavernRoadLayout)
	local function st(s) return table.concat(R.stopStates(s), ",") end
	eq(st({ night = 1 }), "current,locked,locked,locked,locked,locked,locked,locked", "a new run stands on Night 1")
	eq(st({ night = 3 }), "done,done,current,locked,locked,locked,locked,locked", "Night 3: two gold checks, one marker, five padlocks")
	eq(st({ night = 3, roundOver = true, round = 3, config = { roundsPerNight = 3 } }), "done,done,done,current,locked,locked,locked,locked", "Night 3 won: the marker moves on")
	eq(st({ night = 3, roundOver = true, round = 2, config = { roundsPerNight = 3 } }), "done,done,current,locked,locked,locked,locked,locked", "a middle round does not clear the Night")
	eq(st({ night = 8, wonRun = true }), "done,done,done,done,done,done,done,done", "a won run is all checks")
	eq(st({ night = 12 }), "done,done,done,done,done,done,done,done", "Endless Nights leave all 8 done")
	eq(st(nil), "current,locked,locked,locked,locked,locked,locked,locked", "no state still draws a road")
	eq(R.currentStop({ night = 5 }), 5, "current stop")
	eq(R.currentStop({ night = 8, wonRun = true }), nil, "no current stop when the run is won")
	eq(R.nightText({ night = 3 }), "Night 3 of 8")
	eq(R.nightText(nil), "Night 1 of 8")
	eq(R.nightText({ night = 8, wonRun = true }), "Night 8 of 8")
	eq(R.nightText({ night = 11 }), "Night 11, endless")
	eq(R.commas(1001), "1,001")
	eq(R.commas(999), "999")
	eq(R.commas(1234567), "1,234,567")
	eq(R.commas(100000), "100,000")
	local jargon = { "Encounter", "Boss rule", "Journey", "EVENT", "Keys", "Find me", "fog" }
	for _, state in ipairs({ "current", "done", "locked" }) do
		for _, last in ipairs({ true, false }) do
			local s = R.cardSentence(state, "A plain line.", last)
			for _, j in ipairs(jargon) do ok(not s:find(j, 1, true), "the card sentence has no jargon: " .. j) end
		end
	end
	ok(R.cardSentence("locked", "x"):find("Locked"), "locked says so")
	eq(R.cardSentence("current", "Sandy road.", false), "Sandy road.", "the current stop uses its own description")
end })

table.insert(tests, { name = "TavernRoad: the arrow bounce and glow come from GameSpeed (Fast is 1.5x, Calm is instant)", fn = function()
	local G = require(Engine.GameSpeed)
	for _, k in ipairs({ "roadBounce", "roadGlow" }) do
		ok(G.BASE[k] and G.BASE[k] >= 0.15, k .. " is in the one pace table")
		eq(G.timing(k, false, true), 0, k .. " is instant in Calm")
		ok(math.abs(G.timing(k, true, false) * 1.5 - G.timing(k, false, false)) < 1e-9, k .. " Fast is exactly 1.5x")
	end
end })

table.insert(tests, { name = "TavernRoad view source: built from compute and place, GameSpeed timings, Calm skips every tween, no old map clutter or glyphs", fn = function()
	local src = readFile("src/Client/TavernRoadView.lua")
	if not src then return end
	ok(src:find("TavernRoadLayout", 1, true), "the view uses the Engine layout")
	ok(src:find(".compute(", 1, true) and src:find(".place(", 1, true), "the view calls compute and place")
	ok(src:find("GameSpeed", 1, true), "timings come from GameSpeed")
	ok(src:find("calm()", 1, true), "Calm mode is checked")
	local motion = src:match("local function startMotion%(%).-\n\tend\n")
	ok(motion and motion:find("if calm() or", 1, true), "startMotion returns before any tween in Calm mode")
	ok(motion and motion:find("seconds(\"roadBounce\")", 1, true) and motion:find("seconds(\"roadGlow\")", 1, true), "tween lengths come from GameSpeed")
	local creates = 0
	for _ in src:gmatch("TweenService:Create") do creates = creates + 1 end
	local inside = 0
	for _ in (motion or ""):gmatch("TweenService:Create") do inside = inside + 1 end
	eq(creates, inside, "every tween is made inside startMotion, behind the Calm check")
	local code = src:gsub("^%-%-%[%[.-%]%]", ""):gsub("JourneyMap", "") -- the module name is not player text
	for _, word in ipairs({ "Encounter", "Boss rule", "Journey", "EVENT", "Find me", "Something stirs", "Keys", "OK\"" }) do
		ok(not code:find(word, 1, true), "no old map word in the Road view: " .. word)
	end
	ok(not src:find("[\240-\247]"), "no 4-byte emoji")
	ok(not src:find("\226[\134-\158]"), "no symbol glyph")
	ok(not src:find("\226\151"), "no geometric glyph")
	for size in src:gmatch("TextSize%s*=%s*(%d+)") do ok(tonumber(size) >= 15, "text size " .. size .. " is under 15") end
	local eng = readFile("src/Shared/Engine/TavernRoadLayout.lua")
	if eng then ok(not eng:find("[\226\240]"), "no glyphs in the layout module") end
end })

table.insert(tests, { name = "Journey.lua: the Tavern Road is the default view, the old detailed map sits behind a More toggle built only on demand", fn = function()
	local src = readFile("src/Client/Journey.lua")
	if not src then return end
	ok(src:find("TavernRoadView", 1, true), "Journey builds the Tavern Road view")
	ok(src:find("local function ensureRoadView%(%)"), "the Road view is built on first open")
	local show = src:match("local function showMap%(%).-\n\tend\n")
	ok(show and show:find("setDetailMode(false)", 1, true), "showMap opens the simple Road first")
	ok(src:find("setDetailMode(true)", 1, true), "More opens the detailed map")
	ok(src:find("onMore", 1, true), "the More button is wired")
	local detail = src:match("local function setDetailMode%(.-\n\tend\n")
	ok(detail and detail:find("ensureMapView()", 1, true), "the old map is built only when More is pressed")
end })

table.insert(tests, { name = "TavernRoad: the card is filled on open (current Night by default), its children sit inside the card, and every stop with its glow keeps 24 px from the edges and clear of the Go tab", fn = function()
	local R = require(Engine.TavernRoadLayout)
	local nm, JM = names()
	for _, st in ipairs({ { night = 1 }, { night = 4 }, { night = 8, wonRun = true }, { night = 11 } }) do
		local i = R.defaultSelection(st)
		eq(i, R.currentStop(st) or 8, "default selection is the current Night")
		local c = R.cardContent(st, i, nm[i], JM.Nights[i].description, 1001)
		ok(c.name ~= "" and c.sentence ~= "" and c.target == "Target 1,001", "the card has a name, a Target and a sentence on open")
	end
	eq(R.cardContent({ night = 1 }, 1, nil, nil, nil).name, "Night 1", "even a missing name is never blank")
	for _, sz in ipairs(R.SIZES) do
		local w, h = sz[1], sz[2]
		local L = R.compute(w, h)
		local tag = w .. "x" .. h
		for _, k in ipairs({ "cardPic", "cardName", "cardTarget", "cardChip", "cardText" }) do
			local rel = R.within(L.card, L[k])
			ok(rel.x >= 0 and rel.y >= 0 and rel.x + rel.w <= L.card.w and rel.y + rel.h <= L.card.h, tag .. " " .. k .. " fits inside the card in card coordinates")
		end
		for i, s in ipairs(L.stops) do
			local g = s.r * R.GLOW
			ok(s.cx - g >= R.GO_TAB + R.EDGE, tag .. " stop " .. i .. " glow clears the Go tab by 24 px (" .. (s.cx - g) .. ")")
			ok(w - (s.cx + g) >= R.EDGE, tag .. " stop " .. i .. " glow keeps 24 px on the right")
			ok(s.cy - g >= L.bar.h and s.cy + g <= L.card.y, tag .. " stop " .. i .. " glow stays between the bar and the card")
		end
		for cur = 1, 8 do
			local P = R.place(L, cur, cur < 8 and cur + 1 or nil, names())
			if P.marker and P.current then
				local a, b = P.marker.rect, P.current.rect
				local gapY = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h))
				local gapX = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w))
				ok(math.max(gapY, gapX) >= 8, tag .. " Night " .. cur .. " the arrow and the name are at least 8 px apart")
			end
		end
	end
end })

return tests
