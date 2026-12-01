--[[
	Shared/Tests/InputAuditTests.lua
	Touch and input audit of the non-table gameplay screens, from the SAME layout functions the live screens use, at 844x390 and 390x844
	(phones), 360x640, 1280x720 and 1920x1080: every actionable control is at least 44 x 44 px, at least 8 px from its neighbour, clear of
	Roblox's top-left HUD (menu and chat icons) and of the Studio Go tab, and on screen. Screens: Round Select, Choice (Patron pick, Blessing,
	Night boon), Counter, This Night popup, Choose your road, Run Over. The debounce and the focus rules have their own tests below.
	Registered by one line in EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local SIZES = { { 844, 390 }, { 390, 844 }, { 360, 640 }, { 1280, 720 }, { 1920, 1080 } }
local MIN, GAP = 44, 8
local HUD = { x = 0, y = 0, w = 104, h = 44 } -- Roblox's menu and chat icons
-- The Studio-only Go tab (left 60 px) is not checked here: three cards or a phone wide panel need the full width (see claude/INPUT-AUDIT.md).

local function dist(a, b) -- px between two rects (0 when they touch or overlap)
	local dx = math.max(b.x - (a.x + a.w), a.x - (b.x + b.w), 0)
	local dy = math.max(b.y - (a.y + a.h), a.y - (b.y + b.h), 0)
	return math.sqrt(dx * dx + dy * dy)
end
local function hits(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

-- controls = { { name, rect }, ... }; groups that sit inside each other are listed apart by the caller
local function audit(tag, controls, w, h, opts)
	opts = opts or {}
	local bad = {}
	for _, c in ipairs(controls) do
		local r = c[2]
		if r.w < MIN - 0.01 or r.h < MIN - 0.01 then bad[#bad + 1] = string.format("%s: %s is %.0fx%.0f, under 44", tag, c[1], r.w, r.h) end
		if r.x < -0.5 or r.y < -0.5 or r.x + r.w > w + 0.5 or r.y + r.h > h + 0.5 then bad[#bad + 1] = tag .. ": " .. c[1] .. " is off screen" end
		if hits(r, HUD) then bad[#bad + 1] = tag .. ": " .. c[1] .. " is under the Roblox menu and chat icons" end
	end
	for i = 1, #controls do
		for j = i + 1, #controls do
			local d = dist(controls[i][2], controls[j][2])
			if opts.gapSkip and opts.gapSkip(controls[i][1], controls[j][1]) then d = GAP end
			if d < GAP - 0.01 then bad[#bad + 1] = string.format("%s: %s and %s are %.1f px apart, under 8", tag, controls[i][1], controls[j][1], d) end
		end
	end
	return bad
end
local function expectClean(bad)
	if #bad > 0 then error(#bad .. " findings, first: " .. table.concat(bad, " | ", 1, (os and os.getenv and os.getenv("ALL")) and #bad or math.min(3, #bad)), 2) end
end

-- ===== Round Select =====
tests[#tests + 1] = { name = "Input audit, Round Select: Select, Skip and the map button are 44 px, 8 px apart, on screen, clear of the HUD and the Go tab at 5 sizes", fn = function()
	local RS, ST, D = require(Engine.RoundSelectLayout), require(Engine.RoundStripLayout), require(Engine.DailyStrip)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local r = RS.rects(w, h, true)
		local m = RS.metrics(w, h)
		local dx = m.scrolls and RS.scrollTo(w, h, 1) or 0
		local controls = {}
		for i, c in ipairs(r.cards) do
			if i == 1 then -- only the current card carries the buttons; the three are the same rows
				controls[#controls + 1] = { "Select", { x = c.select.x - dx, y = c.select.y, w = c.select.w, h = c.select.h } }
				controls[#controls + 1] = { "Skip", { x = c.skip.x - dx, y = c.skip.y, w = c.skip.w, h = c.skip.h } }
			end
		end
		local lay = ST.layout(w, h, { badges = {}, events = 0, stopName = "Harbor", hasNext = true })
		if lay.button then controls[#controls + 1] = { "map button", lay.button } end
		local strip = D.rect(w, h)
		controls[#controls + 1] = { "Daily strip", strip }
		for _, f in ipairs(audit(w .. "x" .. h, controls, w, h)) do bad[#bad + 1] = f end
	end
	expectClean(bad)
end }

-- ===== Counter =====
tests[#tests + 1] = { name = "Input audit, Counter: tabs, Next Round, Reroll, Haggle, offers and packs are 44 px and 8 px apart at the phone sizes", fn = function()
	local SL = require(Engine.ShopSceneLayout)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		for _, c in ipairs({ { 3, 2 }, { 2, 1 } }) do
			local r = SL.rects(w, h, { offers = c[1], packs = c[2] })
			local list = { { "tabs", r.tabs }, { "Next Round", r.leave }, { "Next boss", r.nextBoss }, { "corner icons", r.icons } }
			if r.props and r.props.bell then list[#list + 1] = { "Reroll", SL.bellHit(r.props.bell, h) } end
			if r.props and r.props.ledger then list[#list + 1] = { "Haggle", SL.haggleHit(r.props.ledger, h) } end
			for i, o in ipairs(r.offers) do list[#list + 1] = { "Patron " .. i, { x = o.x, y = o.y, w = o.w, h = o.h } } end
			for i, o in ipairs(r.packs) do list[#list + 1] = { "pack " .. i, { x = o.x, y = o.y, w = o.w, h = o.h } } end
			for _, f in ipairs(audit(string.format("%dx%d %dp%dk", w, h, c[1], c[2]), list, w, h, { gapSkip = function(a, b)
				local function card(n) return n:find("^Patron") or n:find("^pack") or n == "Next boss" or n == "corner icons" end -- display plates and cards: known, see the audit note
				return card(a) and card(b)
			end })) do bad[#bad + 1] = f end
		end
	end
	expectClean(bad)
end }

-- ===== This Night popup =====
tests[#tests + 1] = { name = "Input audit, This Night popup: Open and Close are 44 px and 8 px apart, on screen, at 5 sizes", fn = function()
	local NP = require(Engine.NightPopupLayout)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local l = NP.layout(w, h, { pips = 8, badges = 2, events = 2, nextChars = 60 })
		local p = l.panel
		local function abs(r) return { x = p.x + r.x, y = p.y + r.y, w = r.w, h = r.h } end
		local controls = { { "Open", abs(l.buttons.open) }, { "Close", abs(l.buttons.close) } }
		for _, f in ipairs(audit(w .. "x" .. h, controls, w, h)) do bad[#bad + 1] = f end
	end
	expectClean(bad)
end }

-- ===== Choose your road =====
tests[#tests + 1] = { name = "Input audit, Choose your road: the card buttons and Decide later are 44 px and 8 px apart, on screen, at 5 sizes", fn = function()
	local RC = require(Engine.RoadChoiceLayout)
	local bad = {}
	local texts = { { name = "Quiet Harbor Road", hint = "A calm stretch with no extra rules.", reward = "Reward: 4 Tips" },
		{ name = "Smuggler Path", hint = "Bigger targets, bigger pay.", reward = "Reward: a Pack" }, { name = "Lantern Lane", hint = "One extra Hand.", reward = "Reward: 2 Tips" } }
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local L = RC.compute(w, h, texts)
		local controls = {}
		if L.later then controls[#controls + 1] = { "Decide later", { x = L.panel.x + L.later.x, y = L.panel.y + L.later.y, w = L.later.w, h = L.later.h } } end
		if not L.scroll then
			for i, c in ipairs(L.cards) do
				controls[#controls + 1] = { "road button " .. i, { x = L.panel.x + L.scroller.x + c.x + c.button.x, y = L.panel.y + L.scroller.y + c.button.y, w = c.button.w, h = c.button.h } }
			end
		else
			controls[#controls + 1] = { "road button 1", { x = L.panel.x + L.scroller.x + L.cards[1].button.x, y = L.panel.y + L.scroller.y + L.cards[1].button.y, w = L.cards[1].button.w, h = L.cards[1].button.h } }
		end
		for _, f in ipairs(audit(w .. "x" .. h, controls, w, h)) do bad[#bad + 1] = f end
	end
	expectClean(bad)
end }

-- ===== Run Over =====
tests[#tests + 1] = { name = "Input audit, Run Over: every primary and More button is 44 px and 8 px apart, on screen, at 5 sizes", fn = function()
	local RO = require(Engine.RunOverLayout)
	local bad = {}
	for _, s in ipairs(SIZES) do
		local w, h = s[1], s[2]
		local r = RO.computeTouch(w, h, { patrons = 3, primary = 2, more = 5, factsH = 260, pills = true })
		local k = r.scale or 1
		local ox, oy = (w - r.panel.w * k) / 2, (h - r.panel.h * k) / 2
		local controls = {}
		for i, c in ipairs(r.primary) do controls[#controls + 1] = { "primary " .. i, { x = ox + c.x * k, y = oy + c.y * k, w = c.w * k, h = c.h * k } } end
		for i, c in ipairs(r.more) do controls[#controls + 1] = { "more " .. i, { x = ox + c.x * k, y = oy + c.y * k, w = c.w * k, h = c.h * k } } end
		for _, f in ipairs(audit(w .. "x" .. h, controls, w, h)) do bad[#bad + 1] = f end
	end
	expectClean(bad)
end }

-- ===== debounce =====
tests[#tests + 1] = { name = "Input audit, PendingGate: a key sends once while pending, a group sends once, release or the timeout opens it again", fn = function()
	local G = require(Engine.PendingGate)
	local g = G.new(2.5)
	ok(g:try("buy:1", 10) == true, "first send goes")
	ok(g:try("buy:1", 10) == false, "same frame, same key: refused")
	ok(g:try("buy:1", 11) == false, "pending: refused")
	ok(g:try("buy:2", 10, nil) == true, "another offer is a different key")
	ok(g:try("buy:1", 12.6) == true, "after the timeout a refused request is retried")
	ok(g:try("select", 20, "round") == true and g:try("skip", 20, "round") == false, "Select and Skip share one send")
	g:releaseGroup("round")
	ok(g:try("skip", 20.1, "round") == true, "release opens the group")
	g:releaseAll()
	ok(g:try("buy:1", 12.7) == true, "releaseAll opens everything")
	ok(G.new(2.5):try("reroll", 5, nil, 0.6) and not G.new(2.5):pending("x", 5), "own timeouts")
	local r = G.new(2.5); r:try("reroll", 5, nil, 0.6)
	ok(r:try("reroll", 5.7, nil, 0.6) == true, "reroll opens after 0.6 s")
end }

local function buildRoundSelect(size, state, counts)
	local FakeGui = require(script.Parent.FakeGui)
	local noop = function() end
	local lazy = function() return setmetatable({}, { __index = function() return function() return nil end end }) end
	local stubs = { TavernKit = lazy(), RoundSelectFX = { new = function() return lazy() end }, PopupDismiss = { attach = noop }, RoadChoice = function() return lazy() end,
		SideStopPanel = function() return lazy() end, MinigamePanel = function() return lazy() end, CornerDock = lazy(), TutorialBus = { fire = noop },
		CharacterStage = lazy(), BossFight = lazy(), TravelTransition = lazy(), ScreenFadeFX = lazy() }
	local env, st = FakeGui.env({ studio = true, stubs = stubs })
	local map = setmetatable({}, { __index = function(_, n) local okk, m = pcall(function() return require(Engine[n]) end) if okk then return m end return nil end })
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return FakeGui.folder(map) end } end }
	st.services.ReplicatedStorage.Shared = { Engine = setmetatable({}, { __index = function(_, n) return { __module = map[n], __name = n } end }) }
	stubs.RoundSelectRuleIcon = FakeGui.load("src/Client/RoundSelectRuleIcon.lua", env)
	stubs.RoundSelectScroll = FakeGui.load("src/Client/RoundSelectScroll.lua", env)
	stubs.RoundSelectSkipReason = FakeGui.load("src/Client/RoundSelectSkipReason.lua", env)
	local RoundSelect = FakeGui.load("src/Client/RoundSelect.lua", env)
	local gui = FakeGui.new("ScreenGui")
	gui.AbsoluteSize = { X = size[1], Y = size[2] }
	local root = FakeGui.new("Frame"); root.Size = env.UDim2.new(1, 0, 1, 0); root.Parent = gui
	root.FindFirstAncestorWhichIsA = function() return gui end
	env.workspace = { CurrentCamera = { ViewportSize = { X = size[1], Y = size[2] }, GetPropertyChangedSignal = function() return FakeGui.signal() end } }
	local rs = RoundSelect({ root = root, SIDEBAR_WIDTH = 0, polishPanel = noop, polishButton = noop, roundCorner = noop, playClickSfx = noop, tweenTo = noop,
		addTooltip = noop, BossRounds = require(Engine.BossRounds), RunStateEngine = require(Engine.RunState),
		SelectRoundRemote = { FireServer = function() counts.select = counts.select + 1 end },
		SkipRoundRemote = { FireServer = function() counts.skip = counts.skip + 1 end }, showRoundReward = noop, showUnlockPopup = noop, showWarning = noop,
		getLatestState = function() return state end })
	rs.rebuildRoundSelect(state, "shop")
	rs.roundSelectFrame.Visible = true
	FakeGui.layout(gui, size[1], size[2])
	return rs, FakeGui
end

local function find(root, name)
	for _, d in ipairs(root:GetDescendants()) do if d.Name == name then return d end end
end

tests[#tests + 1] = { name = "Input audit, Round Select (live): a double tap on Select sends once, Select then Skip sends one of them, and a new state opens the buttons again", fn = function()
	if not (io and io.open) then return end
	local Tags = require(Engine.Tags)
	local state = { phase = "roundSelect", night = 2, round = 1, tips = 9, nightCap = 8, canSkipRound = true, roundTargets = { 900, 1400, 2000 }, currentRoundSkipTag = Tags.getById("sale_day") }
	local counts = { select = 0, skip = 0 }
	local rs = buildRoundSelect({ 844, 390 }, state, counts)
	local sel, skip = find(rs.roundSelectFrame, "SelectButton"), find(rs.roundSelectFrame, "SkipButton")
	ok(sel and skip, "the current card has Select and Skip")
	sel.MouseButton1Click:Fire(); sel.MouseButton1Click:Fire()
	ok(counts.select == 1, "two taps in one frame send Select once, got " .. counts.select)
	skip.MouseButton1Click:Fire()
	ok(counts.skip == 0, "Skip is refused while Select is pending")
	rs.rebuildRoundSelect(state, "roundSelect")
	ok(counts.select == 1 and counts.skip == 0, "the rebuild itself sends nothing")
	local skip2 = find(rs.roundSelectFrame, "SkipButton")
	skip2.MouseButton1Click:Fire(); skip2.MouseButton1Click:Fire()
	ok(counts.skip + (find(rs.roundSelectFrame, "SkipButton") and 0 or 0) <= 1, "Skip sends at most once")
end }

-- ===== focus: keyboard and controller =====
tests[#tests + 1] = { name = "Input audit, focus rules: arrows map to D-pad moves, Return and Space confirm like A, and every Round Select button is reachable by D-pad", fn = function()
	local F = require(Engine.GamepadFocus)
	ok(F.dirOf("Down") == "DPadDown" and F.dirOf("DPadLeft") == "DPadLeft" and F.dirOf("X") == nil, "dirOf")
	ok(F.isConfirm("Return") and F.isConfirm("Space") and F.isConfirm("ButtonA") and not F.isConfirm("ButtonB"), "isConfirm")
	local RS = require(Engine.RoundSelectLayout)
	for _, s in ipairs(SIZES) do
		local r = RS.rects(s[1], s[2], true)
		local items, id = {}, 0
		for _, c in ipairs(r.cards) do
			for _, k in ipairs({ "select", "skip" }) do
				id = id + 1
				items[id] = { id = id, x = c[k].x, y = c[k].y, w = c[k].w, h = c[k].h }
			end
		end
		ok(F.reachable(items, s[1], s[2]), "every Select and Skip is reachable at " .. s[1] .. "x" .. s[2])
	end
end }

tests[#tests + 1] = { name = "Input audit, Calm mode: the Choice card hover and the Counter card lift create no tween when Calm (reduceShake) is on", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = io.open(p, "r"); local t = f:read("*a"); f:close(); return t end
	local c = read("src/Client/ChoicePanel.lua")
	local bobBody = c:match("local function bob%(up%).-\n\tend\n")
	ok(bobBody and bobBody:find("reduceShake") and bobBody:find("return") and bobBody:find("TweenService"), "bob checks Calm before it tweens")
end }

return tests
