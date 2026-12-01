-- Boss portrait tooltip (Engine/BossTooltipLayout, drawn by Client/BossCardFX): hover or tap the portrait at the right end of the red bar and a
-- plate opens right under it with the boss name, the rule and the Beat it reward. The left rule chip is gone from the play table.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

local ENGINE = script.Parent.Parent.Engine
local SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }

local function onScreen(r, w, h) return r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h end
local function overlap(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

table.insert(tests, { name = "Boss portrait tooltip: at 390x844, 844x390, 1280x720 and 1920x1080 the plate is fully on screen, sits under the portrait, and the tap target is 44 px, for every boss", fn = function()
	local L, BC, TL = require(ENGINE.Gameplay2Layout), require(ENGINE.BossCard), require(ENGINE.BossTooltipLayout)
	local BR = require(ENGINE.BossRounds)
	local seen = 0
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		local tag = w .. "x" .. h
		local r = L.rects(w, h)
		local seat = BC.portraitRect(r, w, h)
		expectTrue(seat ~= nil, "the Boss portrait fits at " .. tag)
		for _, def in ipairs(BR.Definitions) do
			seen = seen + 1
			local lines = TL.lines(def.name, def.description, 8, false)
			local hit, tip = TL.hitRect(seat, w, h), TL.rect(seat, w, h, lines)
			expectTrue(hit.w >= 44 and hit.h >= 44, def.id .. " tap target is 44 px or more at " .. tag)
			expectTrue(onScreen(hit, w, h), def.id .. " tap target is on screen at " .. tag)
			expectTrue(hit.x <= seat.x and hit.y <= seat.y and hit.x + hit.w >= seat.x + seat.w and hit.y + hit.h >= seat.y + seat.h, def.id .. " tap target covers the portrait at " .. tag)
			expectTrue(onScreen(tip, w, h), def.id .. " plate is fully on screen at " .. tag)
			expectTrue(not overlap(tip, hit), def.id .. " plate never covers the portrait at " .. tag)
			expectTrue(tip.w <= w - 8 and tip.w >= 60, def.id .. " plate width fits at " .. tag)
			if tip.side == "below" then expectTrue(tip.y >= hit.y + hit.h, def.id .. " plate is under the portrait at " .. tag) end
			-- every row sits inside the plate; the rule row is there and 15 px words are the floor
			for _, k in ipairs({ "name", "rule", "reward" }) do
				local row = tip[k]
				expectTrue(row ~= nil, def.id .. " has the " .. k .. " row at " .. tag)
				expectTrue(row.x >= 0 and row.y >= 0 and row.x + row.w <= tip.w and row.y + row.h <= tip.h, def.id .. " " .. k .. " row inside the plate at " .. tag)
			end
			expectTrue(tip.rule.y >= tip.name.y + tip.name.h and tip.reward.y >= tip.rule.y + tip.rule.h, def.id .. " rows do not overlap at " .. tag)
			expectTrue(TL.RULE_SIZE >= 15 and TL.NAME_SIZE >= 18, "words are 15 px or more")
			local badge = TL.badge(seat)
			expectTrue(badge.w >= 14 and badge.w <= 18 and badge.x >= 0 and badge.y >= 0 and badge.x + badge.w <= seat.w and badge.y + badge.h <= seat.h, "the i badge sits inside the portrait corner at " .. tag)
		end
	end
	expectTrue(seen >= 4 * 10, "every boss rule was checked at the four sizes")
	-- a portrait low on the screen (no room below): the plate opens above it and stays on screen
	for _, sz in ipairs(SIZES) do
		local w, h = sz[1], sz[2]
		local low = { x = w - 70, y = h - 60, w = 50, h = 50 }
		local tip = TL.rect(low, w, h, TL.lines("Sleepy Cook", "Your first hand scores only half this round, so plan ahead.", 8, false))
		expectTrue(onScreen(tip, w, h) and not overlap(tip, TL.hitRect(low, w, h)), "a low portrait still gets an on screen plate at " .. w .. "x" .. h)
		-- a portrait at the very left edge or a tiny 24 px one is still 44 px to tap
		local tiny = { x = 0, y = 0, w = 24, h = 24 }
		local hr = TL.hitRect(tiny, w, h)
		expectTrue(hr.w >= 44 and hr.h >= 44 and onScreen(hr, w, h), "a 24 px portrait still has a 44 px target at " .. w)
		expectTrue(onScreen(TL.rect(tiny, w, h, TL.lines("A", "B", 8, false)), w, h), "a corner portrait gets an on screen plate at " .. w)
	end
end })

table.insert(tests, { name = "Boss portrait tooltip: text lines (name, rule in plain words, Beat it reward), hover or touch pin rules, 0.1 s fade through GameSpeed and none in Calm mode", fn = function()
	local TL, GS = require(ENGINE.BossTooltipLayout), require(ENGINE.GameSpeed)
	local ln = TL.lines("Sleepy Cook", "  Your first hand scores only half  ", 8, false)
	expectEqual(ln.name, "Sleepy Cook"); expectEqual(ln.rule, "Your first hand scores only half"); expectEqual(ln.reward, "Beat it: +8 Tips")
	expectEqual(TL.lines("Boss Round", "Rule banned", 8, true).reward, nil, "a banned rule has nothing to beat")
	expectEqual(TL.lines("X", "", 0, false).reward, nil, "no reward line when nothing is paid")
	expectTrue(TL.visible(true, false) and TL.visible(false, true) and not TL.visible(false, false), "hover or pin shows it")
	expectEqual(TL.tap(false, true), true, "a touch tap pins it open")
	expectEqual(TL.tap(true, true), false, "a second touch tap closes it")
	expectEqual(TL.tap(false, false), false, "a mouse click never pins (hover owns it)")
	expectEqual(TL.fade(false, false), 0.1, "fades 0.1 s")
	expectTrue(math.abs(TL.fade(false, true) - 0.1 / 1.5) < 1e-9, "Fast Forward divides it by the one 1.5 factor")
	expectEqual(TL.fade(true, false), 0, "no tween in Calm and Reduce motion")
	expectEqual(GS.timing("tipFade", false, false), 0.1, "the number lives in Engine/GameSpeed")
	expectTrue(TL.Z > 40 and TL.Z < 56 and TL.HIT_Z > TL.Z and TL.DISMISS_Z < TL.Z, "above the table and cards (under 40), under the popups, tap layers around the plate")
	local PL = require(ENGINE.PopupLayers)
	expectTrue(PL.shouldHide("BossPortraitTooltip") and PL.shouldHide("BossPortraitHit") and PL.shouldHide("BossPortraitDismissTooltip"), "open popups hide the tooltip layers")
end })

table.insert(tests, { name = "Boss portrait tooltip LIVE: hover shows and leaving hides, a touch tap pins and a tap elsewhere closes, 0.1 s fade (none in Calm), no left rule chip, an i badge and a glow only outside Calm mode", fn = function()
	if not (io and io.open) then return end
	local FakeGui = require(script.Parent.FakeGui)
	local Layout = require(ENGINE.Gameplay2Layout)
	local noArt = { applyById = function() return nil end }
	local calmOn = true
	local glow = {}
	local stubs = {
		ClientSettings = { get = function(k) if k == "reduceShake" then return calmOn end return "normal" end },
		PatronPlaque = noArt,
		BossPresenceFX = { hide = function() end },
		TavernKit = { painted = function() end },
		HoverGlowFX = { attach = function() return { setHover = function(on) glow[#glow + 1] = on end } end },
	}
	local env, state = FakeGui.env({ stubs = stubs })
	local tweens = {}
	state.services.TweenService = { Create = function(_, inst, info, props)
		local rec = { inst = inst, d = info[1], props = props }
		tweens[#tweens + 1] = rec
		return { Play = function() for k, v in pairs(props) do inst[k] = v end end, Cancel = function() end, Completed = FakeGui.signal() }
	end }
	state.services.UserInputService = { GetLastInputType = function() return state.lastInput end }
	local map = { BossCard = require(ENGINE.BossCard), Gameplay2Moments = require(ENGINE.Gameplay2Moments), ContentArt = { getImageId = function() return nil end },
		BossRuleGlyphs = require(ENGINE.BossRuleGlyphs), BossRuleIcons = require(ENGINE.BossRuleIcons), BossTooltipLayout = require(ENGINE.BossTooltipLayout),
		RunState = require(ENGINE.RunState) }
	env.game = { GetService = function(_, name)
		if name == "ReplicatedStorage" then return { WaitForChild = function() return { WaitForChild = function() return FakeGui.folder(map) end } end } end
		return state.services[name] or {}
	end }
	stubs.BossGlyph = FakeGui.load("src/Client/BossGlyph.lua", env)
	local M = FakeGui.load("src/Client/BossCardFX.lua", env)
	local w, h = 1280, 720
	local layer = FakeGui.new("Frame"); layer.Name = "Layer"
	local rects = Layout.rects(w, h)
	local st = { phase = "playing", round = 6, night = 2, targetScore = 300, roundScore = 0, bossModifier = { id = "sleepy_cook", name = "Sleepy Cook", description = "Your first hand scores only half", rules = { "x" } } }
	M.update(layer, st, rects, w, h)
	local tip, hit = layer:FindFirstChild("BossPortraitTooltip"), layer:FindFirstChild("BossPortraitHit")
	expectTrue(tip ~= nil and hit ~= nil, "the tooltip plate and its hit frame are built")
	expectTrue(layer:FindFirstChild("BossRulePlate") == nil and layer:FindFirstChild("BossRuleHit") == nil and layer:FindFirstChild("BossRuleTip") == nil, "no left rule chip on the table")
	expectTrue(hit.Size.X.Offset >= 44 and hit.Size.Y.Offset >= 44 and hit.BackgroundTransparency == 1 and hit.Active == true, "an invisible 44 px active hit frame")
	expectEqual(tip.Visible, false, "closed at rest")
	expectEqual(tip.TipName.Text, "Sleepy Cook"); expectEqual(tip.TipRule.Text, "Your first hand scores only half"); expectEqual(tip.TipReward.Text, "Beat it: +8 Tips")
	expectEqual(tip.TipRule.TextSize, 15, "the rule is 15 px"); expectTrue(tip.TipName.TextColor3.R > 0.9 and tip.TipName.TextColor3.B < 0.4, "the name is gold")
	local seat = layer:FindFirstChild("BossSeatCard")
	expectTrue(seat ~= nil and seat:FindFirstChild("InfoBadge") ~= nil and seat.InfoBadge.Text == "i", "the portrait wears an i badge")
	-- Calm mode: hover shows at once, no tween, no glow
	hit.MouseEnter:Fire()
	expectEqual(tip.Visible, true, "hover shows the plate"); expectEqual(tip.GroupTransparency, 0, "at once in Calm mode"); expectEqual(#tweens, 0, "no tween in Calm mode")
	expectEqual(glow[#glow], false, "no glow in Calm mode")
	hit.MouseLeave:Fire()
	expectEqual(tip.Visible, false, "leaving hides the plate"); expectEqual(#tweens, 0, "no tween in Calm mode on the way out either")
	-- normal mode: 0.1 s fade and a glow
	calmOn = false
	hit.MouseEnter:Fire()
	expectEqual(tip.Visible, true); expectEqual(tweens[#tweens].d, 0.1, "0.1 s fade in"); expectEqual(glow[#glow], true, "the portrait glows under the mouse")
	hit.MouseLeave:Fire()
	expectEqual(tweens[#tweens].d, 0.1, "0.1 s fade out"); expectEqual(glow[#glow], false)
	-- touch: a tap pins it open, a tap on the dismiss layer closes it
	state.lastInput = "Enum.UserInputType.Touch"
	local dismiss = layer:FindFirstChild("BossPortraitDismissTooltip")
	expectTrue(dismiss ~= nil and dismiss.Visible == false, "the dismiss layer is idle at rest")
	hit.Activated:Fire()
	expectEqual(tip.Visible, true, "a touch tap opens the plate"); expectEqual(dismiss.Visible, true, "a tap elsewhere is now caught")
	expectTrue(dismiss.ZIndex < tip.ZIndex and tip.ZIndex < hit.ZIndex, "dismiss under the plate under the hit frame")
	dismiss.Activated:Fire()
	expectEqual(dismiss.Visible, false, "tapping elsewhere closes the pin")
	hit.Activated:Fire(); hit.Activated:Fire()
	expectEqual(dismiss.Visible, false, "tapping the portrait again closes it")
	-- a mouse click does not pin
	state.lastInput = "Enum.UserInputType.MouseButton1"
	hit.Activated:Fire()
	expectEqual(dismiss.Visible, false, "a mouse click leaves hover in charge")
	-- hide() closes everything (no boss round)
	hit.MouseEnter:Fire(); M.hide()
	expectEqual(tip.Visible, false, "the plate hides with the boss display"); expectEqual(hit.Visible, false, "and so does the hit frame")
	-- a banned rule: the plate says Rule banned and has no reward line
	M.update(layer, { phase = "playing", round = 3, night = 2, bannedBossNight = 2, targetScore = 300, roundScore = 0 }, rects, w, h)
	local banned = layer:FindFirstChild("BossPortraitTooltip")
	if banned and banned.TipRule.Text ~= "" then expectTrue(banned.TipReward.Text == "", "a banned rule has no Beat it line") end
end })

table.insert(tests, { name = "Boss rule on the table: no persistent left rule chip is built, the portrait tooltip and the 1.5 s round start popup are the only places the rule is drawn", fn = function()
	if not (io and io.open) then return end
	local function read(path) local f = assert(io.open(path, "r")); local c = f:read("a"); f:close(); return c end
	local fx = read("src/Client/Gameplay2MomentsFX.lua")
	expectTrue(not fx:find("rulePlate", 1, true) and not fx:find("Rules.ruleChip", 1, true) and not fx:find("Rules.tapRects", 1, true), "Gameplay2MomentsFX builds no rule plate, chip or tap line")
	expectTrue(not fx:find('line("Rule", rule', 1, true) and not fx:find("Rules.bossIntro(calm(), fast())", 1, true), "no round start popup carries the rule any more (the portrait tooltip does)")
	expectTrue(fx:find('"BossRulePlate", "BossRuleHit", "BossRuleTip"', 1, true), "an old chip left in the layer is removed")
	for _, p in ipairs({ "src/Client/RoundHintsFX.lua", "src/Client/PatronPowerPanelFX.lua" }) do
		expectTrue(not read(p):find("BossRulePlate", 1, true), p .. " no longer dodges a chip that does not exist")
	end
	local g2 = read("src/Client/Gameplay2.lua")
	expectTrue(g2:find('roundLabel.Text = ""', 1, true) ~= nil, "the Night and Round scroll carries no boss rule text")
	local bc = read("src/Client/BossCardFX.lua")
	expectTrue(bc:find("BossPortraitTooltip", 1, true) and bc:find("BossPortraitHit", 1, true) and bc:find("MouseEnter", 1, true) and bc:find("MouseLeave", 1, true), "the portrait tooltip is wired")
	expectTrue(bc:find("HoverGlowFX", 1, true) and bc:find("not calm()", 1, true), "the hover glow is off in Calm mode")
	expectTrue(not bc:find("card.Rule.Text", 1, true) or bc:find("local spot = nil", 1, true), "the retired left Boss card never draws the rule")
	-- the in-game text strings of the table carry no em dash
	for _, p in ipairs({ "src/Client/BossCardFX.lua", "src/Shared/Engine/BossTooltipLayout.lua" }) do
		expectTrue(not read(p):find("\226\128\148", 1, true), p .. " has no em dash")
	end
end })

return tests
