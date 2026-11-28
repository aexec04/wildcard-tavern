--[[
	Client/MapStrip.lua
	The Tavern Map as the spine of the run, on Round Select (wording and numbers: Engine/MapStripRules):

	  Strip  top right, one tap target: "Night 5 of 8: The Mountain Pass" and the next event stop. Tapping it opens the
	         full Tavern Map (OverlayManager "journey").
	  Beat   the first time a new Night's Round Select shows (Night 2 and later), a short walk: a road with the Nights as
	         dots, the hero dot moves one step to the new Night, the region name fades in, then it closes by itself after
	         MapStripRules.BEAT_SECONDS. One click anywhere on it skips. Calm mode and Reduce motion show the end state
	         for a moment with no movement.

	Built once by RoundSelect.lua: require(MapStrip)({ root, roundCorner, playClickSfx }) -> { update(state) }.
	Text is 15 px or larger, tap targets 44 px or taller. The strip only reads state; nothing here talks to the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("MapStripRules"))

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(250, 235, 200)
local GOLD = Color3.fromRGB(222, 182, 104)
local ROAD = Color3.fromRGB(140, 104, 62)

return function(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local playClickSfx = deps.playClickSfx or function() end

	local function text(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextSize = 15
		l.TextColor3 = INK
		l.TextWrapped = true
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		for k, v in pairs(props) do l[k] = v end
		l.Parent = parent
		return l
	end

	local function calm()
		local ok, ClientSettings = pcall(require, script.Parent.ClientSettings)
		return ok and (ClientSettings.get("reduceShake") == true or ClientSettings.get("animSpeed") == "fast")
	end

	-- ===== strip =====
	local strip = Instance.new("TextButton")
	strip.Name = "MapStrip"
	strip.AutoButtonColor = true
	strip.Text = ""
	strip.AnchorPoint = Vector2.new(1, 0)
	strip.Position = UDim2.new(1, -14, 0, 60)
	strip.Size = UDim2.fromOffset(340, 56)
	strip.BackgroundColor3 = GOLD
	strip.ZIndex = 8
	strip.Visible = false
	strip.Parent = root
	roundCorner(strip, 10)
	local here = text(strip, { Name = "Here", Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 24), ZIndex = 9, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local nxt = text(strip, { Name = "Next", Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -20, 0, 24), ZIndex = 9, Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	strip.MouseButton1Click:Connect(function()
		playClickSfx()
		pcall(function() require(script.Parent.OverlayManager).open("journey") end)
	end)

	-- ===== beat =====
	local beat = Instance.new("TextButton") -- a full screen button so one click skips
	beat.Name = "MapBeat"
	beat.Text = ""
	beat.AutoButtonColor = false
	beat.BackgroundColor3 = Color3.fromRGB(30, 20, 12)
	beat.BackgroundTransparency = 0.25
	beat.Size = UDim2.fromScale(1, 1)
	beat.ZIndex = 40
	beat.Visible = false
	beat.Parent = root
	local roadBar = Instance.new("Frame")
	roadBar.AnchorPoint = Vector2.new(0.5, 0.5)
	roadBar.Position = UDim2.fromScale(0.5, 0.5)
	roadBar.Size = UDim2.fromOffset(360, 10)
	roadBar.BackgroundColor3 = ROAD
	roadBar.ZIndex = 41
	roadBar.Parent = beat
	roundCorner(roadBar, 5)
	local dotFrom = Instance.new("Frame")
	local dotTo = Instance.new("Frame")
	for i, d in ipairs({ dotFrom, dotTo }) do
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.new(i == 1 and 0 or 1, 0, 0.5, 0)
		d.Size = UDim2.fromOffset(22, 22)
		d.BackgroundColor3 = CREAM
		d.ZIndex = 42
		d.Parent = roadBar
		roundCorner(d, 11)
	end
	local hero = Instance.new("Frame")
	hero.Name = "Hero"
	hero.AnchorPoint = Vector2.new(0.5, 0.5)
	hero.Size = UDim2.fromOffset(28, 28)
	hero.BackgroundColor3 = GOLD
	hero.ZIndex = 43
	hero.Parent = roadBar
	roundCorner(hero, 14)
	local regionLabel = text(beat, {
		Name = "Region", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 40), Size = UDim2.fromOffset(420, 40),
		TextSize = 28, TextColor3 = CREAM, ZIndex = 41,
	})
	local nightLabel = text(beat, {
		Name = "NightLabel", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, -30), Size = UDim2.fromOffset(420, 30),
		TextSize = 20, TextColor3 = CREAM, ZIndex = 41,
	})
	text(beat, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(300, 24), Text = "Click to skip",
		TextColor3 = CREAM, Font = Enum.Font.GothamMedium, ZIndex = 41,
	})

	local token = 0
	local function closeBeat()
		token = token + 1
		beat.Visible = false
	end
	beat.MouseButton1Click:Connect(closeBeat)

	local function playBeat(clearedNight)
		local b = Rules.beat(clearedNight)
		token = token + 1
		local mine = token
		nightLabel.Text = string.format("Night %d cleared", b.from)
		regionLabel.Text = string.format("Night %d: %s", b.to, b.region)
		beat.Visible = true
		local snap = calm()
		regionLabel.TextTransparency = snap and 0 or 1
		if snap then
			hero.Position = UDim2.new(1, 0, 0.5, 0)
		else
			hero.Position = UDim2.new(0, 0, 0.5, 0)
			TweenService:Create(hero, TweenInfo.new(Rules.BEAT_SECONDS * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.new(1, 0, 0.5, 0) }):Play()
			TweenService:Create(regionLabel, TweenInfo.new(Rules.BEAT_SECONDS * 0.5), { TextTransparency = 0 }):Play()
		end
		task.delay(snap and 0.9 or Rules.BEAT_SECONDS + 0.4, function()
			if token == mine then closeBeat() end
		end)
	end

	local lastBeatNight = 0
	local M = { strip = strip, beat = beat }

	function M.update(state)
		local active = type(state) == "table" and state.phase == "roundSelect"
		strip.Visible = active
		if not active then
			if beat.Visible then closeBeat() end
			return
		end
		local s = Rules.strip(state)
		here.Text = s.here
		nxt.Text = s.next
		local night = math.floor(tonumber(state.night) or 1)
		if night <= 1 then lastBeatNight = 0 end -- a new run starts the count again
		if night > 1 and state.round == 1 and lastBeatNight ~= night and not state.choice then
			lastBeatNight = night
			playBeat(night - 1)
		end
	end

	return M
end
