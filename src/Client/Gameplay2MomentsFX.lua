--[[
	Client/Gameplay2MomentsFX.lua
	Draws Engine/Gameplay2Moments on the Gameplay v2 table.

	clear(root, lines)               centred "Target cleared" plate: slides in, tips count up, fades out. Takes no input.
	boss(layer, rects, state, w, h)  a static red candle tint (no plate: the boss_intro cue and the portrait tooltip tell the boss and its rule);
	                                 hides when not a boss round. There is NO persistent rule chip on the table: the rule is read in the Boss
	                                 portrait tooltip (Client/BossCardFX, Engine/BossTooltipLayout). Calm mode and Reduce motion: no intro.
	Calm mode and Reduce motion: the plate just shows, then goes; no tween, no count, no slide. Fast speed halves the times.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("Gameplay2Moments"))
local Style = require(Engine:WaitForChild("TavernStyle"))
local Celebration = require(Engine:WaitForChild("Celebration"))
local SoundFX = require(Engine:WaitForChild("SoundFX"))
local ClientSettings = require(script.Parent.ClientSettings)
local Kit = require(script.Parent.TavernKit)
local BossRounds = require(Engine:WaitForChild("BossRounds"))

local M = {}

local function calm() return ClientSettings.get("reduceShake") == true end
local function fast() return ClientSettings.get("animSpeed") == "fast" end
local function color(name) local c = Style.rgb(name); return Color3.fromRGB(c[1], c[2], c[3]) end

local function text(parent, name, str, size, colorName, font, y, h)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -24, 0, h)
	t.Position = UDim2.fromOffset(12, y)
	t.Font = Enum.Font[font]
	t.TextSize = size
	t.Text = str
	t.TextColor3 = color(colorName)
	t.TextTransparency = 0
	t.TextStrokeTransparency = 0.3
	t.TextStrokeColor3 = color("outline")
	t.TextTruncate = Enum.TextTruncate.AtEnd
	t.Active = false
	t.ZIndex = 42
	t.Parent = parent
	return t
end

-- The clear plates wear the equipped Card Set plate, edge and ink at 7:1 (CosmeticSets.hintStyleOf); classic keeps the colours the plate was built with.
local function skinPlate(plate, labels)
	local stroke = plate:FindFirstChildOfClass("UIStroke")
	pcall(function()
		require(script.Parent.HintSkin).bind(plate, stroke, labels, {
			plate = plate.BackgroundColor3, edge = stroke and stroke.Color or color("gold"), ink = color("cream"),
		})
	end)
end

