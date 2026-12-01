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
	local popupSrc = readFile("src/Client/NightPopup.lua")
	ok(strip:find("NightPopup", 1, true) and popupSrc and popupSrc:find("MapStripBackdrop", 1, true) and popupSrc:find("ModalStage", 1, true), "the collapsed modal is the Night popup on a gate only ModalStage backdrop")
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

-- ===== the "This Night" popup (Engine/NightPopupLayout, Client/NightPopup) =====

local POPUP_SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 }, { 360, 640 }, { 640, 360 }, { 800, 360 }, { 1024, 768 } }

local function popupSpecs(n)
	local words = require(Engine.MapStripRules).friendly({ night = n, nightCap = 8 })
	local out = {}
	for _, extra in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 5 }, { 3, 5 } }) do
		out[#out + 1] = { pips = words.total, badges = extra[1], events = extra[2], nextChars = #words.nextLine }
	end
	return out
end

table.insert(tests, { name = "NightPopup: the layout fits every window, nothing overlaps, buttons are 44 px or more, one pip per Night", fn = function()
	local P = require(Engine.NightPopupLayout)
	for _, sz in ipairs(POPUP_SIZES) do
		local w, h = sz[1], sz[2]
		for n = 1, 8 do
			for _, spec in ipairs(popupSpecs(n)) do
				local tag = w .. "x" .. h .. " night " .. n .. " badges " .. spec.badges .. " events " .. spec.events
				local L = P.layout(w, h, spec)
				local pn = L.panel
				ok(pn.x >= P.MARGIN and pn.y >= P.MARGIN and pn.x + pn.w <= w - P.MARGIN and pn.y + pn.h <= h - P.MARGIN, "panel on screen " .. tag)
				local parts = { { "band", L.band }, { "icon", L.icon }, { "title", L.title }, { "place", L.place }, { "next", L.nextLine }, { "open", L.buttons.open }, { "close", L.buttons.close } }
				if L.extras then parts[#parts + 1] = { "extras", L.extras } end
				for i, r in ipairs(L.pips) do parts[#parts + 1] = { "pip" .. i, r } end
				eq(#L.pips, 8, "one pip per Night " .. tag)
				for _, a in ipairs(parts) do
					ok(a[2].x >= 0 and a[2].y >= 0 and a[2].x + a[2].w <= pn.w and a[2].y + a[2].h <= pn.h, a[1] .. " inside the panel " .. tag)
				end
				for i = 1, #parts do
					for j = i + 1, #parts do
						ok(not P.overlaps(parts[i][2], parts[j][2]), parts[i][1] .. " overlaps " .. parts[j][1] .. " " .. tag)
					end
				end
				ok(L.buttons.open.h >= 44 and L.buttons.close.h >= 44 and L.buttons.open.w >= 44 and L.buttons.close.w >= 44, "buttons are 44 px or more " .. tag)
				ok(L.icon.w == L.icon.h and L.icon.w >= 56, "the stop picture is round and big enough " .. tag)
				if spec.events > 0 or spec.badges > 0 then ok(L.extras ~= nil and L.extras.h >= 44, "the notes and event plates keep a 44 px window " .. tag) end
			end
		end
	end
	local wide = P.layout(390, 844, { pips = 8, nextChars = 36 })
	eq(wide.panel.w, 366, "a phone popup is the window minus the margins")
	ok(P.layout(1920, 1080, { pips = 8, nextChars = 36 }).panel.w == P.MAX_W, "a big window keeps the panel at its max width")
end })

table.insert(tests, { name = "NightPopup: the words are plain and kind, Night 3 of 8 and one friendly line", fn = function()
	local R = require(Engine.MapStripRules)
	local w = R.friendly({ night = 3, nightCap = 8 })
	eq(w.nightLine, "Night 3 of 8", "big words")
	eq(w.nextLine, "Next: the Night Market, 1 Night away", "one friendly line")
	eq(R.friendly({ night = 2, nightCap = 8 }).nextLine, "Next: the Night Market, 2 Nights away", "plural")
	eq(R.friendly({ night = 4, nightCap = 8 }).nextLine, "The Night Market is open tonight", "an event Night")
	eq(R.friendly({ night = 3, nightCap = 999 }).nightLine, "Night 3", "an endless road has no total")
	ok(R.friendly({ night = 3, nightCap = 999 }).total == nil, "so no pips")
	for n = 1, 12 do
		local f = R.friendly({ night = n, nightCap = 8 })
		for _, line in ipairs({ f.nightLine, f.place, f.nextLine }) do
			ok(not line:find("\226\128\148", 1, true), "no em dash")
			ok(not line:lower():find("journey", 1, true) and not line:lower():find("balatro", 1, true), "plain words")
		end
	end
end })

table.insert(tests, { name = "NightPopup: the client file dims the live game, has no stripes, wears the parchment, band and pips, and uses the shared pop motion", fn = function()
	local src = readFile("src/Client/NightPopup.lua")
	if not src then return end
	ok(src:find("local DIM = 0.45", 1, true) and src:find("BackgroundTransparency = DIM", 1, true), "the backdrop is plain black at 45 percent")
	ok(src:find("gateOnly(backdrop)", 1, true) and not src:find("ModalStage%.mount"), "a gate only modal: no painted stage and no map desk stripes")
	ok(not src:find("Strip%d") and not src:find("decor", 1, true), "no striped decor")
	ok(src:find("TitleBand", 1, true) and src:find("UIStroke", 1, true) and src:find("PARCHMENT", 1, true), "parchment panel, gold frame, set title band")
	ok(src:find("PopMotion.plan(", 1, true) and src:find("OverlayManager", 1, true) and src:find("reduceShake", 1, true), "pops in with the shared plan: instant on a switch and in Calm")
	ok(src:find("Open the Map", 1, true) and src:find('"Close"', 1, true) and src:find("primaryButton", 1, true), "Open the Map (primary) and Close")
	ok(src:find("This Night", 1, true) and src:find("NightPips", 1, true) and src:find("Glow", 1, true), "title and the glowing night pips")
	ok(not src:find("\226\128\148", 1, true), "no em dash")
	for size in src:gmatch("TextSize = (%d+)") do ok(tonumber(size) >= 15, "text 15 px or larger, found " .. size) end
	local lay = readFile("src/Shared/Engine/NightPopupLayout.lua")
	for size in lay:gmatch("%a+ = (%d+)[,%s]") do end
	for _, v in pairs(require(Engine.NightPopupLayout).TEXT) do ok(v >= 15, "layout text sizes are 15 px or larger") end
	local strip = readFile("src/Client/MapStrip.lua")
	ok(not strip:find("ModalStage.mount", 1, true) and not strip:find("winBody", 1, true), "the old brown box with the striped stage is gone")
end })

return tests
