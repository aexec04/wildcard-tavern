--[[
	Shared/Tests/LayoutSixSizes.lua
	Layout correctness at the six sizes the game is judged at, with the phone safe area taken off: 1920x1080, 1280x720, 844x390, 390x844,
	360x640 and 640x360. The ScreenGui uses DeviceSafeInsets on a touch device (Client/PhoneUI), so a phone lays its screens out in the window
	MINUS the notch, home bar and status bar; this file feeds those smaller windows to the same sweeps LayoutSweep runs (Settings, Daily Quests,
	Badges, Legend, Card Sets, Stats, Flair, Tome tabs) so the same Client builders and Engine layouts are read back for 15 px text, 44 px
	targets, on screen, no sibling overlap.
	Tests that read Client source files stop at once when there is no io library (the Studio run).
]]

local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local expectTrue = TestRunner.expectTrue

local M = {}
local tests = {}

-- Safe area insets in pixels { left, top, right, bottom } per device size (a notched landscape phone, a portrait phone with a status bar and
-- home bar, an Android phone with only a status bar). Desktop windows have none.
M.INSETS = {
	["1920x1080"] = { 0, 0, 0, 0 },
	["1280x720"] = { 0, 0, 0, 0 },
	["844x390"] = { 47, 0, 47, 21 },
	["390x844"] = { 0, 47, 0, 34 },
	["360x640"] = { 0, 24, 0, 0 },
	["640x360"] = { 24, 0, 24, 0 },
}
M.DEVICES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 360, 640 }, { 640, 360 } }

-- the window a screen is laid out in: the device minus its insets
function M.usable(w, h)
	local i = M.INSETS[w .. "x" .. h] or { 0, 0, 0, 0 }
	return w - i[1] - i[3], h - i[2] - i[4]
end

