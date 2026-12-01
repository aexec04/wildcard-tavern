--[[
	Client/RunBeats.lua
	Draws the three run beats planned by Engine/RunBeats: night_clear, run_start.
	One full-screen overlay at a time. A click or Escape (through PopupDismiss) skips, it ends by itself after plan.seconds, and a 6 s hard timeout
	destroys it no matter what. Calm mode and Reduce motion build the end state and close at once with no tweens.
	Each beat plays once per key (Engine/RunBeats.key), so a rejoin or a repeated state never replays it.
	The overlay is named "RunBeatBackdrop", so InputGuard locks input while it shows and releases the lock when it is destroyed.
	Sound goes through Client/Cue, which stays silent for a cue with no id.

	require(RunBeats)({ screenGui, tweenTo }) -> { play(kind, data, key) -> bool, skip(), active() -> bool }
	  data: night_clear { name, artId? }, run_start {}
	  Text is 15 px or larger. Nothing here talks to the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RunBeats"))
local Layers = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Layers"))
local ClientSettings = require(script.Parent.ClientSettings)
local Z = Layers.popup

local CREAM = Color3.fromRGB(250, 240, 220)
local GOLD = Color3.fromRGB(255, 214, 130)
local WOOD = Color3.fromRGB(46, 32, 20)

local function calm()
	return ClientSettings.get("reduceShake") == true or ClientSettings.get("reduceMotion") == true
end

return function(deps)
	local screenGui = deps.screenGui
	local tracker = Rules.newTracker()
	local current = nil -- { gui, token, conn }
	local token = 0
	local M = {}

	local function label(parent, name, text, size, color, y, h, font)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0)
		t.Position = UDim2.new(0.5, 0, 0, y)
		t.Size = UDim2.new(1, -40, 0, h)
		t.Font = font or Enum.Font.GothamBold
		t.TextSize = size
		t.Text = text
		t.TextColor3 = color
		t.TextTransparency = 0
		t.TextStrokeTransparency = 0.4
		t.TextStrokeColor3 = Color3.fromRGB(20, 12, 6)
		t.TextWrapped = true
		t.Active = false
		t.ZIndex = Z + 2
		t.Parent = parent
		return t
	end

	function M.active() return current ~= nil end

	function M.skip()
		local c = current
		if not c then return end
		current = nil
		token = token + 1
		pcall(function() require(script.Parent.Cue).cancelWin() end) -- a skipped Night victory beat drops its pending sound
		if c.gui and c.gui.Parent then c.gui:Destroy() end -- AncestryChanged lets InputGuard drop its lock
	end

	local function confetti(gui)
		local colors = { GOLD, Color3.fromRGB(170, 120, 230), CREAM, Color3.fromRGB(240, 120, 90) }
		for i = 1, 18 do
			local p = Instance.new("Frame")
			p.Name = "Confetti"
			p.BorderSizePixel = 0
			p.BackgroundColor3 = colors[(i % #colors) + 1]
			p.Size = UDim2.fromOffset(8, 12)
			p.Rotation = (i * 37) % 180
			p.Position = UDim2.new(((i * 53) % 100) / 100, 0, -0.05, 0)
			p.ZIndex = Z + 1
			p.Parent = gui
			if not calm() then
				TweenService:Create(p, TweenInfo.new(1.8 + (i % 5) * 0.2, Enum.EasingStyle.Quad), {
					Position = UDim2.new(p.Position.X.Scale, 0, 1.05, 0),
					Rotation = p.Rotation + 300,
				}):Play()
			else
				p.Position = UDim2.new(p.Position.X.Scale, 0, ((i * 29) % 80) / 100 + 0.1, 0)
			end
		end
	end

	-- play: false when this key already played or another beat is showing (a beat never stacks on another)
	function M.play(kind, data, key)
		local plan = Rules.plan(kind, data)
		if not plan or current then return false end
		if not tracker.claim(key) then return false end
		token = token + 1
		local myToken = token
		local isCalm = calm()

		local gui = Instance.new("TextButton")
		gui.Name = "RunBeatBackdrop"
		gui.AutoButtonColor = false
		gui.Text = ""
		gui.Size = UDim2.fromScale(1, 1)
		gui.BackgroundColor3 = Color3.fromRGB(8, 5, 3)
		gui.BackgroundTransparency = isCalm and 0.35 or 1
		gui.BorderSizePixel = 0
		gui.ZIndex = Z
		gui.Parent = screenGui

		local plate = Instance.new("Frame")
		plate.Name = "BeatPlate"
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.Position = UDim2.fromScale(0.5, 0.56)
		plate.Size = UDim2.fromOffset(520, 150)
		plate.BackgroundColor3 = WOOD
		plate.BorderSizePixel = 0
		plate.ZIndex = Z + 1
		plate.Parent = gui
		Instance.new("UICorner", plate).CornerRadius = UDim.new(0, 14)
		local stroke = Instance.new("UIStroke")
		stroke.Color = GOLD
		stroke.Thickness = 2
		stroke.Parent = plate
		local scale = Instance.new("UIScale")
		scale.Scale = isCalm and 1 or 0.9
		scale.Parent = plate

		label(plate, "Sub", plan.sub, 15, GOLD, 12, 22)
		label(plate, "Title", plan.title, 28, CREAM, 40, 40, Enum.Font.GothamBlack)
		label(plate, "Line", plan.line, 18, CREAM, 88, 52)
		label(gui, "SkipHint", "Click to skip", 15, Color3.fromRGB(220, 205, 170), 0, 20).Position = UDim2.new(0.5, 0, 1, -34)

		if data and data.artId then
			local ok, PatronPlaque = pcall(function() return require(script.Parent.PatronPlaque) end)
			if ok then
				local art = PatronPlaque.applyById(gui, data.artId, {
					size = UDim2.fromOffset(150, 150),
					anchor = Vector2.new(0.5, 1),
					position = UDim2.new(0.5, 0, 0.56, -86),
					zIndex = Z + 3,
					cornerRadius = 16,
				})
				if art and not isCalm then
					art.ImageTransparency = 1
					TweenService:Create(art, TweenInfo.new(0.35), { ImageTransparency = 0 }):Play()
				end
			end
		end
		if kind == "night_clear" then confetti(gui) end

		if not isCalm then
			TweenService:Create(gui, TweenInfo.new(0.3), { BackgroundTransparency = 0.35 }):Play()
			TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end

		gui.MouseButton1Click:Connect(M.skip)
		-- Escape is wired once for every popup (PopupDismiss): policy "button" presses skip
		pcall(function()
			require(script.Parent.PopupDismiss).attach(gui, { policy = "button", press = M.skip, escape = true, outside = false, button = true })
		end)
		current = { gui = gui }

		pcall(function() require(script.Parent.Cue).play(plan.cue) end)

		-- Calm and Reduce motion show the end state for a moment (0.8 s) with no movement, like the map walk beat.
		local hold = isCalm and 0.8 or Rules.effectiveSeconds(plan, false)
		task.delay(math.min(hold, Rules.MAX_SECONDS), function()
			if token == myToken then M.skip() end
		end)
		task.delay(Rules.HARD_TIMEOUT, function() -- the safety net
			if token == myToken then M.skip() end
		end)
		return true
	end

	-- The Night 8 win: play the celebration (once per key), then call present() when it ends. Calm snaps, a skip is instant.
	function M.victory(state, present)
		local name = state.bossModifier and state.bossModifier.name or nil
		local played = M.play("night_clear", { name = name }, Rules.key("night_clear", state))
		if not played then present() return end
		local waitFor = (calm() and 0.8 or Rules.effectiveSeconds(Rules.plan("night_clear"), false)) + 0.2
		local deadline = os.clock() + Rules.HARD_TIMEOUT + 0.5
		task.spawn(function()
			while current and os.clock() < deadline do task.wait(0.1) end
			present()
		end)
		return waitFor
	end

	-- A fresh run (Night 1, Round 1, no hands yet) after anything else: the short sit-down beat, once per run.
	local lastFresh, runCount = nil, 0
	function M.watchRunStart(state)
		local fresh = (tonumber(state.night) or 1) == 1 and (tonumber(state.round) or 1) == 1 and (tonumber(state.handsPlayedTotal) or 0) == 0
		if fresh and lastFresh ~= true then
			runCount = runCount + 1
			M.play("run_start", {}, "start:" .. runCount)
		end
		lastFresh = fresh
	end

	return M
end
