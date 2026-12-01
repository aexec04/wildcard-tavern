--[[
	Client/MapBeat.lua
	The map beat: after each cleared Night, when the next Night's Round Select first shows, a small "Night N cleared" toast
	fades in at the top left and is gone within 1.5 s (Engine/MapBeatRules.TOAST_MAX). It never takes input, never covers the
	road cards, their buttons or Round Select's Night title, and never repeats the road names: the road fork itself is
	Client/RoadChoice, and the server alone decides which road is taken. The toast rect comes from Engine/RoadChoiceLayout.

	Rules and timing: Engine/MapBeatRules (one beat per Night; Calm mode and Reduce motion show it still). No tweens at all: a
	Heartbeat step reads the rules' view. The toast is destroyed when it ends; a clock watchdog destroys it at TOAST_MAX even if
	Heartbeat stalls.

	Built once by Client/MapStrip: require(MapBeat)({ root, roundCorner }) -> { update(state), stop() }.
	Text is 15 px or larger. The beat only reads state; it never talks to the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("MapBeatRules"))
local RoadChoiceLayout = require(Engine:WaitForChild("RoadChoiceLayout"))

local CREAM = Color3.fromRGB(250, 235, 200)
local GOLD = Color3.fromRGB(222, 182, 104)

return function(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local tracker = Rules.newTracker()
	local current = nil -- { gui, beat, conn } while a toast is on screen

	local function settingsNow()
		local ok, ClientSettings = pcall(require, script.Parent.ClientSettings)
		if not ok then return {} end
		return { reduceShake = ClientSettings.get("reduceShake") == true, reduceMotion = ClientSettings.get("reduceMotion") == true }
	end

	local function destroy()
		local c = current
		if not c then return end
		current = nil
		if c.conn then c.conn:Disconnect() end
		c.gui:Destroy()
	end

	local function play(state, cleared)
		destroy()
		local settings = settingsNow()
		local size = root.AbsoluteSize
		local rect = RoadChoiceLayout.compute(size.X, size.Y, {}).toast

		local gui = Instance.new("Frame") -- a toast: no input at all
		gui.Name = "MapBeatToast"
		gui.Active = false
		gui.BackgroundColor3 = Color3.fromRGB(78, 52, 30)
		gui.BorderSizePixel = 0
		gui.Position = UDim2.fromOffset(rect.x, rect.y)
		gui.Size = UDim2.fromOffset(rect.w, rect.h)
		gui.ZIndex = 40
		gui.Parent = root
		if roundCorner then roundCorner(gui, 10) end
		local edge = Instance.new("UIStroke")
		edge.Color = GOLD
		edge.Thickness = 2
		edge.Parent = gui

		local words = Instance.new("TextLabel")
		words.Name = "NightLabel"
		words.BackgroundTransparency = 1
		words.Size = UDim2.fromScale(1, 1)
		words.Font = Enum.Font.GothamBold
		words.TextSize = 15
		words.TextColor3 = CREAM
		words.TextWrapped = false
		words.TextStrokeTransparency = 1
		words.Active = false
		words.Text = RoadChoiceLayout.toastText(cleared)
		words.ZIndex = 41
		words.Parent = gui

		local function apply(v)
			words.TextTransparency = 1 - v.name
		end

		local beat
		beat = Rules.newBeat(Rules.isCalm(settings), function()
			if current and current.beat == beat then destroy() else gui:Destroy() end
		end)
		current = { gui = gui, beat = beat }
		apply(beat.view()) -- Calm: the end picture at once, no movement
		if beat.plan.walk > 0 then
			current.conn = RunService.Heartbeat:Connect(function(dt)
				if not current or current.beat ~= beat then return end
				beat.tick(dt)
				if not beat.done then apply(beat.view()) end
			end)
		end
		task.delay(math.min(beat.plan.total, Rules.TOAST_MAX), function() beat.finish("finished") end)
		task.delay(Rules.TOAST_MAX, function() beat.finish("timeout") end)
	end

	local M = {}

	function M.update(state)
		if type(state) ~= "table" or state.phase ~= "roundSelect" then
			destroy()
			return
		end
		local cleared = tracker.claim(state)
		if cleared then
			local ok, err = pcall(play, state, cleared)
			if not ok then
				destroy()
				warn("[MapBeat] skipped: " .. tostring(err)) -- the run never waits on the beat
			end
		end
	end

	function M.stop() destroy() end

	return M
end