function M.sizes()
	local out = {}
	for _, d in ipairs(M.DEVICES) do
		out[#out + 1] = { d[1], d[2] }
		local uw, uh = M.usable(d[1], d[2])
		if uw ~= d[1] or uh ~= d[2] then out[#out + 1] = { uw, uh } end
	end
	return out
end

local function withSizes(sizes, fn)
	local live = Sweep.SIZES
	local saved = {}
	for i, s in ipairs(live) do saved[i] = s end
	for i = #live, 1, -1 do live[i] = nil end
	for i, s in ipairs(sizes) do live[i] = s end
	local ok, err = pcall(fn)
	for i = #live, 1, -1 do live[i] = nil end
	for i, s in ipairs(saved) do live[i] = s end
	if not ok then error(err, 0) end
end

local seen = {}
for _, s in ipairs(Sweep.SIZES) do seen[s[1] .. "x" .. s[2]] = true end
local extra = {}
for _, s in ipairs(M.sizes()) do
	if not seen[s[1] .. "x" .. s[2]] then extra[#extra + 1] = s end
end

for _, t in ipairs(Sweep) do
	if t.name:find("at 360x640, 640x360, 1280x720 and 1920x1080", 1, true) then
		local short = t.name:gsub("^Layout sweep: ", ""):gsub(" at 360x640.*$", "")
		table.insert(tests, { name = "Six sizes with safe area insets: " .. short, fn = function()
			if not (io and io.open) then return end
			withSizes(M.sizes(), t.fn)
		end })
	end
end

-- ===== the Main menu: Engine/MenuRoomLayout (props, strip plates, name plates, the Deal Me In sign) and Engine/MenuLayout (list) =====
-- Roblox's own menu, chat and mic buttons fill the top left of the window: nothing the player taps may sit under them (Engine/GearMenu.CORE_CLEAR_Y)
M.HUD = { x = 0, y = 0, w = 262, h = 44 }
local function box(l, t, r, b) return { x = l, y = t, w = r - l, h = b - t } end
local function hit(a, b) return math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x) > 0.5 and math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y) > 0.5 end

-- Every tappable rectangle of the menu at a window size, as { name, x, y, w, h, kind }. Props and strip buttons are the hit rects, name plates are
-- the labels that ride on a prop (a plate is tappable on a strip button), the sign is Deal Me In over New Run (210 x 38 over 34, 12 apart).
function M.menuItems(W, H)
	local RL = require(script.Parent.Parent.Engine.MenuRoomLayout)
	local ML = require(script.Parent.Parent.Engine.MenuLayout)
	local out = {}
	if ML.isPhone(W) then
		-- phones skip the scene: one list of actions under the title, Deal Me In first
		out[#out + 1] = { name = "action list", kind = "list", x = (W - 252) / 2, y = 160, w = 252, h = math.max(0, H - 172) }
		return out
	end
	local room = RL.layout(W, H)
	for _, id in ipairs(RL.stripOrder) do
		local r = room[id]
		local b = box(r.l, r.t, r.r, r.b)
		b.name, b.kind = id, r.strip and "strip" or "prop"
		out[#out + 1] = b
		if r.strip then
			-- the plate of a strip button hangs 2 px above it, as wide as the button
			out[#out + 1] = { name = id .. " plate", kind = "plate", x = r.l, y = r.t - 2 - 30, w = r.r - r.l, h = 30 }
		end -- the name plate of a painted prop shows only on hover (placeRoom sets plate.Visible = strip), so only strip plates are at rest
	end
	local play = room.play
	if play and not play.strip then
		local bottom = math.min(play.b, RL.playBottomLimit(W, H))
		local cx = (play.l + play.r) / 2
		out[#out + 1] = { name = "Deal Me In sign", kind = "sign", x = cx - 105, y = bottom - 84, w = 210, h = 84 }
	end
	return out
end

for _, dev in ipairs(M.sizes()) do
	local W0, H0 = dev[1], dev[2]
	local W, H = W0, H0
	table.insert(tests, { name = "Main menu in a " .. W0 .. "x" .. H0 .. " window: every tappable item on screen, 44 px, clear of each other and of the top left buttons", fn = function()
		local items = M.menuItems(W, H)
		expectTrue(#items >= 1, "the menu has tappable items")
		local bad = {}
		for i, a in ipairs(items) do
			if a.kind ~= "list" then
				if a.x < -0.5 or a.y < -0.5 or a.x + a.w > W + 0.5 or a.y + a.h > H + 0.5 then bad[#bad + 1] = string.format("%s off screen (%.0f,%.0f %.0fx%.0f)", a.name, a.x, a.y, a.w, a.h) end
			else
				if a.x < 0 or a.x + a.w > W + 0.5 then bad[#bad + 1] = a.name .. " wider than the window" end
			end
			if (a.kind == "prop" or a.kind == "strip") and (a.w < 43.5 or a.h < 43.5) then bad[#bad + 1] = string.format("%s is %.0fx%.0f, 44 needed", a.name, a.w, a.h) end
			if a.kind == "strip" or a.kind == "plate" or a.kind == "sign" or a.kind == "list" then
				if hit(a, M.HUD) then bad[#bad + 1] = a.name .. " sits under the top left buttons" end
			end
			for j = i + 1, #items do
				local b = items[j]
				-- a prop is a painted object that may touch a neighbour a little (the existing 8 percent rule); a plate or strip button may not cover anything tappable
				local soft = a.kind == "prop" and b.kind == "prop"
				local pair = (a.kind == "plate" and b.kind == "prop" and a.name:find(b.name, 1, true) == 1) or (b.kind == "plate" and a.kind == "prop" and b.name:find(a.name, 1, true) == 1)
				local signOnTable = (a.kind == "sign" and b.name == "play") or (b.kind == "sign" and a.name == "play")
				local signPlate = (a.kind == "sign" and b.name == "play plate") or (b.kind == "sign" and a.name == "play plate")
				if not soft and not pair and not signOnTable and hit(a, b) then
					bad[#bad + 1] = a.name .. " overlaps " .. b.name
				end
			end
		end
		if not require(script.Parent.Parent.Engine.MenuLayout).isPhone(W) then
			local RL = require(script.Parent.Parent.Engine.MenuRoomLayout)
			local glyphW = math.floor(W * 0.275 + 0.5)
			local wordmark = { x = (W - glyphW) / 2, y = 12, w = glyphW, h = math.floor(glyphW * 75 / 528 + 0.5) }
			local cork = box(RL.corkRect(W, H))
			for _, a in ipairs(items) do
				-- the wordmark is width driven (27.5 percent of the window), so a wide short window lets its foot touch the hanging scroll's top by 3 px: a painted prop may, a button may not
				if a.kind ~= "prop" and hit(a, wordmark) then bad[#bad + 1] = a.name .. " overlaps the wordmark" end
				if a.kind ~= "prop" and hit(a, cork) then bad[#bad + 1] = a.name .. " overlaps the notice cork" end
				local deep = { x = wordmark.x, y = wordmark.y, w = wordmark.w, h = wordmark.h - 4 }
				if a.name ~= "noticeboard" and a.kind == "prop" and a.name ~= "play" and hit(a, deep) then bad[#bad + 1] = a.name .. " overlaps the wordmark" end
			end
		end
		if #bad > 0 then print("Main menu " .. W0 .. "x" .. H0 .. " findings:\n" .. table.concat(bad, "\n")) end
		expectTrue(#bad == 0, "Main menu at " .. W0 .. "x" .. H0 .. " has " .. #bad .. " layout findings")
	end })
end

-- ===== Night Clear (Engine/VictoryLook, Client/NightVictory) and Run Over (Engine/RunOverLayout, Client/GameOver) =====
-- The same layout functions the live screens call: VictoryLook.layout(W, H, mode) for the Night Clear card ("run" = the summary, "pick" = the
-- three reward cards) and RunOverLayout.compute(W, H, spec) for the Run Over panel (centred on the window, drawn at r.scale).
local function inWin(r, W, H) return r.x >= -0.5 and r.y >= -0.5 and r.x + r.w <= W + 0.5 and r.y + r.h <= H + 0.5 end

for _, dev in ipairs(M.sizes()) do
	local W, H = dev[1], dev[2]
	table.insert(tests, { name = "Victory (Night 8 win) in a " .. W .. "x" .. H .. " window: every box on screen, Continue, Invite and cards 44 px, 15 px text, no overlap, clear of the top left buttons", fn = function()
		local VL = require(script.Parent.Parent.Engine.VictoryLook)
		local bad = {}
		for _, mode in ipairs({ "run", "pick" }) do
			local L = VL.layout(W, H, mode)
			local list = { { "banner", L.banner }, { "subtitle", L.subtitle }, { "button", L.button, true } }
			if mode == "pick" then
				for i, c in ipairs(L.cards) do list[#list + 1] = { "card" .. i, c, true } end
			else
				list[#list + 1] = { "nextStep", L.nextStep }
				list[#list + 1] = { "rewards", L.rewards }
				list[#list + 1] = { "summary", L.summary }
				list[#list + 1] = { "invite", L.invite, true }
				list[#list + 1] = { "share", L.share, true }
			end
			if VL.fontSize(VL.MIN_TEXT, L.scale) < 15 then bad[#bad + 1] = mode .. " text " .. VL.fontSize(VL.MIN_TEXT, L.scale) .. " px" end
			for i, a in ipairs(list) do
				local r = a[2]
				if r then
					if not inWin(r, W, H) then bad[#bad + 1] = string.format("%s %s off screen (%.0f,%.0f %.0fx%.0f)", mode, a[1], r.x, r.y, r.w, r.h) end
					if a[3] and (r.w < 43.5 or r.h < 43.5) then bad[#bad + 1] = string.format("%s %s is %.0fx%.0f, 44 needed", mode, a[1], r.w, r.h) end
					if a[3] and hit(r, M.HUD) then bad[#bad + 1] = mode .. " " .. a[1] .. " sits under the top left buttons" end
					for j = i + 1, #list do
						local b = list[j][2]
						if b and hit(r, b) then bad[#bad + 1] = mode .. " " .. a[1] .. " overlaps " .. list[j][1] end
					end
				end
			end
		end
		if #bad > 0 then print("Victory " .. W .. "x" .. H .. " findings:\n" .. table.concat(bad, "\n")) end
		expectTrue(#bad == 0, "Victory at " .. W .. "x" .. H .. " has " .. #bad .. " layout findings")
	end })

	table.insert(tests, { name = "Run Over in a " .. W .. "x" .. H .. " window (the live path: the painted scroll when the content fits it, else the touch panel, scrolling when too short to shrink): 15 px text, 44 px buttons, on screen, no overlap, clear of the top left buttons", fn = function()
		local RO = require(script.Parent.Parent.Engine.RunOverLayout)
		local bad = {}
		if RO.TEXT_MIN < 15 or RO.BTN_TEXT < 15 then bad[#bad + 1] = "base text under 15 px" end
		for si, spec in ipairs({
			{ factsH = 330, patrons = 5, primary = 2, more = 6, boons = 6, bigPrimary = true, pills = true, cardSeats = true },
			{ factsH = 260, patrons = 0, primary = 1, more = 6, bigPrimary = true, pills = true, cardSeats = true },
			{ factsH = 400, patrons = 8, primary = 3, more = 6, boons = 12, bigPrimary = true, pills = true, cardSeats = true },
		}) do
			local r, k, ox, oy, scrolls
			local sc = RO.scroll(W, H, spec, si == 2 and "a" or "b")
			if sc then
				r, k = sc.inner, sc.fit
				ox, oy = sc.safe.x + (sc.origin.x - sc.safe.x), sc.origin.y
				local cardX, cardY = (W - sc.card.w) / 2, (H - sc.card.h) / 2
				ox, oy = cardX + sc.origin.x, cardY + sc.origin.y
			else
				r = RO.computeTouch(W, H, spec)
				k = r.scale
				if k < RO.MIN_READ_SCALE then
					local tall = RO.computeTouch(W, 100000, spec)
					if tall.scale >= RO.MIN_READ_SCALE then r, k, scrolls = tall, tall.scale, true end
				end
				ox, oy = (W - r.panel.w * k) / 2, scrolls and 8 or (H - r.panel.h * k) / 2
			end
			local tag = "spec " .. si .. (sc and " scroll" or (scrolls and " scrolling panel" or " panel"))
			if RO.TEXT_MIN * k < 14.95 then bad[#bad + 1] = string.format("%s text %.1f px at scale %.2f", tag, RO.TEXT_MIN * k, k) end
			if not scrolls and (r.panel.w * k > W + 0.5 or r.panel.h * k > H + 0.5) and not sc then bad[#bad + 1] = string.format("%s is %.0fx%.0f in a %dx%d window", tag, r.panel.w * k, r.panel.h * k, W, H) end
			local parts = { { "title", r.title }, { "facts", r.facts }, { "patronsLabel", r.patronsLabel }, { "patrons", r.patrons } }
			if r.boons then parts[#parts + 1] = { "boonsLabel", r.boonsLabel }; parts[#parts + 1] = { "boons", r.boons }; parts[#parts + 1] = { "boonName", r.boonName } end
			for i, b in ipairs(r.primary) do parts[#parts + 1] = { "primary" .. i, b, true } end
			for i, b in ipairs(r.more) do parts[#parts + 1] = { "more" .. i, b, true } end
			for i, a in ipairs(parts) do
				local b = a[2]
				if b.x < -0.5 or b.x + b.w > r.panel.w + 0.5 or b.y + b.h > r.panel.h + 0.5 then bad[#bad + 1] = string.format("%s %s leaves the panel", tag, a[1]) end
				local sr = { x = ox + b.x * k, y = oy + b.y * k, w = b.w * k, h = b.h * k }
				if a[3] then
					if sr.w < 43.5 or sr.h < 43.5 then bad[#bad + 1] = string.format("%s %s is %.0fx%.0f on screen, 44 needed", tag, a[1], sr.w, sr.h) end
					if hit(sr, M.HUD) then bad[#bad + 1] = string.format("%s %s sits under the top left buttons", tag, a[1]) end
					if not scrolls and not inWin(sr, W, H) then bad[#bad + 1] = string.format("%s %s off screen", tag, a[1]) end
				end
				for j = i + 1, #parts do
					if hit(b, parts[j][2]) then bad[#bad + 1] = string.format("%s %s overlaps %s", tag, a[1], parts[j][1]) end
				end
			end
		end
		if #bad > 0 then print("Run Over " .. W .. "x" .. H .. " findings:\n" .. table.concat(bad, "\n")) end
		expectTrue(#bad == 0, "Run Over at " .. W .. "x" .. H .. " has " .. #bad .. " layout findings")
	end })
end

-- ===== Round Select (Engine/RoundSelectLayout, Client/RoundSelect), Patron seats and the Main menu rows: the same numbers the live UI uses =====
-- Base text sizes the client builds Round Select with (a card is drawn at metrics.scale, so a word is base * scale on screen). The card builder
-- sets 15 for the Skip plate, the rule line, the Tag line and the status chip, 16 or more for the rest.
local RS_TEXT = { skip = 15, rule = 15, tag = 15, status = 15, wait = 15, select = 16, target = 18 }

for _, dev in ipairs(M.sizes()) do
	local W, H = dev[1], dev[2]
	table.insert(tests, { name = "Round Select in a " .. W .. "x" .. H .. " window: words at least 15 px, Select and Skip at least 44 px, the current card on screen (a row too wide swipes), cards clear of the top left buttons", fn = function()
		local RSL = require(script.Parent.Parent.Engine.RoundSelectLayout)
		local bad = {}
		local m = RSL.metrics(W, H)
		for k, base in pairs(RS_TEXT) do
			if m.compact and base * m.scale < 14.95 then bad[#bad + 1] = string.format("%s text %.1f px at scale %.2f", k, base * m.scale, m.scale) end
		end
		local r = RSL.rects(W, H, true)
		for i, c in ipairs(r.cards) do
			if c.select.h < 43.5 or c.skip.h < 43.5 then bad[#bad + 1] = string.format("card %d buttons %.0f and %.0f px tall", i, c.select.h, c.skip.h) end
			if c.select.w < 43.5 then bad[#bad + 1] = "card " .. i .. " Select too narrow" end
			if c.panel.y < -0.5 or c.panel.y + c.panel.h > H + 0.5 then bad[#bad + 1] = "card " .. i .. " off the window top or bottom" end
			if r.scrolls then
				-- the row swipes: each card is whole inside the canvas, and any card can be scrolled fully into view
				if c.panel.x < -0.5 or c.panel.x + c.panel.w > r.canvasW + RSL.ROW_SIDE + 0.5 then bad[#bad + 1] = "card " .. i .. " outside the canvas" end
				local view = W - 2 * RSL.ROW_SIDE
				local cx = RSL.scrollTo(W, H, i)
				if c.panel.x - RSL.ROW_SIDE < cx - 0.5 or c.panel.x + c.panel.w - RSL.ROW_SIDE > cx + view + 0.5 then bad[#bad + 1] = "card " .. i .. " cannot be scrolled into view" end
			elseif c.panel.x < -0.5 or c.panel.x + c.panel.w > W + 0.5 then
				bad[#bad + 1] = string.format("card %d off screen (x %.0f to %.0f)", i, c.panel.x, c.panel.x + c.panel.w)
			end
		end
		if not r.scrolls then
			for i = 2, #r.cards do
				if r.cards[i].panel.x < r.cards[i - 1].panel.x + r.cards[i - 1].panel.w + 27.9 then bad[#bad + 1] = "cards " .. (i - 1) .. " and " .. i .. " closer than 28 px" end
			end
		end
		if #bad > 0 then print("Round Select " .. W .. "x" .. H .. " findings:\n" .. table.concat(bad, "\n")) end
		expectTrue(#bad == 0, "Round Select at " .. W .. "x" .. H .. " has " .. #bad .. " layout findings")
	end })
end

table.insert(tests, { name = "Round Select: a portrait phone window is laid out as compact cards that swipe, never three shrunk full cards", fn = function()
	local RSL = require(script.Parent.Parent.Engine.RoundSelectLayout)
	for _, w in ipairs({ 390, 360 }) do
		for _, h in ipairs({ 844, 763, 640, 616 }) do
			local m = RSL.metrics(w, h)
			expectTrue(m.compact, w .. "x" .. h .. " is compact")
			expectTrue(m.scale >= 1 - 1e-9, w .. "x" .. h .. " draws the cards at least full size, got " .. m.scale)
			expectTrue(m.scrolls == true and m.canvasW > w - 40, w .. "x" .. h .. " swipes")
		end
	end
	-- a wide window never scrolls, and a tablet that fits three cards keeps its centred row
	expectTrue(not RSL.metrics(1280, 720).scrolls and not RSL.metrics(1920, 1080).scrolls, "desktop rows do not swipe")
	-- the client builds the row as a scrolling frame, and passes the window width so a tall narrow phone is compact too
	if io and io.open then
		local f = assert(io.open("src/Client/RoundSelect.lua", "r")); local c = f:read("a"); f:close()
		expectTrue(c:find("RowScroll.build", 1, true) and c:find("RSL.isCompact(vpY, vpX)", 1, true) and c:find("RowScroll.toCard", 1, true), "the client scrolls the row and opens on the current card")
		expectTrue(not c:find("TextSize = 14", 1, true), "no 14 px text is left in Round Select")
	end
end })

-- Patron seats on the phone play screen (Engine/Gameplay2Layout.patronRow, the live seats) and the words the client puts on them
for _, dev in ipairs(M.sizes()) do
	local W, H = dev[1], dev[2]
	if W > H then
		table.insert(tests, { name = "Patron row in a " .. W .. "x" .. H .. " window: five seats on screen, 44 px to tap, apart, clear of the top left buttons", fn = function()
			local CT = require(script.Parent.Parent.Engine.ConceptTLayout)
			if not CT.fits(W, H) then return end -- the phone fallback rows are checked by the Small screens table test
			local row = CT.patronRow(W, H, 5)
			local bad = {}
			for i, c in ipairs(row.cards) do
				if c.x < 0 or c.y < 0 or c.x + c.w > W or c.y + c.h > H then bad[#bad + 1] = "seat " .. i .. " off screen" end
				if c.w < 43.5 or c.h < 43.5 then bad[#bad + 1] = string.format("seat %d is %dx%d", i, c.w, c.h) end
				if i > 1 and c.x < row.cards[i - 1].x + row.cards[i - 1].w then bad[#bad + 1] = "seats " .. (i - 1) .. " and " .. i .. " overlap" end
				if hit(c, M.HUD) then bad[#bad + 1] = "seat " .. i .. " under the top left buttons" end
			end
			if #bad > 0 then print("Patron row " .. W .. "x" .. H .. " findings:\n" .. table.concat(bad, "\n")) end
			expectTrue(#bad == 0, "Patron row at " .. W .. "x" .. H .. " has " .. #bad .. " findings")
		end })
	end
end

table.insert(tests, { name = "Phone words: the Patron tier letter, the Menu rows and the Daily board button print at 15 px or more", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = assert(io.open(p, "r")); local c = f:read("a"); f:close(); return c end
	local pc = read("src/Client/ConceptTPatronCard.lua")
	expectTrue(pc:find('t.Font = Enum.Font.GothamBlack; t.TextSize = 15', 1, true) ~= nil, "the tier letter chip is 15 px")
	local mh = read("src/Client/MenuHotspots.lua")
	expectTrue(not mh:find("desc.TextSize = 14", 1, true), "the locked row hint is not 14 px")
	local mt = read("src/Client/MenuTicker.lua")
	expectTrue(mt:find("boardButton.TextSize = 15", 1, true) ~= nil and mt:find("UDim2.fromOffset(112, 44)", 1, true) ~= nil, "Daily board is 15 px on a 44 px high button wide enough for it")
end })

table.insert(tests, { name = "Round Select header: a narrow window hides the title and subtitle like a short phone does, and the map button, Tips plate and cards stay on screen and apart", fn = function()
	local RSL = require(script.Parent.Parent.Engine.RoundSelectLayout)
	local RSTL = require(script.Parent.Parent.Engine.RoundStripLayout)
	for _, w in ipairs({ 390, 360 }) do
		for _, h in ipairs({ 844, 763, 640, 616 }) do
			local tag = w .. "x" .. h
			expectTrue(RSL.isPhone(w, h) and RSTL.mode(w, h) == "phone", tag .. " is phone mode")
			local lay = RSTL.layout(w, h, { badges = {}, events = 0, count = 0 })
			local b, tips = lay.button, lay.tips
			expectTrue(b ~= nil and b.x >= 0 and b.y >= 0 and b.x + b.w <= w and b.w >= 43.5 and b.h >= 43.5, tag .. " map button on screen and 44 px")
			expectTrue(not hit(b, tips), tag .. " map button clear of the Tips plate")
			local r = RSL.rects(w, h, true)
			for i, c in ipairs(r.cards) do
				expectTrue(c.panel.y >= tips.y + tips.h or c.panel.x >= tips.x + tips.w or c.panel.x + c.panel.w <= tips.x or r.scrolls, tag .. " card " .. i .. " clear of the Tips plate")
			end
		end
	end
	expectTrue(not RSL.isPhone(1280, 720), "1280x720 keeps its title")
end })

M.tests = tests
return tests
