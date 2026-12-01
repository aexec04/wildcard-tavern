--[[
	Shared/Tests/SkipVisibleTests.lua
	Player report "I can't skip the current blind". Pure rules (Engine/SkipPlate.status, RunState.canSkipRound) plus the REAL Round Select
	screen built on the fake Roblox: the current card must show a Skip button or a short reason line in every state, at four window sizes.
	Registered by one line near the end of EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local RunState = require(Engine.RunState)
local SkipPlate = require(Engine.SkipPlate)
local RunEvents = require(Engine.RunEvents)
local Tags = require(Engine.Tags)

local tests = {}
local function eq(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

local function fresh() return RunState.new(nil, function(n) return n end) end

-- the fields the server pushes (init.server.lua pushState) that the card reads
local function pushed(state)
	return {
		phase = "roundSelect", night = state.night, round = state.round, tips = 14, nightCap = 8,
		canSkipRound = RunState.canSkipRound(state), roundActed = state.roundActed,
		currentRoundSkipTag = state.currentRoundSkipTag, isBossRound = RunState.isBossRound(state),
		roundScore = state.roundScore, config = { roundsPerNight = state.config.roundsPerNight }, roundTargets = { 300, 450, 700 },
	}
end

tests[#tests + 1] = { name = "SKIP: a Night event that changes your Discards or Hands does not hide Skip on an untouched round", fn = function()
	for _, eventId in ipairs({ "wandering_tailor", "gamblers_table", "lantern_stall" }) do
		for _, ev in ipairs(RunEvents.Definitions or RunEvents.events or {}) do
			if ev.id == eventId then
				for _, opt in ipairs(ev.options) do
					local s = fresh()
					s.tips = 50
					ok(RunState.canSkipRound(s), "fresh round skippable")
					local done = pcall(opt.resolve, s)
					if done then ok(RunState.canSkipRound(s), eventId .. "/" .. opt.id .. " left the round skippable") end
				end
			end
		end
	end
	local s = fresh()
	s.discardsRemaining = s.discardsRemaining + 1 -- Comp'd Discard or a cat: no roundStart bookkeeping
	ok(RunState.canSkipRound(s), "an extra Discard before any play keeps Skip")
	s.handsRemaining = s.handsRemaining + 1
	ok(RunState.canSkipRound(s), "an extra Hand before any play keeps Skip")
end }

tests[#tests + 1] = { name = "SKIP: once a Discard is used or a hand is played the round has started and Skip goes", fn = function()
	local s = fresh()
	RunState.discard(s, { 1 })
	ok(not RunState.canSkipRound(s), "a Discard started the round")
	local s2 = fresh()
	RunState.playHand(s2, { 1 })
	ok(not RunState.canSkipRound(s2), "a hand started the round")
end }

tests[#tests + 1] = { name = "SKIP: SkipPlate.status gives a Skip or a reason for every state, never both, never neither", fn = function()
	local s = fresh()
	local allowed, why = SkipPlate.status(pushed(s))
	ok(allowed and why == nil, "first card: Skip")
	local boss = pushed(s); boss.canSkipRound = false; boss.isBossRound = true; boss.currentRoundSkipTag = nil
	allowed, why = SkipPlate.status(boss)
	ok(not allowed and why == "Boss rounds cannot be skipped", "boss: its reason")
	local started = pushed(s); started.canSkipRound = false; started.roundActed = true
	allowed, why = SkipPlate.status(started)
	ok(not allowed and why == SkipPlate.REASON_STARTED, "started round: reason")
	local open = pushed(s); open.choice = { kind = "boon" }
	allowed, why = SkipPlate.status(open)
	ok(not allowed and why == SkipPlate.REASON_CHOICE, "open choice: reason")
	local noTag = pushed(s); noTag.canSkipRound = false; noTag.currentRoundSkipTag = nil
	allowed, why = SkipPlate.status(noTag)
	ok(not allowed and type(why) == "string" and why ~= "", "no Tag: reason")
	local bare = SkipPlate.status(nil)
	ok(bare == false, "no state: no Skip")
	for _, text in ipairs({ SkipPlate.REASON_BOSS, SkipPlate.REASON_STARTED, SkipPlate.REASON_CHOICE, SkipPlate.REASON_NO_TAG, SkipPlate.REASON_OTHER }) do
		ok(not text:find("\226\128\148") and not text:lower():find("balatro"), "reason text is plain: " .. text)
	end
end }

tests[#tests + 1] = { name = "SKIP: the server only skips a round that canSkipRound allows (Boss and started rounds are refused)", fn = function()
	local s = fresh()
	s.currentRoundSkipTag = Tags.getById("tip_jar")
	local tip = s.tips
	local _, res = RunState.skipRound(s)
	ok(s.round == 2, "skipping moved to round 2")
	local boss = fresh()
	boss.round = boss.config.roundsPerNight
	ok(not pcall(RunState.skipRound, boss), "a boss round cannot be skipped")
	local hit = fresh()
	RunState.playHand(hit, { 1 })
	ok(not pcall(RunState.skipRound, hit), "a started round cannot be skipped")
	ok(tip ~= nil)
end }

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }

local function visible(inst, stop)
	local i = inst
	while i and i ~= stop do
		if i.Visible == false then return false end
		i = i.Parent
	end
	return true
end

tests[#tests + 1] = { name = "SKIP: the live Round Select current card shows Skip or a reason in every state at four window sizes", fn = function()
	if not (io and io.open) then return end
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

	local function stateFor(label)
		local s = fresh()
		local p
		if label == "first card" then
			p = pushed(s)
		elseif label == "first card after a Discard event" then
			s.discardsRemaining = s.discardsRemaining + 1
			p = pushed(s)
		elseif label == "middle card" then
			s.round = 2; s.currentRoundSkipTag = Tags.getById("sale_day")
			p = pushed(s)
		elseif label == "boss card" then
			s.round = s.config.roundsPerNight; s.currentRoundSkipTag = nil
			p = pushed(s)
		elseif label == "after the road choice" then
			p = pushed(s); p.choice = nil
		elseif label == "road choice still open" then
			p = pushed(s); p.choice = { kind = "boon", options = {} }
		elseif label == "round already started" then
			p = pushed(s); p.canSkipRound = false; p.roundActed = true
		end
		p.currentRoundSkipTag = p.currentRoundSkipTag and { id = p.currentRoundSkipTag.id, name = p.currentRoundSkipTag.name, icon = p.currentRoundSkipTag.icon, description = p.currentRoundSkipTag.description } or nil
		return p
	end

	for _, size in ipairs(SIZES) do
		for _, label in ipairs({ "first card", "first card after a Discard event", "middle card", "boss card", "after the road choice", "road choice still open", "round already started" }) do
			local gui = FakeGui.new("ScreenGui")
			gui.AbsoluteSize = { X = size[1], Y = size[2] }
			local root = FakeGui.new("Frame"); root.Size = env.UDim2.new(1, 0, 1, 0); root.Parent = gui
			root.FindFirstAncestorWhichIsA = function() return gui end
			env.workspace = { CurrentCamera = { ViewportSize = { X = size[1], Y = size[2] }, GetPropertyChangedSignal = function() return FakeGui.signal() end } }
			local rs = RoundSelect({ root = root, SIDEBAR_WIDTH = 0, polishPanel = noop, polishButton = noop, roundCorner = noop, playClickSfx = noop, tweenTo = noop,
				addTooltip = noop, BossRounds = require(Engine.BossRounds), RunStateEngine = RunState, SelectRoundRemote = { FireServer = noop },
				SkipRoundRemote = { FireServer = noop }, showRoundReward = noop, showUnlockPopup = noop, showWarning = noop, getLatestState = function() return nil end })
			local state = stateFor(label)
			rs.rebuildRoundSelect(state, "shop")
			rs.roundSelectFrame.Visible = true
			FakeGui.layout(gui, size[1], size[2])
			local btn, reason, selects = 0, 0, 0
			local reasonText
			for _, d in ipairs(rs.roundSelectFrame:GetDescendants()) do
				if d.Name == "SkipButton" and visible(d, gui) then
					btn = btn + 1
					ok(tostring(d.Text):find("Skip for ", 1, true) and tostring(d.Text):find(state.currentRoundSkipTag.name, 1, true), label .. ": Skip names the Tag and what it gives: " .. tostring(d.Text))
					ok(d.AbsoluteSize.Y >= 44, label .. ": Skip is 44 px tall or more")
				elseif d.Name == "SkipReason" and visible(d, gui) then
					reason = reason + 1; reasonText = d.Text
				elseif d.Name == "SelectButton" and visible(d, gui) then
					selects = selects + 1
				end
			end
			local where = size[1] .. "x" .. size[2] .. " " .. label
			eq(selects, 1, where .. ": exactly one Select button")
			eq(btn + reason, 1, where .. ": the current card shows a Skip button or a reason, not both and not neither (" .. btn .. " skip, " .. reason .. " reason)")
			if label == "boss card" then eq(reasonText, "Boss rounds cannot be skipped", where) end
			if label == "first card" or label == "first card after a Discard event" or label == "middle card" or label == "after the road choice" then eq(btn, 1, where .. ": Skip is offered") end
			if label == "road choice still open" then eq(reasonText, SkipPlate.REASON_CHOICE, where) end
		end
	end
end }

return tests
