--[[
	Client/RoadChoice.lua
	The fork screen of the branching adventure map (claude/MAP_DESIGN.md section 3).
	When the server state has `worldChoices` (2 or 3 roads to pick from, Round Select of a new Night) this shows ONE title,
	a "Night N" label at the top, and one equal card per road: a picture, the road name, a one line description and the
	reward, with a single "Take this road" button that fires the ChooseRoad remote. There is no compass here: the cards
	make the choice. The server validates everything; this only displays and asks. "Decide later" hides the panel (a small
	"Night N: choose your road" chip stays at the bottom, never over the Night title); leaving Round Select without a pick
	takes the default road on the server.

	Every rect comes from Engine/RoadChoiceLayout.compute (the same function the tests run at 1920x1080, 1280x720, 844x390
	and 390x844). Narrow screens scroll the cards sideways. Text is 15px or larger, buttons 44px.

	Built once by RoundSelect.lua: require(RoadChoice)({ root, polishPanel, polishButton, roundCorner,
	playClickSfx }) -> { update = function(state), destroy = function() }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local WorldMap = require(Engine:WaitForChild("WorldMap"))
local ContentArt = require(Engine:WaitForChild("ContentArt"))
local MapBeatRules = require(Engine:WaitForChild("MapBeatRules"))
local RoadChoiceLayout = require(Engine:WaitForChild("RoadChoiceLayout"))
local RoadLock = require(script.Parent.RoadLock)
local ModalStage = require(script.Parent.ModalStage)

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(250, 235, 200)
local GOLD = Color3.fromRGB(222, 182, 104)
local BRASS = Color3.fromRGB(200, 160, 84)

local RoadSkin = require(Engine:WaitForChild("RoadSkin"))
local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end
local function px(r) return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h) end

return function(deps)
	local root = deps.root
	local polishPanel, roundCorner = deps.polishPanel, deps.roundCorner
	local playClickSfx = deps.playClickSfx or function() end

	local function place(inst, r)
		inst.Position, inst.Size = px(r)
	end

	local function label(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextSize = 15
		l.TextColor3 = INK
		l.TextWrapped = true
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		for k, v in pairs(props) do
			l[k] = v
		end
		l.Parent = parent
		return l
	end

	-- Input sink + dim, above Round Select (ZIndex 6).
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "RoadChoiceBackdrop"
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Active = true
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = 20
	backdrop.Visible = false
	backdrop.Parent = root
	pcall(ModalStage.mount, backdrop, "road") -- map desk stage + modal gate
	pcall(function() require(script.Parent.ModalScene).build(backdrop, backdrop.ZIndex) end) -- the painted tavern room under a scrim, like the Choice screens

	-- The Night number stays visible at the top while the road screen covers Round Select's own title.
	local nightLabel = label(backdrop, {
		Name = "NightLabel", Text = "", TextSize = 22, TextColor3 = CREAM, ZIndex = 22,
		TextXAlignment = Enum.TextXAlignment.Right, TextYAlignment = Enum.TextYAlignment.Center,
	})
	pcall(function() require(script.Parent.ConceptTSkin).title(nightLabel) end)

	local panel = Instance.new("Frame")
	panel.Name = "RoadChoicePanel"
	panel.BackgroundColor3 = Color3.fromRGB(78, 52, 30)
	panel.ZIndex = 21
	panel.Parent = backdrop
	roundCorner(panel, 14)
	polishPanel(panel, 14, "wood")
	local panelEdge = Instance.new("UIStroke") -- brass edge on dark wood, like the Choice title plate
	panelEdge.Name = "PanelBrass"
	panelEdge.Color = BRASS
	panelEdge.Thickness = 3
	panelEdge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	panelEdge.Parent = panel
	-- A mid-run choice is not abandonable (it has its own Later button), but Escape opens Settings above it so nobody is stuck
	-- (Client/PopupDismiss, policy "locked").
	require(script.Parent.PopupDismiss).attach(backdrop, { policy = "locked", panel = panel, button = true })

	local title = label(panel, {
		Name = "Title", Text = RoadChoiceLayout.TITLE, TextSize = RoadChoiceLayout.TITLE_SIZE, TextColor3 = CREAM, ZIndex = 22,
		TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false,
	})
	pcall(function() require(script.Parent.ConceptTSkin).title(title) end) -- serif cream, dark outline
	local subtitle = label(panel, {
		Name = "Subtitle", Text = RoadChoiceLayout.SUBTITLE, TextSize = 16, TextColor3 = Color3.fromRGB(235, 218, 180), ZIndex = 22,
		Font = Enum.Font.GothamMedium, TextYAlignment = Enum.TextYAlignment.Center,
	})

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "Roads"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.ZIndex = 22
	scroller.ScrollingDirection = Enum.ScrollingDirection.X
	scroller.ScrollBarThickness = 8
	scroller.ClipsDescendants = true
	scroller.Parent = panel

	local laterButton = Instance.new("TextButton")
	laterButton.Name = "DecideLater"
	laterButton.BackgroundColor3 = Color3.fromRGB(110, 76, 44)
	laterButton.Text = "Decide later"
	laterButton.Font = Enum.Font.GothamBold
	laterButton.TextSize = 17
	laterButton.TextColor3 = CREAM
	laterButton.ZIndex = 22
	laterButton.Parent = panel
	roundCorner(laterButton, 8)
	pcall(function() require(script.Parent.ConceptTSkin).plateButton(laterButton) end) -- the one button style

	-- Small chip that brings the panel back after "Decide later". Bottom centre: never over Round Select's Night title.
	local chip = Instance.new("TextButton")
	chip.Name = "ChooseRoadChip"
	chip.AnchorPoint = Vector2.new(0.5, 1)
	chip.Position = UDim2.new(0.5, 0, 1, -12)
	chip.Size = UDim2.fromOffset(280, 44)
	chip.BackgroundColor3 = Color3.fromRGB(222, 182, 104)
	chip.Text = "Choose your road"
	chip.Font = Enum.Font.GothamBold
	chip.TextSize = 17
	chip.TextColor3 = INK
	chip.ZIndex = 8
	chip.Visible = false
	chip.Parent = root
	roundCorner(chip, 10)

	local dismissedKey = nil
	local currentKey = nil
	local cards = {} -- { frame, parts..., rects index }
	local latestState = nil
	local latestTexts = {}

	local function remote()
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		return folder and folder:FindFirstChild("ChooseRoad")
	end

	local function clearCards()
		for _, c in ipairs(cards) do
			c.frame:Destroy()
		end
		cards = {}
	end

	-- Apply the shared layout to every piece. Runs on build and whenever the screen size changes.
	local function applyLayout()
		local size = root.AbsoluteSize
		local L = RoadChoiceLayout.compute(size.X, size.Y, latestTexts)
		place(panel, L.panel)
		place(nightLabel, L.night)
		place(title, L.title)
		subtitle.Visible = L.subtitle ~= nil
		if L.subtitle then place(subtitle, L.subtitle) end
		place(laterButton, L.later)
		place(scroller, L.scroller)
		scroller.CanvasSize = UDim2.fromOffset(L.canvasW, 0)
		scroller.ScrollBarImageTransparency = L.scroll and 0 or 1
		scroller.ScrollingEnabled = L.scroll
		for i, c in ipairs(cards) do
			local r = L.cards[i]
			if r then
				place(c.frame, r)
				place(c.art, r.art)
				place(c.name, r.name)
				place(c.desc, r.desc)
				place(c.reward, r.reward)
				place(c.take, r.button)
			end
		end
	end

	local function buildCard(order, stopId, route)
		local stop = WorldMap.Stops[stopId]
		local region = WorldMap.Regions[stop.region]
		local tint = region and region.tint or { 200, 190, 150 }
		local c = {}

		local card = Instance.new("Frame")
		card.Name = "Road_" .. stopId
		card.LayoutOrder = order
		card.BackgroundColor3 = rgb(RoadSkin.CARD)
		card.BorderSizePixel = 0
		card.ZIndex = 23
		card.Parent = scroller
		roundCorner(card, 12)
		local stroke = Instance.new("UIStroke")
		stroke.Color = BRASS
		stroke.Thickness = 3
		stroke.Parent = card
		c.frame = card

		-- The picture: biome strip with the stop art (emoji behind it so a missing or slow image never leaves it empty).
		local art = Instance.new("Frame")
		art.Name = "Art"
		art.BackgroundColor3 = Color3.fromRGB(tint[1], tint[2], tint[3])
		art.BorderSizePixel = 0
		art.ClipsDescendants = true
		art.ZIndex = 24
		art.Parent = card
		roundCorner(art, 8)
		label(art, {
			Size = UDim2.fromScale(1, 1), Text = stop.icon or "?", TextSize = 56, ZIndex = 25,
			TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
		})
		local artId = ContentArt.getImageId("map_nodes", stop.art)
		if artId then
			local img = Instance.new("ImageLabel")
			img.Name = "ContentArt"
			img.BackgroundTransparency = 1
			img.Size = UDim2.fromScale(1, 1)
			img.Image = artId
			img.ScaleType = Enum.ScaleType.Crop
			img.ZIndex = 26
			img.Parent = art
		end
		-- The reward icon: what waits at the end of this road (data: Engine/MapBeatRules.forkRoutes).
		if route then
			local badge = label(art, {
				Name = "RewardIcon", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -6), Size = UDim2.fromOffset(44, 44),
				Text = route.rewardIcon, TextSize = 24, ZIndex = 29, BackgroundTransparency = 0.15,
				BackgroundColor3 = Color3.fromRGB(40, 28, 18), TextColor3 = CREAM,
				TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
			})
			roundCorner(badge, 22)
		end
		c.art = art
		-- padlock on the art when the road needs a Key (shown by refreshLocks)
		local lock = label(art, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(44, 44),
			Text = "Lock", TextSize = 15, ZIndex = 28, BackgroundTransparency = 0.25, BackgroundColor3 = Color3.fromRGB(40, 28, 18),
			TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
		})
		lock.Visible = false
		roundCorner(lock, 22)
		c.lock = lock

		c.name = label(card, { Name = "RoadName", Text = stop.name, TextSize = RoadChoiceLayout.NAME_SIZE, TextColor3 = rgb(RoadSkin.TEXT), ZIndex = 25 })
		pcall(function() require(script.Parent.ConceptTSkin).title(c.name) end)
		c.desc = label(card, { Name = "RoadHint", Text = stop.hint or "", TextSize = 15, TextColor3 = rgb(RoadSkin.SUBTEXT), Font = Enum.Font.GothamMedium, ZIndex = 25 })
		c.reward = label(card, {
			Name = "RoadReward", ZIndex = 25, TextSize = 15, TextColor3 = rgb(RoadSkin.REWARD),
			Text = route and ("Reward: " .. route.rewardName) or "Reward: a keepsake at the end of the road",
		})

		local take = Instance.new("TextButton")
		take.Name = "TakeRoad"
		take.BackgroundColor3 = Color3.fromRGB(46, 98, 52) -- the Choose button green
		take.Text = "Take this road"
		take.Font = Enum.Font.GothamBold
		take.TextSize = 17
		take.TextColor3 = CREAM
		take.ZIndex = 24
		take.Parent = card
		roundCorner(take, 8)
		pcall(function() require(script.Parent.ConceptTSkin).plateButton(take) end) -- the one button style
		c.take = take
		local pending = false
		take.MouseButton1Click:Connect(function()
			if pending then return end
			playClickSfx()
			RoadLock.pick(stopId, latestState, backdrop, stop.name, function()
				pending = true
				require(script.Parent.Cue).play("road_choose")
				local r = remote()
				if r then
					r:FireServer(stopId)
				end
				-- The next state push hides the panel; re-arm if it never comes (rejected pick).
				task.delay(2, function()
					pending = false
				end)
			end)
		end)
		table.insert(cards, c)
	end

	local function show()
		backdrop.Visible = true
		chip.Visible = false
		pcall(function() require(script.Parent.ConfettiFX).clearAll() end) -- no stuck confetti over the road cards
		applyLayout()
	end

	laterButton.MouseButton1Click:Connect(function()
		dismissedKey = currentKey
		backdrop.Visible = false
		chip.Visible = currentKey ~= nil
	end)
	chip.MouseButton1Click:Connect(function()
		dismissedKey = nil
		show()
	end)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if backdrop.Visible then applyLayout() end
	end)

	local M = {}

	-- Padlock + button text for roads that need a Key (the whole map keeps them visible).
	local function refreshLocks(state, choices)
		for i, id in ipairs(choices) do
			local c = cards[i]
			if c and c.take then
				local locked = RoadLock.isLocked(state, id)
				c.lock.Visible = locked
				c.take.Text = locked and (RoadLock.keys(state) > 0 and "Unlock with a Key" or "Locked: needs a Key") or "Take this road"
				local plateArt = c.take:FindFirstChild("ConceptTPlate")
				if plateArt then
					plateArt.ImageColor3 = locked and rgb(RoadSkin.LOCKED_TINT) or Color3.fromRGB(255, 255, 255)
				else
					c.take.BackgroundColor3 = locked and Color3.fromRGB(150, 110, 50) or Color3.fromRGB(86, 140, 70)
				end
			end
		end
	end

	function M.update(state)
		latestState = state
		local choices = type(state) == "table" and state.phase == "roundSelect" and state.worldChoices or nil
		if type(choices) ~= "table" or #choices < 2 then
			currentKey = nil
			dismissedKey = nil
			backdrop.Visible = false
			chip.Visible = false
			return
		end
		local key = tostring(state.night) .. ":" .. table.concat(choices, ",")
		local night = RoadChoiceLayout.nightText(state.night)
		if key ~= currentKey then
			currentKey = key
			clearCards()
			nightLabel.Text = night
			chip.Text = night .. ": choose your road"
			local byId = {}
			for _, r in ipairs(MapBeatRules.forkRoutes(state) or {}) do byId[r.stopId] = r end
			latestTexts = {}
			local shown = {}
			for _, id in ipairs(choices) do
				local stop = WorldMap.Stops[id]
				if stop then
					buildCard(#shown + 1, id, byId[id])
					shown[#shown + 1] = id
					local route = byId[id]
					latestTexts[#latestTexts + 1] = { name = stop.name, hint = stop.hint or "", reward = route and ("Reward: " .. route.rewardName) or "Reward: a keepsake at the end of the road" }
				end
			end
			choices = shown
			applyLayout()
		end
		refreshLocks(state, choices)
		if dismissedKey == key then
			backdrop.Visible = false
			chip.Visible = true
		else
			show()
		end
	end

	function M.destroy()
		clearCards()
		backdrop:Destroy()
		chip:Destroy()
	end

	return M
end