-- Night cleared and Run complete: a bigger plate, gold and purple confetti, tips counting up, a green Continue plate
local function night(root, lines)
	local prior = root:FindFirstChild("NightClearedPlate")
	if prior then prior:Destroy() end
	local n = lines.night
	if n.runComplete and lines.summary then -- Run complete is the full purple and gold Victory screen (Client/VictoryScreen)
		local gui = root:FindFirstAncestorOfClass("ScreenGui")
		if gui and pcall(function() require(script.Parent.VictoryScreen).show(gui, lines) end) then return end
	end
	local size = root.AbsoluteSize
	local rect = Rules.nightPlate(size.X, size.Y, n.runComplete)
	local timing = Rules.clearTiming(calm(), fast())
	local holder = Instance.new("Frame")
	holder.Name = "NightClearedPlate"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(rect.w, rect.h)
	holder.Position = UDim2.fromOffset(rect.x, rect.y)
	holder.ZIndex = 41
	holder.Parent = root
	if n.runComplete then -- a soft gold crown glow behind the plate: a solid frame, never a Transparency gradient
		local glow = Instance.new("Frame")
		glow.Name = "CrownGlow"
		glow.BorderSizePixel = 0
		glow.Active = false
		glow.BackgroundColor3 = color("gold")
		glow.BackgroundTransparency = 0.82
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.new(1, 28, 1, 28)
		glow.ZIndex = 40
		local gc = Instance.new("UICorner"); gc.CornerRadius = UDim.new(0, 20); gc.Parent = glow
		glow.Parent = holder
	end
	local plate = Kit.plate(holder, UDim2.fromScale(1, 1))
	plate.Name = "Plate"
	plate.Active = false
	plate.ZIndex = 41
	local big = n.runComplete
	text(plate, "Title", n.title, big and 40 or 32, "gold", Style.FONTS.title, 10, big and 48 or 40)
	text(plate, "Night", n.sub, 20, "cream", Style.FONTS.ui, big and 60 or 52, 26)
	text(plate, "Score", lines.score, 20, "cream", Style.FONTS.ui, big and 90 or 80, 26)
	skinPlate(plate, { plate:FindFirstChild("Night"), plate:FindFirstChild("Score"), plate:FindFirstChild("Tips") })
	local counting = timing.count and lines.tipsEarned > 0
	local tips = text(plate, "Tips", counting and "Tips +0" or lines.tips, 20, "cream", Style.FONTS.ui, big and 120 or 108, 26)
	if big then -- Run complete: what this run opened, by name, on one gold line (same wording as Run Over)
		local ur = Rules.unlockRow({ w = rect.w, h = rect.h })
		local okU, line = pcall(function()
			local names = require(script.Parent.UnlockToast).namesOf(lines.unlockItems)
			return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ProgressionFeel")).unlockLine(names)
		end)
		if ur and okU and line then text(plate, "Unlocks", line, 18, "gold", Style.FONTS.ui, ur.y, ur.h) end
	end
	local cr = Rules.continueRect({ w = rect.w, h = rect.h })
	local btn = Kit.primaryButton(plate, n.button)
	btn.Name = "Continue"
	btn.Size = UDim2.fromOffset(cr.w, cr.h)
	btn.Position = UDim2.fromOffset(cr.x, cr.y)
	btn.ZIndex = 44
	pcall(function() Kit.setPlateButton(btn, "primary") end) -- the equipped Card Set's green plate; classic keeps the flat green
	local closed = false
	local function close()
		if closed then return end
		closed = true
		if holder.Parent then holder:Destroy() end
	end
	btn.MouseButton1Click:Connect(close)
	task.delay(Rules.NIGHT_AUTO_CLOSE, close)
	pcall(function() require(script.Parent.ConfettiFX).burst(root, true) end) -- gold and purple, nothing in Calm mode
	if counting then
		local steps = Celebration.countSteps(lines.tipsEarned, false)
		if steps then
			task.spawn(function()
				for i, v in ipairs(steps.values) do
					if not tips.Parent then return end
					tips.Text = string.format("Tips +%d", v)
					pcall(function() require(script.Parent.Cue).play("score_tick", 1, SoundFX.tickSpeed(i)) end) -- a coin tick, pitch rising 1.0 to 1.3
					task.wait(steps.step)
				end
			end)
		end
	end
end

