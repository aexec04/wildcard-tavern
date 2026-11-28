--[[
	Client/MapBeat.lua
	The map beat: after each cleared Night, when the next Night's Round Select first shows, the hero walks one step along the
	Tavern Map's road (from the cleared Night's stop to the next one, tinted with each region's colour), the region name fades in,
	then the beat closes and Round Select is there underneath. When the road forks at that Night a line says so; the choice itself
	is Client/RoadChoice, and the server alone decides which road is taken.

	Rules and timing: Engine/MapBeatRules (one beat per Night, a 6 s hard timeout, Calm mode and Reduce motion plan no walk).
	No tweens at all: a Heartbeat step reads the rules' view, so Calm mode and Reduce motion cannot create any. One click or Escape
	skips (Escape through Client/PopupDismiss, policy "button"). The beat is a "...Backdrop" overlay (Client/InputGuard locks the table under it) and is destroyed when it ends, which
	releases that lock at once; a watchdog destroys it at the hard timeout even if Heartbeat stalls.

	Built once by Client/MapStrip: require(MapBeat)({ root, roundCorner }) -> { update(state), stop() }.
	Text is 15 px or larger. The beat only reads state; it never talks to the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("MapBeatRules"))
local WorldMap = require(Engine:WaitForChild("WorldMap"))

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(250, 235, 200)
local GOLD = Color3.fromRGB(222, 182, 104)
local ROAD = Color3.fromRGB(140, 104, 62)

local ROAD_W = 400

return function(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local tracker = Rules.newTracker()
	local current = nil -- { gui, beat, conn } while a beat is on screen

	local function settingsNow()
		local ok, ClientSettings = pcall(require, script.Parent.ClientSettings)
		if not ok then return {} end
		return { reduceShake = ClientSettings.get("reduceShake") == true, reduceMotion = ClientSettings.get("reduceMotion") == true }
	end

	local function text(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextSize = 15
		l.TextColor3 = CREAM
		l.TextWrapped = true
		l.TextStrokeTransparency = 1
		l.Active = false
		for k, v in pairs(props) do l[k] = v end
		l.Parent = parent
		return l
	end

	local function tintOf(night, route)
		local id = type(route) == "table" and route[night] or nil
		local stop = id and WorldMap.Stops[id]
		local region = stop and WorldMap.Regions[stop.region]
		local t = region and region.tint or { 222, 200, 150 }
		return Color3.fromRGB(t[1], t[2], t[3]), stop and stop.icon or ""
	end

	local function destroy()
		local c = current
		if not c then return end
		current = nil
		if c.conn then c.conn:Disconnect() end
		c.gui:Destroy() -- InputGuard drops its lock when the overlay leaves the tree
	end

	local function play(state, cleared)
		destroy()
		local settings = settingsNow()
		local route = state.worldRoute
		local forks = Rules.forkRoutes(state)

		local gui = Instance.new("TextButton") -- full screen, so one click anywhere skips
		gui.Name = "MapBeatBackdrop"
		gui.Text = ""
		gui.AutoButtonColor = false
		gui.Active = true
		gui.BackgroundColor3 = Color3.fromRGB(24, 16, 10)
		gui.BackgroundTransparency = 0.3
		gui.BorderSizePixel = 0
		gui.Size = UDim2.fromScale(1, 1)
		gui.ZIndex = 40
		gui.Parent = root

		local plate = Instance.new("Frame")
		plate.AnchorPoint = Vector2.new(0.5, 0.5)
		plate.Position = UDim2.fromScale(0.5, 0.5)
		plate.Size = UDim2.fromOffset(500, forks and 240 or 210)
		plate.BackgroundColor3 = Color3.fromRGB(78, 52, 30)
		plate.BorderSizePixel = 0
		plate.ZIndex = 41
		plate.Parent = gui
		if roundCorner then roundCorner(plate, 14) end
		local edge = Instance.new("UIStroke")
		edge.Color = GOLD
		edge.Thickness = 2
		edge.Parent = plate
		local fit = Instance.new("UIScale") -- small windows shrink the plate instead of cropping it
		fit.Scale = math.clamp(math.min((root.AbsoluteSize.X - 24) / 500, (root.AbsoluteSize.Y - 24) / 240), 0.5, 1)
		fit.Parent = plate

		text(plate, { Name = "NightLabel", Position = UDim2.fromOffset(20, 14), Size = UDim2.new(1, -40, 0, 28),
			Text = string.format("Night %d cleared", cleared), TextSize = 22, ZIndex = 42 })

		local road = Instance.new("Frame")
		road.Name = "Road"
		road.AnchorPoint = Vector2.new(0.5, 0)
		road.Position = UDim2.new(0.5, 0, 0, 86)
		road.Size = UDim2.fromOffset(ROAD_W, 10)
		road.BackgroundColor3 = ROAD
		road.BorderSizePixel = 0
		road.ZIndex = 42
		road.Parent = plate
		roundCorner(road, 5)
		for i, night in ipairs({ cleared, cleared + 1 }) do
			local tint, icon = tintOf(night, route)
			local node = Instance.new("Frame") -- the ring is on the frame, never on a text object
			node.Name = i == 1 and "FromNode" or "ToNode"
			node.AnchorPoint = Vector2.new(0.5, 0.5)
			node.Position = UDim2.new(i == 1 and 0 or 1, 0, 0.5, 0)
			node.Size = UDim2.fromOffset(44, 44)
			node.BackgroundColor3 = tint
			node.BorderSizePixel = 0
			node.ZIndex = 43
			node.Parent = road
			roundCorner(node, 22)
			local ring = Instance.new("UIStroke")
			ring.Color = CREAM
			ring.Thickness = 2
			ring.Parent = node
			text(node, { Name = "Icon", Size = UDim2.fromScale(1, 1), Text = icon, TextColor3 = INK, ZIndex = 44 })
		end
		local hero = Instance.new("Frame")
		hero.Name = "Hero"
		hero.AnchorPoint = Vector2.new(0.5, 0.5)
		hero.Position = UDim2.new(0, 0, 0.5, 0)
		hero.Size = UDim2.fromOffset(28, 28)
		hero.BackgroundColor3 = GOLD
		hero.BorderSizePixel = 0
		hero.ZIndex = 45
		hero.Parent = road
		roundCorner(hero, 14)
		local heroRing = Instance.new("UIStroke")
		heroRing.Color = INK
		heroRing.Thickness = 2
		heroRing.Parent = hero

		local region = text(plate, { Name = "Region", Position = UDim2.fromOffset(20, 124), Size = UDim2.new(1, -40, 0, 38),
			Text = string.format("Night %d: %s", cleared + 1, Rules.regionName(cleared + 1, route)), TextSize = 28, ZIndex = 42 })
		region.TextTransparency = 1
		if forks then
			local names = {}
			for _, r in ipairs(forks) do names[#names + 1] = r.name end
			text(plate, { Name = "ForkLine", Position = UDim2.fromOffset(20, 164), Size = UDim2.new(1, -40, 0, 40),
				Text = "The road splits: " .. table.concat(names, " or "), TextSize = 15, ZIndex = 42, Font = Enum.Font.GothamMedium })
		end
		text(plate, { Name = "SkipHint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -40, 0, 20), Text = "Click to skip", ZIndex = 42, Font = Enum.Font.GothamMedium })

		local function apply(v)
			hero.Position = UDim2.new(v.hero, 0, 0.5, 0)
			region.TextTransparency = 1 - v.name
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
		gui.MouseButton1Click:Connect(beat.skip)
		-- Escape is wired once for every popup (Client/PopupDismiss): policy "button" presses skip
		pcall(function()
			require(script.Parent.PopupDismiss).attach(gui, { policy = "button", press = beat.skip, escape = true, outside = false, button = true })
		end)
		-- Calm has no Heartbeat step, and a stalled Heartbeat must not hold the beat: both end by the clock.
		task.delay(beat.plan.total, function() beat.finish("finished") end)
		task.delay(Rules.HARD_TIMEOUT, function() beat.finish("timeout") end)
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
