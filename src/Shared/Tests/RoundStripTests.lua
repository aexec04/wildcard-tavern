--[[
	Shared/Tests/RoundStripTests.lua
	Tests for the one Round Select strip (Engine/RoundStripLayout, Client/MapStrip): built from the SAME layout function the live screen uses,
	checked at many window sizes and Nights. Registered by one line near the end of EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local function readFile(path)
	if not (io and io.open) then return nil end
	local f = io.open(path, "r")
	if not f then return nil end
	local s = f:read("a")
	f:close()
	return s
end

local SIZES = {
	{ 3840, 2160 }, { 2560, 1440 }, { 1920, 1080 }, { 1600, 900 }, { 1400, 800 }, { 1366, 768 }, { 1280, 720 }, { 1024, 768 },
	{ 800, 450 }, { 800, 360 }, { 640, 360 },
}

local WORLD_ROUTE = { "dusty_road", "wildflower_meadow", "garden_terrace", "willow_bridge" }

-- Night 1: nothing on the strip but the stop. Night 4: the boon badge, the Night Market, a rest, a minigame and the Shrine. Night 7: many rules.
local function nightState(n)
	local s = { phase = "roundSelect", night = n, round = 1, nightCap = 8, worldRoute = { table.unpack(WORLD_ROUTE) } }
	if n >= 2 then s.nightBoon = { id = "pack_discount", night = n } end
	if n == 4 then
		s.mapEvents = { market = { price = 4, canAfford = true, marks = {} } }
		s.sideStops = {
			{ id = "bridge_rest", side = "rest", name = "The Bridge Rest", icon = "z" },
			{ id = "flip_bridge", side = "minigame", name = "The Card Flip Table", icon = "*", game = "cardflip" },
		}
	end
	if n == 7 then
		s.crowdRules = {
			{ id = "a", name = "Crowd Roar", icon = "x", text = "Scores count a little more" },
			{ id = "b", name = "Quick Shift", icon = "x", text = "Rounds are shorter" },
			{ id = "c", name = "Late Rush", icon = "x", text = "Prices rise by one" },
		}
		s.welcomeEase = true
		s.mapEvents = { market = { price = 4, canAfford = true, marks = {} } }
	end
	return s
end

local function layoutFor(L, w, h, n)
	local spec = L.spec(nightState(n))
	return L.layout(w, h, { badges = spec.badges, stopName = spec.stopName, hasNext = spec.hasNext, events = #spec.events, titleChars = 9, subChars = 52 }), spec
end

local function avoidRects(L, w, h, lay)
	local tags, r = L.tags(w, h)
	local list = { { "title", lay.title }, { "subtitle", lay.subtitle }, { "tips", lay.tips } }
	for i, c in ipairs(r.cards) do
		list[#list + 1] = { "card " .. i, c.panel }
		list[#list + 1] = { "tag " .. i, tags[i] }
	end
	return list
end

local function inside(inner, outer)
	return inner.x >= outer.x and inner.y >= outer.y and inner.x + inner.w <= outer.x + outer.w and inner.y + inner.h <= outer.y + outer.h
end

table.insert(tests, { name = "RoundStrip: the strip or its map button overlaps no title, subtitle, Tips plate, card or card tag at 11 window sizes on Nights 1, 4 and 7", fn = function()
	local L = require(Engine.RoundStripLayout)
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		for _, n in ipairs({ 1, 4, 7 }) do
			local lay = layoutFor(L, w, h, n)
			local tag = w .. "x" .. h .. " night " .. n
			local mine = lay.strip or lay.button
			ok(mine ~= nil, tag .. " has a strip or a button")
			ok(mine.x >= 0 and mine.y >= 0 and mine.x + mine.w <= w and mine.y + mine.h <= h, tag .. " stays on screen")
			for _, a in ipairs(avoidRects(L, w, h, lay)) do
				ok(not L.overlaps(mine, a[2]), tag .. ": strip or button overlaps the " .. a[1])
			end
			eq(lay.mode, L.mode(w, h), tag .. " mode")
			if lay.strip then ok(lay.strip.y == L.STRIP_TOP and lay.strip.h == L.STRIP_H, tag .. " strip sits right under the subtitle") end
		end
	end
end })

table.insert(tests, { name = "RoundStrip: full windows get the strip and its pieces sit inside it without touching, windows under 1400 x 800 collapse to one 44 px map button with a count", fn = function()
	local L = require(Engine.RoundStripLayout)
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		for _, n in ipairs({ 1, 4, 7 }) do
			local lay, spec = layoutFor(L, w, h, n)
			local tag = w .. "x" .. h .. " night " .. n
			if w >= 1400 and h >= 800 then
				ok(lay.strip and not lay.button, tag .. " is the full strip")
				local pieces = {}
				for i, r in ipairs(lay.badges) do pieces[#pieces + 1] = { "badge " .. i, r } end
				for i, r in ipairs(lay.events) do pieces[#pieces + 1] = { "event " .. i, r } end
				pieces[#pieces + 1] = { "stop icon", lay.here.icon }
				pieces[#pieces + 1] = { "stop name", lay.here.text }
				pieces[#pieces + 1] = { "road", lay.road }
				pieces[#pieces + 1] = { "map button", lay.map }
				local whole = L.rect(0, 0, lay.strip.w, lay.strip.h)
				for i, a in ipairs(pieces) do
					ok(inside(a[2], whole), tag .. ": " .. a[1] .. " inside the strip")
					for j = i + 1, #pieces do
						ok(not L.overlaps(a[2], pieces[j][2]), tag .. ": " .. a[1] .. " overlaps " .. pieces[j][1])
					end
				end
				ok(#lay.badges <= L.MAX_BADGES, tag .. " at most 3 rule badges")
				for _, r in ipairs(lay.events) do ok(r.w >= 44 and r.h >= 44, tag .. " event plates are 44 px") end
				ok(lay.map.w >= 44 and lay.map.h >= 44, tag .. " map button is 44 px")
				eq(#lay.events, #spec.events, tag .. " one plate per event")
			else
				ok(lay.button and not lay.strip, tag .. " collapses to one button")
				ok(lay.button.w >= 44 and lay.button.h >= 44, tag .. " button is 44 px")
				eq(lay.count, #spec.badges + #spec.events, tag .. " the count badge is rules plus event plates")
			end
		end
	end
	local l1 = layoutFor(L, 1920, 1080, 1)
	eq(#l1.events, 0, "Night 1 has no event plates")
	local l4, s4 = layoutFor(L, 1920, 1080, 4)
	eq(#l4.events, 4, "Night 4: Night Market, two side stops and the Shrine")
	eq(s4.events[#s4.events].kind, "shrine", "the Shrine plate exists on Night 4")
	local l7 = layoutFor(L, 1920, 1080, 7)
	ok(l7.overflow and l7.overflow >= 2, "Night 7: more rules than fit fold into a +N badge")
	eq(#l7.badges, 3, "three badges")
	local _, s1 = layoutFor(L, 1920, 1080, 1)
	for _, e in ipairs(s1.events) do ok(e.kind ~= "shrine" and e.kind ~= "market", "no Shrine or Market on Night 1") end
	local _, s5 = layoutFor(L, 1920, 1080, 5)
	for _, e in ipairs(s5.events) do ok(e.kind ~= "shrine", "no Shrine on Night 5") end
end })

table.insert(tests, { name = "RoundStrip: the single tooltip stands in the header row clear of the title, subtitle, Tips plate, strip, cards and tags for every badge, plate, road and map button", fn = function()
	local L = require(Engine.RoundStripLayout)
	local longest = "Next stop: Shrine and Night Market on Night 7 (3 Nights away)"
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		for _, n in ipairs({ 1, 4, 7 }) do
			local lay = layoutFor(L, w, h, n)
			local tag = w .. "x" .. h .. " night " .. n
			if lay.strip then
				local subjects = {}
				for _, r in ipairs(lay.abs.badges) do subjects[#subjects + 1] = r end
				for _, r in ipairs(lay.abs.events) do subjects[#subjects + 1] = r end
				subjects[#subjects + 1] = lay.abs.road
				subjects[#subjects + 1] = lay.abs.map
				for i, subject in ipairs(subjects) do
					local tipAt = L.tipRect(w, h, lay, subject, longest)
					ok(tipAt ~= nil, tag .. " subject " .. i .. " has a clear tooltip spot")
					ok(tipAt.x >= 0 and tipAt.y >= 0 and tipAt.x + tipAt.w <= w, tag .. " tooltip on screen")
					for _, a in ipairs(avoidRects(L, w, h, lay)) do
						ok(not L.overlaps(tipAt, a[2]), tag .. " subject " .. i .. ": tooltip overlaps the " .. a[1])
					end
					ok(not L.overlaps(tipAt, lay.strip), tag .. " subject " .. i .. ": tooltip overlaps the strip")
					ok(tipAt.x >= L.TOPBAR_W, tag .. " tooltip stays right of the Roblox top bar icons")
					ok(tipAt.h <= 12 + L.TIP_MAX_LINES * L.TIP_LINE, tag .. " at most three lines")
				end
			else
				eq(L.tipRect(w, h, lay, L.rect(0, 0, 44, 44), "x"), nil, tag .. " a collapsed strip has no tooltip (its modal holds the lines)")
			end
		end
	end
end })

table.insert(tests, { name = "RoundStrip: Night rules become badges (icon plus two word label), the current stop is named without a raw glyph, text is clean", fn = function()
	local L = require(Engine.RoundStripLayout)
	local s4 = L.spec(nightState(4))
	eq(s4.stopName, "Willow Bridge", "the current stop name, no leading The")
	eq(s4.badges[1].label, "Pack Deal", "the Night boon is a badge")
	eq(s4.badges[1].text, "Pack Deal: Packs cost 1 less this Night", "its tooltip line")
	eq(s4.badges[1].art, "boon_icons", "painted boon icon")
	for _, n in ipairs({ 1, 4, 7 }) do
		local spec = L.spec(nightState(n))
		for _, b in ipairs(spec.badges) do
			local words = 0
			for _ in b.label:gmatch("%S+") do words = words + 1 end
			ok(words <= 2, "badge label is two words or fewer: " .. b.label)
		end
		local strs = { spec.stopName, spec.nextLine, spec.hereLine }
		for _, b in ipairs(spec.badges) do strs[#strs + 1] = b.label strs[#strs + 1] = b.text end
		for _, e in ipairs(spec.events) do strs[#strs + 1] = e.label strs[#strs + 1] = e.text end
		for _, str in ipairs(strs) do
			ok(not str:find("\226\128\148", 1, true) and not str:find("--", 1, true) and not str:lower():find("balatro", 1, true), "clean text: " .. str)
			ok(str ~= "z" and str ~= "*" and str ~= "$" and str ~= "+", "no raw glyph standing in for an icon")
		end
	end
end })

table.insert(tests, { name = "RoundStrip: the cards stay clear of the strip band at every full size, and compact windows keep their old row top", fn = function()
	local RSL = require(Engine.RoundSelectLayout)
	local L = require(Engine.RoundStripLayout)
	ok(RSL.ROW_TOP_FULL >= L.STRIP_TOP + L.STRIP_H, "the full row starts under the strip")
	eq(RSL.ROW_TOP, 104, "compact windows keep the old row top (their strip is one button beside the title)")
	for _, sz in ipairs(SIZES) do
		local m = RSL.metrics(sz[1], sz[2])
		if not m.compact then eq(m.rowTop, RSL.ROW_TOP_FULL, sz[1] .. "x" .. sz[2] .. " full row top") end
		ok(m.scale >= 0.4, "cards keep a usable scale")
	end
end })

table.insert(tests, { name = "RoundStrip: client files draw the strip from the layout function, use no tween, fire no remote, and the old tan top left plates are gone", fn = function()
	local strip = readFile("src/Client/MapStrip.lua")
	if not strip then return end
	ok(strip:find("RoundStripLayout", 1, true) and strip:find("Layout.layout(", 1, true), "the live strip is built from RoundStripLayout.layout")
	ok(strip:find("Layout.tipRect(", 1, true), "the tooltip spot comes from the layout function too")
	ok(not strip:find("TweenService", 1, true) and not strip:find(":Create(", 1, true), "no tween, so Calm mode and Reduce motion need nothing")
	ok(not strip:find("FireServer", 1, true), "the strip only reads state")
	ok(strip:find("open(\"journey\")", 1, true), "the map button opens the full Tavern Map")
	ok(strip:find("ModalStage", 1, true) and strip:find("MapStripBackdrop", 1, true), "the collapsed modal is a ModalStage backdrop")
	ok(strip:find("local tip = Instance.new", 1, true) and not strip:find("tip2", 1, true), "one tooltip instance")
	for size in strip:gmatch("TextSize = (%d+)") do ok(tonumber(size) >= 15, "text 15 px or larger, found " .. size) end
	local side = readFile("src/Client/SideStopPanel.lua")
	ok(side:find("deps.eventHost", 1, true) and side:find("Size = UDim2.fromOffset(44, 44)", 1, true), "side stops are 44 px icon plates on the strip")
	ok(not side:find("entry.icon .. \" \" .. entry.name, ZIndex = 8", 1, true) or side:find("if eventHost then", 1, true), "the raw glyph chips only remain as a no strip fallback")
	local ev = readFile("src/Client/MapEventPanel.lua")
	ok(ev:find("deps.eventHost", 1, true), "the Night Market chip is an icon plate on the strip")
	local rs = readFile("src/Client/RoundSelect.lua")
	ok(rs:find("eventHost = mapStrip.eventHost", 1, true) and rs:find("pcall(mapStrip.relayout)", 1, true), "Round Select hands the strip to the side stops and the market, and re-places it after the title is set")
	ok(rs:find("welcomeLabel.Visible = false", 1, true), "the welcome note is a badge now, not a line over the cards")
end })

return tests
