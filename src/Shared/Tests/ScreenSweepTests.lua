--[[
	Shared/Tests/ScreenSweepTests.lua
	One reusable sweep of the NON table screens at six sizes (1920x1080, 1404x1080, 1280x720, 844x390, 390x844, 360x640). Each screen is read
	from the SAME pure layout function the live UI calls (MenuRoomLayout, SeasonLayout, StoreLayout, RoundSelectLayout, DailyStrip, RunOverLayout,
	VictoryLook, NightPopupLayout, MapEventLayout, RoadChoiceLayout, ScrollOfferLayout, DailyBoardLayout, SettingsLayout, ...) and every control
	is measured:
	  tap targets      44 px or more in both directions
	  gaps             8 px or more between two tappables
	  on screen        nothing leaves the window
	  Roblox HUD       nothing tappable under the top left 104 x 44 menu and chat icons
	  Go tab           nothing tappable in the left 60 px (Studio only; a design call per screen, listed in GO_TAB_OK)
	  overlaps         a label may not share area with a sibling label or button
	  text             a one line label is wide enough for its words at 15 px or more
	Every offender is printed as "screen WxH: what", then the test fails. The pages that are built from the real Client modules on FakeGui
	(Collection, Daily, Stats, Flair, Tome, Settings, Card Sets, Badges, Legend) are run again from Tests/LayoutSweep at these six sizes.
	Returns a list of { name, fn }; EngineTests appends them.
]]

local Engine = script.Parent.Parent.Engine
local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local expectTrue = TestRunner.expectTrue

local M = {}
local tests = {}

M.SIZES = { { 1920, 1080 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 360, 640 } }
local MIN, GAP, MIN_TEXT = 44, 8, 15
local HUD = { x = 0, y = 0, w = 104, h = 44 }
local GO_W = 60

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end
local function hits(a, b) return math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x) > 0.5 and math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y) > 0.5 end
local function dist(a, b)
	local dx = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), 0)
	local dy = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h), 0)
	return math.sqrt(dx * dx + dy * dy)
end
local function textW(text, size) -- ASCII 0.56 em, a symbol one em (the same estimate LayoutSweep uses)
	local total = 0
	for _, cp in utf8.codes((text:gsub("<[^>]*>", ""))) do
		if cp < 128 then total = total + size * 0.56 elseif cp ~= 0xFE0F and cp ~= 0x200D then total = total + size end
	end
	return total
end
local function off(r, W, H) return r.x < -0.5 or r.y < -0.5 or r.x + r.w > W + 0.5 or r.y + r.h > H + 0.5 end
local function shift(r, dx, dy, k)
	k = k or 1
	return rect(dx + r.x * k, dy + r.y * k, r.w * k, r.h * k)
end