function M.clear(root, lines)
	if not root or not lines then return end
	if lines.night then
		night(root, lines)
		return
	end
	local old = root:FindFirstChild("TargetClearedPlate")
	if old then old:Destroy() end
	local size = root.AbsoluteSize
	local rect = Rules.clearPlate(size.X, size.Y)
	local timing = Rules.clearTiming(calm(), fast())
	local plate = Kit.plate(root, UDim2.fromOffset(rect.w, rect.h))
	plate.Name = "TargetClearedPlate"
	plate.Active = false
	plate.AnchorPoint = Vector2.new(0.5, 0)
	plate.Position = UDim2.fromOffset(rect.x + rect.w / 2, rect.y)
	plate.ZIndex = 41
	local gap = math.floor(rect.h / 4)
	local title = text(plate, "Title", lines.title, 28, "gold", Style.FONTS.title, 6, gap + 8)
	text(plate, "Score", lines.score, 20, "cream", Style.FONTS.ui, 6 + gap + 8, gap)
	local tips = text(plate, "Tips", lines.tipsEarned > 0 and "Tips +0" or lines.tips, 20, "cream", Style.FONTS.ui, 6 + 2 * gap + 8, gap)
	skinPlate(plate, { plate:FindFirstChild("Score"), tips })
	if timing.slide == 0 then
		tips.Text = lines.tips
		task.delay(timing.hold, function() if plate.Parent then plate:Destroy() end end)
		return
	end
	local fall = 18
	plate.Position = UDim2.fromOffset(rect.x + rect.w / 2, rect.y - fall)
	TweenService:Create(plate, TweenInfo.new(timing.slide, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(rect.x + rect.w / 2, rect.y) }):Play()
	task.spawn(function()
		local steps = Celebration.countSteps(lines.tipsEarned, false)
		if steps then
			for _, v in ipairs(steps.values) do
				if not tips.Parent then return end
				tips.Text = string.format("Tips +%d", v)
				task.wait(math.min(steps.step, timing.hold / math.max(1, #steps.values)))
			end
		end
		task.wait(math.max(0, timing.hold - 0.2))
		if not plate.Parent then return end
		for _, d in ipairs(plate:GetDescendants()) do
			if d:IsA("TextLabel") then
				TweenService:Create(d, TweenInfo.new(timing.fade), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end
		end
		local fadeTween = TweenService:Create(plate, TweenInfo.new(timing.fade), { BackgroundTransparency = 1 })
		fadeTween.Completed:Connect(function() if plate.Parent then plate:Destroy() end end)
		fadeTween:Play()
		task.delay(timing.fade + 0.5, function() if plate.Parent then plate:Destroy() end end)
	end)
end

-- BOSS INTRO: the table plate (portrait, name, rule, reward) is retired. A Boss round announces itself with the crimson room wash and the boss_intro
-- cue; the rule is read from the Boss portrait tooltip (BossCardFX). Nothing is drawn in the middle of the table.

-- the banner and tint live inside the Gameplay2 layer so they hide with it
function M.boss(layer, rects, state, w, h)
	local tint = layer:FindFirstChild("BossTint")
	local banner = layer:FindFirstChild("BossBanner")
	local name, rule = Rules.bossText(state)
	-- the persistent left rule chip (BossRulePlate, its tap target and tap line) is gone: the Boss portrait tooltip (BossCardFX) is the one
	-- place the rule is read while you play. Remove one an older build left in the layer.
	for _, n in ipairs({ "BossRulePlate", "BossRuleHit", "BossRuleTip" }) do local o = layer:FindFirstChild(n); if o then o:Destroy() end end
	if not name then
		if tint then tint.Visible = false end
		local lift0 = layer:FindFirstChild("BossFeltLift")
		if lift0 then lift0.Visible = false end
		if banner then banner.Visible = false end
		return
	end
	local bdef = state.bossModifier and state.bossModifier.id and BossRounds.getById(state.bossModifier.id)
	local tintSet = Rules.bossTint(bdef and bdef.rules)
	if state.bossModifier == nil then -- a banned rule: only the "Rule banned" card and plate, no crimson tint and no intro (Engine/BossRoom.bannedCard)
		if tint then tint.Visible = false end
		if banner then banner:Destroy() end
		return
	end
	if not tint then
		tint = Instance.new("Frame")
		tint.Name = "BossTint"
		tint.BorderSizePixel = 0
		tint.Size = UDim2.fromScale(1, 1)
		tint.Active = false
		tint.ZIndex = 2
		tint.Parent = layer
	end
	local g = Rules.bossGlow(calm())
	tint.BackgroundColor3 = Color3.fromRGB(g.color[1], g.color[2], g.color[3])
	tint.BackgroundTransparency = g.transparency
	tint.Visible = true
	do -- no felt overlay: a lift frame showed as a green slab over the rim and wall, the painted boss backdrop carries the felt
		local lift = layer:FindFirstChild("BossFeltLift")
		if lift then lift:Destroy() end
	end
	local stale = layer:FindFirstChild("BossIntro") -- an intro that outlived its hold and fade is removed, never left over the Patrons
	if stale and stale:GetAttribute("Born") and os.clock() - stale:GetAttribute("Born") > 8 then stale:Destroy() end
	local introKey = Rules.bossEntranceKey(state)
	if introKey and tint:GetAttribute("IntroKey") ~= introKey then
		tint:SetAttribute("IntroKey", introKey)
		pcall(function() require(script.Parent.Cue).play("boss_intro") end) -- silent until the cue has an id
		local stray = layer:FindFirstChild("BossIntro") -- an older build's plate is never left behind
		if stray then stray:Destroy() end
	end
	-- no boss plate on the table: the crimson wash and the cue announce the boss, the portrait tooltip carries the rule.
	-- The old strip under the top bar (BossBanner) is gone; remove one that an earlier build left in the layer.
	if banner then banner:Destroy() end
end

return M
