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
	-- the post-Night walk lives in Client/MapBeat (Heartbeat driven, skippable, 6 s hard timeout, Calm snaps to the end)
	local mapBeat = require(script.Parent.MapBeat)({ root = root, roundCorner = roundCorner })

	local M = { strip = strip }

	function M.update(state)
		local active = type(state) == "table" and state.phase == "roundSelect"
		strip.Visible = active
		if not active then
			mapBeat.stop()
			return
		end
		local s = Rules.strip(state)
		here.Text = s.here
		nxt.Text = s.next
		mapBeat.update(state)
	end

	return M
end
