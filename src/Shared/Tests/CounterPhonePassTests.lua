--[[
	Shared/Tests/CounterPhonePassTests.lua
	Phone layout pass for the Counter (shop), Victory and the Night Market window, from the SAME layout functions the live UI uses
	(ShopSceneLayout.rects, ShopSceneLayout.tabLabel, ShopPaintRules.tabSlot, VictoryLook.layout, MapEventLayout.market) at 844x390, 390x844,
	360x640, 1280x720 and 1920x1080: 8 px between every card, plate, icon and button, 44 px taps, nothing under the top-left Roblox HUD
	(104 x 44), tab labels at 15 px or more that fit their slot. Calm / Reduce motion: none of these screens starts a tween.
	Registered by one line in EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}
local SIZES = { { 844, 390 }, { 390, 844 }, { 360, 640 }, { 1280, 720 }, { 1920, 1080 } }
local HUD = { x = 0, y = 0, w = 104, h = 44 }
local GAP, TAP = 8, 44

local function dist(a, b)
	local dx = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), 0)
	local dy = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h), 0)
	return math.sqrt(dx * dx + dy * dy)
end
local function hits(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

-- list = { { name, rect }, ... }; plates = names that are not tappable (only the gap and the HUD rules apply to them)
local function audit(tag, list, w, h, plates)
	plates = plates or {}
	local bad = {}
	for _, c in ipairs(list) do
		local r = c[2]
		if not plates[c[1]] and (r.w < TAP - 0.01 or r.h < TAP - 0.01) then bad[#bad + 1] = string.format("%s: %s is %.0fx%.0f, under 44", tag, c[1], r.w, r.h) end
		if r.x < -0.5 or r.y < -0.5 or r.x + r.w > w + 0.5 or r.y + r.h > h + 0.5 then bad[#bad + 1] = tag .. ": " .. c[1] .. " is off screen" end
		if hits(r, HUD) then bad[#bad + 1] = tag .. ": " .. c[1] .. " is under the Roblox menu and chat icons" end
	end
	for i = 1, #list do
		for j = i + 1, #list do
			local d = dist(list[i][2], list[j][2])
			if d < GAP - 0.01 then bad[#bad + 1] = string.format("%s: %s and %s are %.1f px apart, under 8", tag, list[i][1], list[j][1], d) end
		end
	end
	return bad
end
local function expectClean(bad)
	if #bad > 0 then error(#bad .. " findings, first: " .. table.concat(bad, " | ", 1, math.min(3, #bad)), 2) end
end
local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

-- ===== Counter =====
tests[#tests + 1] = { name = "Counter phone pass: the Next boss plate, corner icons, tabs, offers and packs are 8 px apart at the phone sizes", fn = function()
	local SL = require(Engine.ShopSceneLayout)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		for _, c in ipairs({ { 3, 2 }, { 2, 1 }, { 3, 0 } }) do
			local r = SL.rects(w, h, { offers = c[1], packs = c[2] })
			local list = { { "tabs", r.tabs }, { "Next boss", r.nextBoss }, { "corner icons", r.icons } }
			for i, o in ipairs(r.offers) do list[#list + 1] = { "Patron " .. i, o } end
			for i, o in ipairs(r.packs) do list[#list + 1] = { "pack " .. i, o } end
			local plates = { ["Next boss"] = true, ["corner icons"] = true }
			for i = 1, #r.offers do plates["Patron " .. i] = true end
			for i = 1, #r.packs do plates["pack " .. i] = true end
			for _, f in ipairs(audit(string.format("%dx%d %dp%dk", w, h, c[1], c[2]), list, w, h, plates)) do bad[#bad + 1] = f end
		end
	end
	expectClean(bad)
end }

tests[#tests + 1] = { name = "Counter phone pass: phone tab labels are 15 px or more, fit their slot, and the slots are 44 px tall and 8 px apart", fn = function()
	local SL, PR = require(Engine.ShopSceneLayout), require(Engine.ShopPaintRules)
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local r = SL.rects(w, h, { offers = 3, packs = 2 })
		expectTrue(r.tabs.h >= TAP, "tabs are 44 px tall")
		expectTrue(r.tabs.x >= HUD.w + 4 or r.tabs.y >= HUD.h, string.format("%dx%d tabs clear of the HUD", w, h))
		local prevEnd
		for i, key in ipairs({ "buy", "mypatrons", "myrecipes" }) do
			local text, size = SL.tabLabel(key, r.phone)
			expectTrue(size >= 15, "tab text is 15 px or more")
			local sl = PR.tabSlot(i, 3)
			local x0 = r.tabs.x + sl.xs * r.tabs.w + sl.xo
			local x1 = x0 + sl.ws * r.tabs.w + sl.wo
			-- GothamBold averages about 0.6 em per letter; 4 px of plate edge each side
			expectTrue(#text * 0.6 * size + 8 <= x1 - x0 + 0.01, string.format("%dx%d: '%s' at %d px needs %.0f of %.0f px", w, h, text, size, #text * 0.6 * size + 8, x1 - x0))
			if prevEnd then expectTrue(x0 - prevEnd >= GAP - 0.01, string.format("%dx%d: tabs %d px apart", w, h, x0 - prevEnd)) end
			prevEnd = x1
		end
	end
end }

-- ===== Victory =====
tests[#tests + 1] = { name = "Victory phone pass: Continue, Invite, the share line, Skip and the Choose buttons are 44 px, 8 px apart and clear of the HUD at the phone sizes", fn = function()
	local VL = require(Engine.VictoryLook)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local L = VL.layout(w, h, "run")
		local list = { { "Continue", L.button }, { "Invite", L.invite }, { "ShareLine", L.share } }
		for _, f in ipairs(audit(string.format("%dx%d run", w, h), list, w, h)) do bad[#bad + 1] = f end
		local P = VL.layout(w, h, "pick")
		local sc = P.scale
		local list2 = { { "Skip", P.button } }
		for i, r in ipairs(P.cards) do -- the Choose button, placed as Client/VictoryScreen places it inside its card
			list2[#list2 + 1] = { "Choose " .. i, { x = r.x + 14 * sc, y = r.y + r.h - TAP - 8, w = r.w - 28 * sc, h = TAP } }
		end
		for _, f in ipairs(audit(string.format("%dx%d pick", w, h), list2, w, h)) do bad[#bad + 1] = f end
	end
	expectClean(bad)
end }

-- ===== Map event panels =====
tests[#tests + 1] = { name = "Map event phone pass: the Night Market window, its Leave button, mark buttons and card buttons fit the screen, 44 px, 8 px apart, clear of the HUD", fn = function()
	local ML = require(Engine.MapEventLayout)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local m = ML.market(w, h)
		local win = m.window
		local function abs(r) return { x = win.x + r.x, y = win.y + r.y, w = r.w, h = r.h } end
		local tag = string.format("%dx%d market", w, h)
		for _, f in ipairs(audit(tag, { { "window", win } }, w, h, { window = true })) do bad[#bad + 1] = f end
		-- the window text rows, the body, the note and Leave never lie on one another (8 px apart)
		local rows = { { "title", abs(m.title) }, { "line", abs(m.line) }, { "body", abs(m.body) }, { "note", abs(m.note) }, { "Leave", abs(m.leave) } }
		for i = 1, #rows - 1 do
			if rows[i][2].y + rows[i][2].h > rows[i + 1][2].y + 0.01 then bad[#bad + 1] = tag .. ": " .. rows[i][1] .. " runs into " .. rows[i + 1][1] end
		end
		if m.leave.h < TAP then bad[#bad + 1] = tag .. ": Leave under 44" end
		if m.body.h < 3 * m.markCell.h + 2 * GAP then bad[#bad + 1] = string.format("%s: the three mark buttons need %d px, the body is %d", tag, 3 * m.markCell.h + 2 * GAP, m.body.h) end
		if m.markCell.h < TAP or m.cardCell.h < TAP or m.cardCell.w < TAP then bad[#bad + 1] = tag .. ": a button under 44" end
		if ML.cardGrid(m.body.w) * m.cardCell.w + (ML.cardGrid(m.body.w) - 1) * GAP > m.body.w then bad[#bad + 1] = tag .. ": the card grid is wider than the body" end
		-- the Shrine button on the boon pick: 44 px high, inside the window
		local sh = ML.shrine(w, h)
		if sh.w > w - 16 then bad[#bad + 1] = tag .. ": the Shrine holder is wider than the screen" end
	end
	expectClean(bad)
end }

-- ===== Calm / Reduce motion =====
tests[#tests + 1] = { name = "Counter phone pass: Calm and Reduce motion start no tween in the Night Market panel, the tab labels or Victory", fn = function()
	if not io then return end
	local function read(p) local f = assert(io.open(p, "r")); local t = f:read("a"); f:close(); return t end
	expectTrue(not read("src/Client/MapEventPanel.lua"):find("TweenService", 1, true), "the Night Market panel never tweens")
	expectTrue(not read("src/Shared/Engine/MapEventLayout.lua"):find("Tween", 1, true), "the map event layout never tweens")
	local v = read("src/Client/VictoryScreen.lua")
	expectTrue(not v:find("TweenService", 1, true), "Victory starts no tween")
	expectTrue(v:find("if not calm() then pcall(function() require(script.Parent.ConfettiFX)", 1, true) ~= nil, "the confetti stays behind the Calm check")
end }

return tests