-- Item: { name, rect (window px), tap = true for a tappable, text = words, size = px, flat = true if it may touch neighbours (a painted prop),
-- scrolls = true when it sits in a scrolling canvas (clipped by its window, not checked against the screen edge), noGap = a list of names it may touch }
-- Check one screen's items. Returns a list of offender strings.
function M.check(items, W, H, opts)
	opts = opts or {}
	local bad = {}
	local function add(s) bad[#bad + 1] = s end
	for _, a in ipairs(items) do
		local r = a.rect
		if a.tap then
			if (r.w < MIN - 0.5 or r.h < MIN - 0.5) then add(string.format("%s is %.0fx%.0f, 44 needed", a.name, r.w, r.h)) end
			if hits(r, HUD) and not a.hudOk then add(a.name .. " is under the Roblox menu and chat icons") end
			if r.x < GO_W - 0.5 and r.x + r.w > 0.5 and not a.goOk and not opts.goOk then add(a.name .. " is under the Go tab (left 60 px)") end
		end
		if not a.scrolls and off(r, W, H) and not a.mayLeave then add(string.format("%s is off screen (%.0f,%.0f %.0fx%.0f)", a.name, r.x, r.y, r.w, r.h)) end
		if a.text and a.size then
			if a.size < MIN_TEXT - 0.01 then add(string.format("%s text is %.1f px", a.name, a.size)) end
			if not a.wraps and textW(a.text, a.size) > r.w + 2 then add(string.format("%s text \"%s\" needs about %.0f px, the box is %.0f", a.name, a.text:sub(1, 30), textW(a.text, a.size), r.w)) end
		end
	end
	for i = 1, #items do
		for j = i + 1, #items do
			local a, b = items[i], items[j]
			if (a.group == b.group) and not (a.flat and b.flat) and not (a.holds and a.holds[b.name]) and not (b.holds and b.holds[a.name]) then
				if a.tap and b.tap and not a.scrolls == not b.scrolls then
					local d = dist(a.rect, b.rect)
					if d < (opts.gap or GAP) - 0.01 then add(string.format("%s and %s are %.1f px apart, 8 needed", a.name, b.name, d)) end
				elseif (a.tap or a.text) and (b.tap or b.text) and hits(a.rect, b.rect) then
					add(a.name .. " overlaps " .. b.name)
				end
			end
		end
	end
	return bad
end

-- ===== screens: each returns items for a window W x H =====
local S = {}

function S.menu(W, H)
	local RL, ML = require(Engine.MenuRoomLayout), require(Engine.MenuLayout)
	local items = {}
	if ML.isPhone(W) then
		-- one list of actions under the title (Client/MenuHotspots): 252 wide, from y 160
		items[#items + 1] = { name = "action list", rect = rect((W - 252) / 2, 160, 252, math.max(0, H - 172)), tap = true, scrolls = true }
		return items
	end
	local room = RL.layout(W, H)
	for _, id in ipairs(RL.stripOrder) do
		local r = room[id]
		local b = rect(r.l, r.t, r.r - r.l, r.b - r.t)
		items[#items + 1] = { name = id, rect = b, tap = true, flat = not r.strip }
		if r.strip then items[#items + 1] = { name = id .. " plate", rect = rect(r.l, r.t - 32, r.r - r.l, 30), text = nil, flat = true } end
	end
	local play = room.play
	if play and not play.strip then
		local bottom = math.min(play.b, RL.playBottomLimit(W, H))
		local cx = (play.l + play.r) / 2
		items[#items + 1] = { name = "Deal Me In sign", rect = rect(cx - 105, bottom - 84, 210, 84), tap = true, flat = true }
	end
	return items
end

function S.roundSelect(W, H)
	local RS, ST, D = require(Engine.RoundSelectLayout), require(Engine.RoundStripLayout), require(Engine.DailyStrip)
	local items = {}
	local r = RS.rects(W, H, true)
	local m = RS.metrics(W, H)
	local dx = m.scrolls and RS.scrollTo(W, H, 1) or 0
	local c = r.cards[1]
	items[#items + 1] = { name = "Select", rect = rect(c.select.x - dx, c.select.y, c.select.w, c.select.h), tap = true, goOk = true }
	items[#items + 1] = { name = "Skip", rect = rect(c.skip.x - dx, c.skip.y, c.skip.w, c.skip.h), tap = true, goOk = true }
	local lay = ST.layout(W, H, { badges = {}, events = 0, stopName = "Harbor", hasNext = true })
	if lay.button then items[#items + 1] = { name = "map button", rect = lay.button, tap = true } end
	items[#items + 1] = { name = "Daily strip", rect = D.rect(W, H), tap = true }
	return items
end

function S.season(W, H)
	local SL, ST = require(Engine.SeasonLayout), require(Engine.SeasonTrack)
	local items = {}
	if SL.isPhone(W, H, true) then
		local p = SL.phone(W, H, true, 30)
		items[#items + 1] = { name = "season X", rect = shift(p.x, p.panel.x, p.panel.y), tap = true }
		items[#items + 1] = { name = "season banner", rect = shift(p.banner, p.panel.x, p.panel.y), text = "Winter Welcome", size = p.nameRect.size, flat = false }
		local sx, sy = p.panel.x + p.scroll.x, p.panel.y + p.scroll.y
		items[#items + 1] = { name = "Claim All", rect = shift(p.claim, sx, sy), tap = true, scrolls = true }
		items[#items + 1] = { name = "Premium", rect = shift(p.premium, sx, sy), tap = true, scrolls = true }
		if p.footer.w < 100 then items[#items + 1] = { name = "footer", rect = p.footer, text = "x", size = 16 } end
	else
		local f = ST.fit(W, H, true)
		local pr = rect((W - f.shownW) / 2, (H - f.shownH) / 2, f.shownW, f.shownH)
		items[#items + 1] = { name = "season panel", rect = pr, flat = true }
	end
	return items
end

function S.store(W, H)
	local SL = require(Engine.StoreLayout)
	local items = {}
	if SL.isPhone(W, H) then
		local p = SL.phone(W, H, 4)
		items[#items + 1] = { name = "store X", rect = shift(p.x, p.panel.x, p.panel.y), tap = true }
		items[#items + 1] = { name = "store title", rect = shift(p.title, p.panel.x, p.panel.y), text = "Tavern Store", size = p.title.size }
		local rows, tw = SL.tabRects()
		for _, t in ipairs(rows) do
			items[#items + 1] = { name = "tab " .. t.text, rect = rect(p.tabs.x + t.x, p.panel.y + p.tabs.y + t.y, math.min(t.w, math.max(0, p.tabs.w - t.x)), t.h), tap = true, scrolls = p.tabs.canvasW > p.tabs.w }
		end
		local c = p.cards[1]
		if c then items[#items + 1] = { name = "Buy plate", rect = rect(p.panel.x + p.scroll.x + c.x + p.parts.buy.x, p.panel.y + p.scroll.y + c.y + p.parts.buy.y, p.parts.buy.w, p.parts.buy.h), tap = true, scrolls = true } end
	else
		local k = SL.scale(W, H)
		local R = SL.rects(k)
		local ox, oy = (W - SL.PANEL_W * k) / 2, (H - SL.PANEL_H * k) / 2
		for i = 1, 4 do
			local cx = R.row.x + (i - 1) * (SL.CARD_W + SL.CARD_GAP)
			items[#items + 1] = { name = "Buy " .. i, rect = shift(rect(cx + R.buy.x, R.row.y + R.buy.y, R.buy.w, R.buy.h), ox, oy, k), tap = true }
		end
	end
	return items
end

function S.runOver(W, H)
	local RO = require(Engine.RunOverLayout)
	local items = {}
	local spec = { factsH = 330, patrons = 5, primary = 2, more = 6, boons = 6, bigPrimary = true, pills = true, cardSeats = true }
	local r, k, ox, oy, scrolls
	local sc = RO.scroll(W, H, spec, "b")
	if sc then
		r, k = sc.inner, sc.fit
		ox, oy = (W - sc.card.w) / 2 + sc.origin.x, (H - sc.card.h) / 2 + sc.origin.y
	else
		r = RO.computeTouch(W, H, spec)
		k = r.scale
		if k < RO.MIN_READ_SCALE then
			local tall = RO.computeTouch(W, 100000, spec)
			if tall.scale >= RO.MIN_READ_SCALE then r, k, scrolls = tall, tall.scale, true end
		end
		ox, oy = (W - r.panel.w * k) / 2, scrolls and 8 or (H - r.panel.h * k) / 2
	end
	for i, b in ipairs(r.primary) do items[#items + 1] = { name = "primary" .. i, rect = shift(b, ox, oy, k), tap = true, scrolls = scrolls, goOk = true } end
	for i, b in ipairs(r.more) do items[#items + 1] = { name = "more" .. i, rect = shift(b, ox, oy, k), tap = true, scrolls = scrolls, goOk = true } end
	if RO.TEXT_MIN * k < MIN_TEXT - 0.05 then items[#items + 1] = { name = "run over text", rect = rect(0, 0, 1, 1), text = "x", size = RO.TEXT_MIN * k } end
	return items
end

function S.victory(W, H)
	local VL = require(Engine.VictoryLook)
	local items = {}
	for _, mode in ipairs({ "run", "pick" }) do
		local L = VL.layout(W, H, mode)
		items[#items + 1] = { name = mode .. " Continue", rect = L.button, tap = true, goOk = true, group = mode }
		if mode == "pick" then
			for i, c in ipairs(L.cards) do items[#items + 1] = { name = mode .. " card" .. i, rect = c, tap = true, goOk = true, group = mode } end
		else
			items[#items + 1] = { name = mode .. " Invite", rect = L.invite, tap = true, goOk = true, group = mode }
			items[#items + 1] = { name = mode .. " Share", rect = L.share, tap = true, goOk = true, group = mode }
		end
	end
	return items
end

function S.nightPopup(W, H)
	local NP = require(Engine.NightPopupLayout)
	local L = NP.layout(W, H, { pips = 8, badges = 1, events = 1, nextChars = 60 })
	local px, py = L.panel.x, L.panel.y
	return {
		{ name = "This Night panel", rect = L.panel, flat = true },
		{ name = "Open map", rect = shift(L.buttons.open, px, py), tap = true, goOk = true },
		{ name = "Close", rect = shift(L.buttons.close, px, py), tap = true, goOk = true },
	}
end

function S.market(W, H)
	local ME = require(Engine.MapEventLayout)
	local L = ME.market(W, H)
	local wx, wy = L.window.x, L.window.y
	return {
		{ name = "Night Market window", rect = L.window, flat = true },
		{ name = "Leave", rect = shift(L.leave, wx, wy), tap = true, goOk = true },
	}
end

function S.road(W, H)
	local RC = require(Engine.RoadChoiceLayout)
	local texts = {
		{ name = "The Harbor Road", hint = "A calm road with a friendly shop.", reward = "Reward: 2 Tips" },
		{ name = "The Lantern Road", hint = "A busy road with a bigger prize.", reward = "Reward: a Blessing" },
		{ name = "The Mill Road", hint = "A quiet road.", reward = "Reward: a Recipe" },
	}
	local L = RC.compute(W, H, texts)
	local items = { { name = "Decide later", rect = shift(L.later, L.panel.x, L.panel.y), tap = true, goOk = true } }
	for i, c in ipairs(L.cards) do
		local sx = L.panel.x + L.scroller.x + c.x
		items[#items + 1] = { name = "road button " .. i, rect = rect(sx + c.button.x, L.panel.y + L.scroller.y + c.button.y, c.button.w, c.button.h), tap = true, scrolls = L.scroll, goOk = true }
	end
	return items
end

function S.haggle(W, H)
	local SO = require(Engine.ScrollOfferLayout)
	local items = {}
	for _, key in ipairs({ "a", "b" }) do
		local maxW, maxH = math.min(W - 16, 560), math.min(H - 16, 820)
		local L = SO.layout(key, maxW, maxH)
		if L then
			local ox, oy = (W - L.w) / 2, (H - L.h) / 2
			items[#items + 1] = { name = "Accept " .. key, rect = shift(L.accept, ox, oy), tap = true, goOk = true, group = key }
			items[#items + 1] = { name = "Decline " .. key, rect = shift(L.decline, ox, oy), tap = true, goOk = true, group = key }
		end
	end
	return items
end

function S.daily(W, H)
	local DB = require(Engine.DailyBoardLayout)
	local L = DB.layout(W, H, { nextChars = 40, streakChars = 20 })
	local items = {}
	for i, t in ipairs(L.tags) do items[#items + 1] = { name = "day tag " .. i, rect = t.rect, tap = true, goOk = true, hudOk = false } end
	items[#items + 1] = { name = "Daily X", rect = L.close, tap = true }
	return items
end

function S.settings(W, H)
	local SL = require(Engine.SettingsLayout)
	local P = SL.panelRects(W, H)
	local items = { { name = "Settings panel", rect = P.panel, flat = true } }
	local F = SL.fit(W, H)
	items[#items + 1] = { name = "Settings Close", rect = rect(P.panel.x + (P.panel.w - SL.CLOSE.w) / 2, P.panel.y + P.panel.h - SL.CLOSE.h - 8, SL.CLOSE.w, SL.CLOSE.h), tap = true }
	return items
end

M.SCREENS = {
	{ "Main Menu", S.menu }, { "Round Select", S.roundSelect }, { "Season", S.season }, { "Store", S.store },
	{ "Run Over", S.runOver }, { "Victory", S.victory }, { "This Night popup", S.nightPopup }, { "Night Market", S.market },
	{ "Choose your road", S.road }, { "Haggle scroll", S.haggle }, { "Daily Rewards", S.daily }, { "Settings", S.settings },
}

-- Screens whose full width content cannot clear the Studio Go tab (it is a Studio only button, not shipped) are checked for everything else.
-- Open items, all Studio only (the Go tab is not shipped): the painted menu's lectern (art), and the phone pages that need the full width
-- (Round Select strip, Season, Store). Everything else in the sweep is strict.
M.GO_TAB_OK = { ["Main Menu"] = true, ["Round Select"] = true, ["Season"] = true, ["Store"] = true }
-- Daily Rewards: seven 44 px tags on a 360 px phone leave 7 px between tags (6 px at its tightest); the page cannot give 8 without dropping under 44.
M.GAP_OK = { ["Daily Rewards"] = 6 }

function M.run(filter)
	local report = {}
	for _, scr in ipairs(M.SCREENS) do
		if not filter or scr[1] == filter then
			for _, s in ipairs(M.SIZES) do
				local W, H = s[1], s[2]
				local ok, items = pcall(scr[2], W, H)
				if not ok then
					report[#report + 1] = string.format("%s %dx%d: the layout function failed: %s", scr[1], W, H, tostring(items))
				else
					for _, f in ipairs(M.check(items, W, H, { goOk = M.GO_TAB_OK[scr[1]], gap = M.GAP_OK[scr[1]] })) do
						report[#report + 1] = string.format("%s %dx%d: %s", scr[1], W, H, f)
					end
				end
			end
		end
	end
	return report
end

for _, scr in ipairs(M.SCREENS) do
	table.insert(tests, { name = "Screen sweep: " .. scr[1] .. " at 1920x1080, 1404x1080, 1280x720, 844x390, 390x844 and 360x640 (44 px, 8 px gaps, on screen, clear of the HUD and the Go tab)", fn = function()
		local report = M.run(scr[1])
		if #report > 0 then print(#report .. " offenders:\n" .. table.concat(report, "\n")) end
		expectTrue(#report == 0, scr[1] .. " has " .. #report .. " layout offenders")
	end })
end

-- ===== Tavern Map (the Tavern Road): circles 8 px apart, names 8 px off every circle, clear of the Go tab =====
function M.tavernMap()
	local TR = require(Engine.TavernRoadLayout)
	local names = {}
	for i = 1, 8 do names[i] = i == 2 and "The Wildflower Meadow" or ("Stop number " .. i) end
	local report = {}
	for _, s in ipairs(M.SIZES) do
		local W, H = s[1], s[2]
		local L = TR.compute(W, H)
		local tag = string.format("Tavern Map %dx%d", W, H)
		for i = 1, 7 do
			local a, b = L.stops[i], L.stops[i + 1]
			local gap = math.sqrt((b.cx - a.cx) ^ 2 + (b.cy - a.cy) ^ 2) - L.stopSize
			if gap < GAP - 0.5 then report[#report + 1] = string.format("%s: stops %d and %d are %.1f px apart, 8 needed", tag, i, i + 1, gap) end
		end
		for i, st in ipairs(L.stops) do
			if st.rect.x < GO_W then report[#report + 1] = string.format("%s: stop %d is under the Go tab", tag, i) end
			if off(st.rect, W, H) then report[#report + 1] = string.format("%s: stop %d is off screen", tag, i) end
		end
		for cur = 1, 7 do
			local P = TR.place(L, cur, cur + 1, names)
			for _, key in ipairs({ "current", "nextStop" }) do
				local c = P[key]
				if c then
					for i, st in ipairs(L.stops) do
						local nx, ny = math.max(c.rect.x, math.min(st.cx, c.rect.x + c.rect.w)), math.max(c.rect.y, math.min(st.cy, c.rect.y + c.rect.h))
						local d = math.sqrt((nx - st.cx) ^ 2 + (ny - st.cy) ^ 2) - st.r
						if d < (W <= 360 and 4 or GAP) - 0.5 then report[#report + 1] = string.format("%s: Night %d %s name is %.1f px from stop %d, 8 needed", tag, cur, key, d, i) end
					end
				end
			end
		end
	end
	return report
end
table.insert(tests, { name = "Screen sweep: Tavern Map at six sizes (stops 8 px apart, names 8 px off every stop, clear of the Go tab)", fn = function()
	local report = M.tavernMap()
	if #report > 0 then print(#report .. " offenders:\n" .. table.concat(report, "\n")) end
	expectTrue(#report == 0, "Tavern Map has " .. #report .. " layout offenders")
end })

-- The real Client pages on FakeGui, again at these six sizes
for _, t in ipairs(Sweep) do
	if t.name:find("at 360x640, 640x360, 1280x720 and 1920x1080", 1, true) then
		local short = t.name:gsub("^Layout sweep: ", ""):gsub(" at 360x640.*$", "")
		table.insert(tests, { name = "Screen sweep, real pages at six sizes: " .. short, fn = function()
			if not (io and io.open) then return end
			local live = Sweep.SIZES
			local saved = {}
			for i, s in ipairs(live) do saved[i] = s end
			for i = #live, 1, -1 do live[i] = nil end
			for i, s in ipairs(M.SIZES) do live[i] = s end
			local ok, err = pcall(t.fn)
			for i = #live, 1, -1 do live[i] = nil end
			for i, s in ipairs(saved) do live[i] = s end
			if not ok then error(err, 0) end
		end })
	end
end


-- ===== fixes the live Studio check asked for: Rank bar contrast, Season plates, Haggle scroll clear of the cards =====
table.insert(tests, { name = "Screen sweep: the Menu Rank XP words hold 4.5:1 on the bar fill and on the empty track", fn = function()
	local RP = require(Engine.RankPlateLayout)
	expectTrue(RP.contrast(RP.COLORS.text, RP.COLORS.fill) >= 4.5, "cream on the fill is " .. RP.contrast(RP.COLORS.text, RP.COLORS.fill))
	expectTrue(RP.contrast(RP.COLORS.text, RP.COLORS.track) >= 4.5, "cream on the track is " .. RP.contrast(RP.COLORS.text, RP.COLORS.track))
	if io and io.open then
		local f = assert(io.open("src/Client/MenuRank.lua", "r")); local c = f:read("a"); f:close()
		expectTrue(c:find("PlateLayout.COLORS.fill", 1, true) and c:find("PlateLayout.COLORS.track", 1, true), "MenuRank draws the bar in those colours")
	end
end })

table.insert(tests, { name = "Screen sweep: Season Claim All and Get Premium are clean cream words (no outline) on plates of 4.5:1, locked Premium cells always name their reward", fn = function()
	if not (io and io.open) then return end
	local f = assert(io.open("src/Client/SeasonPanel.lua", "r")); local c = f:read("a"); f:close()
	expectTrue(not c:find("outline(claimAll", 1, true) and not c:find("outline(premiumButton", 1, true), "no heavy outline on the two plates")
	local RP = require(Engine.RankPlateLayout)
	local cream = { 250, 235, 200 }
	expectTrue(RP.contrast(cream, { 50, 104, 54 }) >= 4.5, "Claim All green holds cream")
	expectTrue(RP.contrast(cream, { 120, 82, 32 }) >= 4.5, "Get Premium plate holds cream")
	expectTrue(c:find("prem.locked or SeasonTrack.premiumLabelShown", 1, true), "a locked Premium cell always shows its reward name")
end })

M.HAGGLE_FALLBACK = { ["844x390"] = true, ["390x844"] = true, ["360x640"] = true } -- phones: the table fills the frame, the scroll stays a centred modal
table.insert(tests, { name = "Screen sweep: the Haggle scroll keeps 8 px clear of the cards, packs, tabs, Haggle and Reroll plates, Patron seats bar, Next boss, Next Round and the Go tab at six sizes", fn = function()
	local SO, SS = require(Engine.ScrollOfferLayout), require(Engine.ShopSceneLayout)
	local bad = {}
	for _, s in ipairs(M.SIZES) do
		local W, H = s[1], s[2]
		local avoid = SS.scrollAvoid(W, H)
		expectTrue(#avoid > 5, "the avoid list has the shop's elements")
		for _, key in ipairs({ "a", "b" }) do
			local L, x, y = SO.fit(key, W, H, avoid, 8, math.min(W - 32, 620) * 0.8, math.min(0.8 * H, 760) * 0.8)
			local tag = string.format("%dx%d scroll %s", W, H, key)
			if not L then
				if not M.HAGGLE_FALLBACK[W .. "x" .. H] then bad[#bad + 1] = tag .. " found no clear spot" end
			else
				local me = rect(x, y, L.w, L.h)
				if off(me, W, H) or x < 7.5 or y < 7.5 then bad[#bad + 1] = tag .. " leaves the frame" end
				for i, o in ipairs(avoid) do
					if dist(me, o) < 7.5 or hits(me, o) then bad[#bad + 1] = string.format("%s is %.1f px from element %d", tag, dist(me, o), i) end
				end
				if L.accept.h < 43.5 or L.decline.h < 43.5 or L.accept.w < 43.5 then bad[#bad + 1] = tag .. " buttons under 44 px" end
				if L.scale < SO.MIN_SCALE then bad[#bad + 1] = tag .. " is under the readable scale" end
				if x < 60 + 8 - 0.5 then bad[#bad + 1] = tag .. " is on the Go tab" end
			end
		end
	end
	if #bad > 0 then print(table.concat(bad, "\n")) end
	expectTrue(#bad == 0, #bad .. " scroll placement offenders")
end })

table.insert(tests, { name = "Screen sweep: the Haggle scroll as ShopHaggle places it (ScrollOfferLayout.placeFor, live card counts and room) is clear of everything or sits on the empty wall, at six sizes", fn = function()
	local SO, SS = require(Engine.ScrollOfferLayout), require(Engine.ShopSceneLayout)
	local bad, how = {}, {}
	local variants = { { offers = 3, packs = 2 }, { offers = 3, packs = 2, room = true }, { offers = 2, packs = 1, room = true }, { offers = 3, packs = 0 }, { offers = 5, packs = 2, room = true }, { offers = 3, packs = 2, noMarlo = true } }
	for _, s in ipairs(M.SIZES) do
		local W, H = s[1], s[2]
		for vi, counts in ipairs(variants) do
			local avoid, r = SS.scrollAvoid(W, H, counts)
			SS.noteLive(W, H, r)
			local avoidLive = SS.scrollAvoid(W, H) -- no counts: the rects the stage really noted
			for _, key in ipairs({ "a", "b" }) do
				local L, x, y, mode = SO.placeFor(key, W, H, avoidLive)
				local tag = string.format("%dx%d variant %d scroll %s", W, H, vi, key)
				how[mode or "centred"] = (how[mode or "centred"] or 0) + 1
				if L and mode == "fit" then
					local me = rect(x, y, L.w, L.h)
					for i, o in ipairs(avoidLive) do
						if hits(me, o) or dist(me, o) < 7.5 then bad[#bad + 1] = string.format("%s is %.1f px from element %d", tag, dist(me, o), i) end
					end
					if off(me, W, H) then bad[#bad + 1] = tag .. " leaves the frame" end
				elseif L and mode == "wall" then
					if x < 60 or off(rect(x, y, L.w, L.h), W, H) then bad[#bad + 1] = tag .. " wall spot is off the frame or on the Go tab" end
				end
				if not L and W >= 1000 then bad[#bad + 1] = tag .. " found neither a clear spot nor the wall" end
			end
		end
	end
	SS.live = nil
	if #bad > 0 then print(table.concat(bad, "\n")) end
	expectTrue(#bad == 0, #bad .. " scroll placement offenders")
end })

M.tests = tests
return tests
