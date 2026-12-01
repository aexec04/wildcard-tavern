--[[
	Shared/Tests/RoundCardTests.lua
	The Round Select card foot (player report: "picking the blinds is filled with crap, and when I hover, parts toward the bottom go behind the
	background"). Two kinds of check, both from what the live screen uses:
	  1. Engine/RoundSelectLayout rects at 390x844, 844x390, 1280x720 and 1920x1080: every foot row and the ribbon and stamp stay inside the card,
	     nothing overlaps, taps are 44 px, and the hovered (grown) card stays on screen, inside the row, clear of the Daily strip.
	  2. The REAL Client/RoundSelect built on the fake Roblox: at most one bordered box per card (its outer stroke), the ribbon is inside the card,
	     the live rows sit where the layout says, and the hover lift is 1.03 at most and none in Calm mode (the real Client/RoundSelectFX).
	Registered by one line in EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local L = require(Engine.RoundSelectLayout)
local D = require(Engine.DailyStrip)
local CardFit = require(Engine.CardFit)

local tests = {}
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end
local function hit(a, b) return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01 end
local function inside(r, p) return r.x >= p.x - 0.01 and r.y >= p.y - 0.01 and r.x + r.w <= p.x + p.w + 0.01 and r.y + r.h <= p.y + p.h + 0.01 end

local SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }
local HEADROOM = 10 -- Client/RoundSelectScroll.HEADROOM: the row stands this far above the cards

tests[#tests + 1] = { name = "Round Select card foot: rows, ribbon and stamp inside the card, no overlaps, 44 px taps, at 390x844, 844x390, 1280x720 and 1920x1080", fn = function()
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		for _, hasSkip in ipairs({ true, false }) do
			local r = L.rects(w, h, hasSkip)
			for i, c in ipairs(r.cards) do
				local tag = "card " .. i .. " at " .. w .. "x" .. h
				local parts = { { "select", c.select }, { "target", c.target }, { "name", c.name }, { "ribbon", c.ribbon }, { "stamp", c.stamp } }
				if c.skip then parts[#parts + 1] = { "skip", c.skip } end
				if c.rule then parts[#parts + 1] = { "rule", c.rule } end
				ok((i == 3) == (c.rule ~= nil), "only the Boss card has a rule row, " .. tag)
				for _, p in ipairs(parts) do
					ok(inside(p[2], c.panel), p[1] .. " is fully inside the card (nothing clipped), " .. tag)
				end
				for a = 1, #parts do
					for b = a + 1, #parts do
						ok(not hit(parts[a][2], parts[b][2]), parts[a][1] .. " and " .. parts[b][1] .. " do not overlap, " .. tag)
					end
				end
				ok(c.select.h >= 43.99 and c.select.w >= 43.99, "Select is a 44 px target, " .. tag)
				if c.skip then ok(c.skip.h >= 43.99, "Skip is a 44 px target, " .. tag) end
				ok(c.ribbon.y >= c.panel.y and c.ribbon.y + c.ribbon.h <= c.panel.y + c.panel.h, "the ribbon is whole inside the card, " .. tag)
				ok(c.stackTop >= c.ribbon.y + c.ribbon.h - 0.01, "the foot starts under the ribbon, " .. tag)
				ok(c.stamp.x >= c.ribbon.x + c.ribbon.w, "the stamp stands right of the ribbon, " .. tag)
			end
		end
	end
end }

tests[#tests + 1] = { name = "Round Select hover: the grown card (1.03) stays on screen, inside its row (not clipped) and off the Daily strip, at the four sizes", fn = function()
	ok(L.HOVER_FX <= 1.03, "the hover lift is 1.03 at most")
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		local m = L.metrics(w, h)
		local r = L.rects(w, h, true)
		local strip = D.rect(w, h)
		for i, c in ipairs(r.cards) do
			local tag = "card " .. i .. " at " .. w .. "x" .. h
			local g = L.grown(c.panel, L.HOVER_FX)
			local dx = m.scrolls and L.scrollTo(w, h, i) or 0 -- a swiping row: the card is scrolled into view first
			ok(g.x - dx >= 0 and g.x - dx + g.w <= w, "hovered card inside the width, " .. tag)
			ok(g.y >= 0 and g.y + g.h <= h, "hovered card inside the height, " .. tag)
			ok(g.y >= m.rowTop - HEADROOM, "hovered top stays inside the row's headroom (no clip), " .. tag)
			ok(g.y + g.h <= h - m.rowBottom + 0.01, "hovered bottom stays inside the row (no clip behind the strip), " .. tag)
			if not (m.compact and h < L.PHONE_BELOW) then
				local shifted = { x = g.x - dx, y = g.y, w = g.w, h = g.h }
				ok(not hit(shifted, strip), "hovered card clear of the Daily strip, " .. tag)
			end
			for _, k in ipairs({ "select", "skip", "target", "name" }) do
				ok(inside(L.grown(c[k], L.HOVER_FX), L.grown(c.panel, L.HOVER_FX)), k .. " stays inside the hovered card, " .. tag)
			end
		end
	end
end }

-- the real Client/RoundSelect on the fake Roblox
local function buildScreen(size, state)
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
		addTooltip = noop, BossRounds = require(Engine.BossRounds), RunStateEngine = require(Engine.RunState), SelectRoundRemote = { FireServer = noop },
		SkipRoundRemote = { FireServer = noop }, showRoundReward = noop, showUnlockPopup = noop, showWarning = noop, getLatestState = function() return nil end })
	rs.rebuildRoundSelect(state, "shop")
	rs.roundSelectFrame.Visible = true
	FakeGui.layout(gui, size[1], size[2])
	return rs, FakeGui
end

local function rectOf(i) return { x = i.AbsolutePosition.X, y = i.AbsolutePosition.Y, w = i.AbsoluteSize.X, h = i.AbsoluteSize.Y } end
local function shown(i, stop)
	local p = i
	while p and p ~= stop do
		if p.Visible == false then return false end
		p = p.Parent
	end
	return true
end

tests[#tests + 1] = { name = "Round Select live cards: at most one bordered box per card, the ribbon whole inside, foot rows where the layout says, no overlaps, 15 px text, at the four sizes", fn = function()
	if not (io and io.open) then return end
	local Tags = require(Engine.Tags)
	local boss
	for _, b in ipairs(require(Engine.BossRounds).Definitions or {}) do
		if not boss or #(b.description or "") > #(boss.description or "") then boss = b end
	end
	for _, sz in ipairs(SIZES) do
		for _, round in ipairs({ 1, 2, 3 }) do -- the current card moves: cleared and locked cards both get checked
			local state = { phase = "roundSelect", night = 3, round = round, tips = 14, nightCap = 8, canSkipRound = round < 3, roundTargets = { 1001, 1500, 2200 },
				nightBossModifier = boss, currentRoundSkipTag = Tags.getById("sale_day") }
			local rs, FakeGui = buildScreen(sz, state)
			local frame = rs.roundSelectFrame
			local w, h = sz[1], sz[2]
			for i = 1, 3 do
				local panel
				for _, d in ipairs(frame:GetDescendants()) do if d.Name == "RoundPanel" .. i then panel = d end end
				ok(panel ~= nil, "card " .. i .. " exists")
				local tag = "card " .. i .. " (round " .. round .. ") at " .. w .. "x" .. h
				local pr = rectOf(panel)
				local o = L.offsets(i == 3)
				local boxes, texts = 0, {}
				for _, d in ipairs(panel:GetDescendants()) do
					local cls = d.ClassName
					if (cls == "Frame" or cls == "TextLabel" or cls == "ImageLabel") and d:FindFirstChildOfClass("UIStroke") then boxes = boxes + 1 end
					ok(d.Name ~= "PlateEdge", "no plate border, " .. tag)
					if (cls == "TextLabel" or cls == "TextButton") and shown(d, frame) and tostring(d.Text) ~= "" and d.Name ~= "CardStamp" then
						ok(d.TextSize >= 15, d.Name .. " text is 15 px or more, " .. tag)
						ok(not tostring(d.Text):find("\226\128\148"), "no em dash, " .. tag)
						if d.Name ~= "TargetLabel" or true then texts[#texts + 1] = d end
					end
				end
				ok(boxes <= 1, "at most one bordered box on the card, got " .. boxes .. ", " .. tag)
				local live = {}
				for _, name in ipairs({ "StatusChip", "CardStamp", "RoomLabel", "BossNameLabel", "BossLabel", "TargetLabel", "SelectButton", "SkipButton", "SkipReason", "WaitPlate" }) do
					for _, d in ipairs(panel:GetDescendants()) do
						if d.Name == name and shown(d, frame) then live[#live + 1] = { name = name, rect = rectOf(d), inst = d } end
					end
				end
				ok(#live >= 4, "the card draws its rows, " .. tag)
				for _, a in ipairs(live) do
					ok(inside(a.rect, pr), a.name .. " is inside the card, nothing clipped, " .. tag)
				end
				for a = 1, #live do
					for b = a + 1, #live do
						ok(not hit(live[a].rect, live[b].rect), live[a].name .. " and " .. live[b].name .. " do not overlap, " .. tag)
					end
				end
				for _, a in ipairs(live) do
					local want = ({ SelectButton = o.select, SkipButton = o.skip, SkipReason = o.skip, TargetLabel = o.target, RoomLabel = o.name, BossNameLabel = o.name, BossLabel = o.rule })[a.name]
					if want then
						ok(math.abs((pr.y + pr.h) - (a.rect.y + a.rect.h) - want.bottom) < 0.5 and math.abs(a.rect.h - want.h) < 0.5, a.name .. " sits on its layout row, " .. tag)
					end
					if a.name == "SelectButton" or a.name == "SkipButton" then ok(a.rect.h >= 44, a.name .. " is a 44 px target, " .. tag) end
					if a.name == "StatusChip" then ok(a.rect.y >= pr.y and a.rect.y + a.rect.h <= pr.y + pr.h, "the ribbon is whole inside the card, " .. tag) end
				end
			end
		end
	end
end }

tests[#tests + 1] = { name = "Round Select hover lift (real Client/RoundSelectFX): 1.03 at most on the current card, none on a locked card, none in Calm mode", fn = function()
	if not (io and io.open) then return end
	local FakeGui = require(script.Parent.FakeGui)
	local calm = false
	local stubs = { ClientSettings = { get = function(k) return k == "reduceShake" and calm or false end }, ModalStage = { blocks = function() return false end } }
	local env, st = FakeGui.env({ studio = true, stubs = stubs })
	local goals = {}
	st.services.TweenService.Create = function(_, inst, _, goal)
		return { Play = function() goals[#goals + 1] = { inst = inst, goal = goal } end, Cancel = function() end, Completed = FakeGui.signal() }
	end
	local FX = FakeGui.load("src/Client/RoundSelectFX.lua", env)
	local noop = function() end
	for _, kind in ipairs({ "current", "future" }) do
		for _, isCalm in ipairs({ false, true }) do
			calm = isCalm
			local frame = FakeGui.new("Frame")
			local fx = FX.new({ roundSelectFrame = frame, playClickSfx = noop, roundCorner = noop })
			local panel = FakeGui.new("Frame")
			local entry = { panel = panel, cardScale = FakeGui.new("UIScale"), sceneImage = FakeGui.new("ImageLabel"), statusChip = FakeGui.new("TextLabel"), tagLabel = FakeGui.new("TextLabel"),
				selectButton = FakeGui.new("TextButton"), skipButton = FakeGui.new("TextButton"), isBossRound = false }
			FakeGui.new("UIStroke").Parent = panel
			fx.addCard(entry)
			fx.setKind(entry, kind)
			goals = {}
			panel.MouseEnter:Fire()
			local lift
			for _, g in ipairs(goals) do if g.goal.Value ~= nil and g.inst.Name ~= "ZoomK" and g.inst.ClassName == "NumberValue" then lift = lift or g.goal.Value end end
			lift = lift or 1
			ok(lift <= 1.03 + 1e-9, kind .. " card lifts 1.03 at most, got " .. tostring(lift))
			if kind ~= "current" or isCalm then ok(lift == 1, kind .. (isCalm and " in Calm mode" or "") .. " does not lift, got " .. tostring(lift)) else ok(lift > 1, "the current card lifts a little") end
		end
	end
end }

return tests
