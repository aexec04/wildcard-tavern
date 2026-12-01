--[[
	Client/TavernRoadView.lua
	The kid-first "Tavern Road": the default look of the Tavern Map. ONE gentle S shaped road with exactly the 8 Nights as big round stops.
	The current Night glows with a bouncing "You are here" arrow, finished Nights wear a gold check, later Nights are dimmed with a small
	padlock and the last Night wears a crown. Only the current and next stops show their names. Under the road sits ONE friendly card for the
	selected stop: picture, name, Target and one plain sentence.

	Every rect comes from Engine/TavernRoadLayout.compute and .place (the same functions the tests run at 390x844, 844x390, 1280x720 and
	1920x1080). Motion (the arrow bounce, the glow) follows Calm mode (none) and Engine/GameSpeed (Fast Forward). Presentation only: the run,
	the route, the saves and the server are untouched. Choosing between roads or shops is the Road Choice screen, not this map.

	deps: parent (the map panel), getLatestState, playClickSfx, closeMap(), onMore() (opens the detailed map for advanced players)
	Returns { frame, refresh(), setShown(bool), layout() }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

return function(deps)
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local Road = require(Engine:WaitForChild("TavernRoadLayout"))
	local JourneyMap = require(Engine:WaitForChild("JourneyMap"))
	local GameSpeed = require(Engine:WaitForChild("GameSpeed"))
	local ContentArt = require(Engine:WaitForChild("ContentArt"))
	local MapSelectRules = require(Engine:WaitForChild("MapSelectRules"))
	local WorldMapView = require(Engine:WaitForChild("WorldMap"))
	local ClientSettings = require(script.Parent.ClientSettings)
	local playClick = deps.playClickSfx or function() end

	local CREAM = Color3.fromRGB(250, 240, 220)
	local INK = Color3.fromRGB(52, 36, 22)
	local GOLD = Color3.fromRGB(255, 214, 130)
	local GOLD_DARK = Color3.fromRGB(176, 128, 52)
	local WOOD = Color3.fromRGB(44, 30, 20)
	local PARCH = Color3.fromRGB(240, 222, 182)
	local DIRT = Color3.fromRGB(150, 124, 92)
	local TRAVELLED = Color3.fromRGB(238, 196, 108)
	local Z = 50 -- above every leftover layer of the old map (its header kit is 40)

	local function calm()
		return ClientSettings.get("reduceShake") == true
	end
	local function seconds(name)
		return GameSpeed.timing(name, ClientSettings.get("animSpeed") == "fast", calm())
	end
	local function px(r)
		return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
	end
	local function place(inst, r)
		inst.Position, inst.Size = px(r)
	end

	local function make(class, parent, props)
		local o = Instance.new(class)
		for k, v in pairs(props) do o[k] = v end
		o.Parent = parent
		return o
	end
	local function round(inst, radius)
		return make("UICorner", inst, { CornerRadius = radius or UDim.new(0.5, 0) })
	end
	local function stroke(inst, color, thick)
		return make("UIStroke", inst, { Color = color, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	end
	local function label(parent, props)
		local l = make("TextLabel", parent, {
			BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = CREAM, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = Z + 6, TextSize = 15,
			TextTransparency = 0, TextStrokeTransparency = 1, Active = false,
		})
		for k, v in pairs(props) do l[k] = v end
		return l
	end

	-- ===== Frame and top bar =====
	local frame = make("Frame", deps.parent, {
		Name = "TavernRoad", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(58, 42, 28), BorderSizePixel = 0,
		ZIndex = Z, Visible = false, Active = true, ClipsDescendants = true,
	})
	local backdrop = make("ImageLabel", frame, { Name = "Backdrop", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop,
		ZIndex = Z, Visible = false, Active = false })
	make("Frame", backdrop, { Name = "Scrim", BackgroundColor3 = Color3.fromRGB(20, 12, 6), BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0, ZIndex = Z, Active = false }) -- one soft dark layer so the stops read clearly
	make("UIGradient", frame, { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(74, 54, 36), Color3.fromRGB(38, 28, 20)) })

	local bar = make("Frame", frame, { Name = "Bar", BackgroundColor3 = WOOD, BorderSizePixel = 0, ZIndex = Z + 1 })
	local barLine = make("Frame", bar, { Name = "GoldLine", BackgroundColor3 = GOLD_DARK, BorderSizePixel = 0, ZIndex = Z + 2,
		Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2) })
	local title = label(bar, { Name = "Title", Text = Road.TITLE, Font = Enum.Font.GothamBlack, ZIndex = Z + 3 })
	local nightText = label(bar, { Name = "Night", Text = "Night 1 of 8", TextColor3 = GOLD, ZIndex = Z + 3 })
	local moreButton = make("TextButton", bar, {
		Name = "More", Text = Road.MORE_TEXT, Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = CREAM, AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(80, 56, 34), ZIndex = Z + 3,
	})
	round(moreButton, UDim.new(0, 10))
	stroke(moreButton, GOLD_DARK, 2)
	local closeButton = make("TextButton", bar, {
		Name = "Close", Text = "X", Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = INK, AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(214, 172, 86), ZIndex = Z + 3,
	})
	round(closeButton)
	stroke(closeButton, Color3.fromRGB(120, 84, 36), 2)
	closeButton.MouseButton1Click:Connect(function()
		playClick()
		if deps.closeMap then deps.closeMap() end
	end)
	moreButton.MouseButton1Click:Connect(function()
		playClick()
		if deps.onMore then deps.onMore() end
	end)

	-- ===== The road, the stops =====
	local roadLayer = make("Frame", frame, { Name = "Road", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = Z + 1, Active = false })
	local pieces = {} -- { edge, fill, stop = the stop this piece leads out of }

	local function buildCheck(badge)
		for _, a in ipairs({ { 11, 17, 9, 45 }, { 17, 14, 17, -50 } }) do
			make("Frame", badge, { Name = "CheckArm", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(a[1], a[2]),
				Size = UDim2.fromOffset(a[3], 3), Rotation = a[4], BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = Z + 9 })
		end
	end
	local function buildLock(badge)
		local shackle = make("Frame", badge, { Name = "Shackle", Position = UDim2.fromOffset(9, 5), Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1, ZIndex = Z + 9 })
		round(shackle)
		stroke(shackle, CREAM, 2)
		local body = make("Frame", badge, { Name = "LockBody", Position = UDim2.fromOffset(7, 13), Size = UDim2.fromOffset(16, 11),
			BackgroundColor3 = CREAM, BorderSizePixel = 0, ZIndex = Z + 10 })
		round(body, UDim.new(0, 3))
	end
	local function buildCrown(badge)
		make("Frame", badge, { Name = "CrownBase", Position = UDim2.fromOffset(6, 18), Size = UDim2.fromOffset(18, 5),
			BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = Z + 9 })
		for _, x in ipairs({ 6, 12, 18 }) do
			make("Frame", badge, { Name = "CrownPoint", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, 12), Size = UDim2.fromOffset(6, 6),
				Rotation = 45, BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = Z + 9 })
		end
	end
	local function badge(parent, name, color)
		local b = make("Frame", parent, { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
			BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = Z + 8, Visible = false })
		round(b)
		stroke(b, INK, 2)
		return b
	end

	local stops = {}
	local selected = nil
	local lastCurrent = nil
	local refresh -- set below

	for i = 1, Road.STOPS do
		local button = make("TextButton", frame, { Name = "Stop" .. i, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, ZIndex = Z + 4 }) -- strips: a clear tap target, not a fade
		local glow = make("Frame", button, { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(Road.GLOW, Road.GLOW), BackgroundColor3 = GOLD, BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = Z + 4, Visible = false })
		round(glow)
		local disc = make("Frame", button, { Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = PARCH, BorderSizePixel = 0, ZIndex = Z + 5, Active = false })
		round(disc)
		local ring = stroke(disc, GOLD_DARK, 3)
		local icon = label(disc, { Name = "Icon", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = INK, TextSize = 22, ZIndex = Z + 6 })
		local art = make("ImageLabel", disc, { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop,
			ZIndex = Z + 7, Visible = false, Active = false })
		round(art)
		local dim = make("Frame", disc, { Name = "Dim", BackgroundColor3 = Color3.fromRGB(20, 14, 10), BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1),
			BorderSizePixel = 0, ZIndex = Z + 8, Visible = false, Active = false })
		round(dim)
		local check = badge(button, "Check", GOLD)
		check.Position = UDim2.new(0.5, 0, 0.5, 0)
		buildCheck(check)
		local lock = badge(button, "Lock", Color3.fromRGB(70, 56, 46))
		buildLock(lock)
		local crown
		if i == Road.STOPS then
			crown = badge(button, "Crown", GOLD)
			buildCrown(crown)
			crown.Visible = true
		end
		button.MouseButton1Click:Connect(function()
			playClick()
			selected = i
			refresh()
		end)
		stops[i] = { button = button, glow = glow, disc = disc, ring = ring, icon = icon, art = art, dim = dim, check = check, lock = lock, crown = crown }
	end

	-- the "You are here" arrow: a gold pill with a small diamond pointing at the stop; it bobs toward the stop
	local marker = make("Frame", frame, { Name = "YouAreHere", BackgroundTransparency = 1, ZIndex = Z + 12, Visible = false, Active = false })
	local pill = make("Frame", marker, { Name = "Pill", BackgroundColor3 = GOLD, BorderSizePixel = 0, ZIndex = Z + 13, Active = false })
	round(pill, UDim.new(0, 12))
	stroke(pill, Color3.fromRGB(120, 84, 36), 2)
	local pillText = label(pill, { Name = "Text", Text = Road.MARKER_TEXT, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = INK, ZIndex = Z + 14, TextWrapped = false })
	local tip = make("Frame", marker, { Name = "Tip", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(13, 13), Rotation = 45,
		BackgroundColor3 = GOLD, BorderSizePixel = 0, ZIndex = Z + 12, Active = false })
	local markerRest, markerDir = UDim2.new(), Vector2.new(0, 0)

	local function nameLabel(key)
		local l = label(frame, { Name = key, BackgroundColor3 = Color3.fromRGB(28, 18, 10), BackgroundTransparency = 0.18, Visible = false,
			TextXAlignment = Enum.TextXAlignment.Center, ZIndex = Z + 12 })
		round(l, UDim.new(0, 10))
		return l
	end
	local nameCurrent, nameNext = nameLabel("CurrentName"), nameLabel("NextName")
	nameCurrent.TextColor3 = GOLD

	-- ===== The one card for the selected stop =====
	local card = make("Frame", frame, { Name = "Card", BackgroundColor3 = PARCH, BorderSizePixel = 0, ZIndex = Z + 3, Active = false })
	round(card, UDim.new(0, 14))
	stroke(card, GOLD_DARK, 3)
	local cardPic = make("Frame", card, { Name = "Pic", BackgroundColor3 = Color3.fromRGB(200, 176, 128), BorderSizePixel = 0, ZIndex = Z + 4, Active = false })
	round(cardPic, UDim.new(0, 12))
	stroke(cardPic, GOLD_DARK, 2)
	local cardIcon = label(cardPic, { Name = "Icon", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = INK, TextSize = 26, ZIndex = Z + 5 })
	local cardArt = make("ImageLabel", cardPic, { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop,
		ZIndex = Z + 6, Visible = false, Active = false })
	round(cardArt, UDim.new(0, 12))
	local cardName = label(card, { Name = "Name", TextColor3 = INK, ZIndex = Z + 4, TextWrapped = false })
	local cardChip = make("Frame", card, { Name = "ChipIcon", BackgroundColor3 = Color3.fromRGB(214, 70, 60), BorderSizePixel = 0, ZIndex = Z + 4, Active = false })
	round(cardChip)
	stroke(cardChip, CREAM, 3)
	local chipCore = make("Frame", cardChip, { Name = "Core", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.42, 0.42), BackgroundColor3 = CREAM, BorderSizePixel = 0, ZIndex = Z + 5, Active = false })
	round(chipCore)
	local cardTarget = label(card, { Name = "Target", TextColor3 = INK, ZIndex = Z + 4, TextWrapped = false })
	local cardText = label(card, { Name = "Sentence", Font = Enum.Font.Gotham, TextColor3 = INK, ZIndex = Z + 4, TextYAlignment = Enum.TextYAlignment.Top })

	-- ===== Layout =====
	local L = nil
	local function frameSize()
		local s = frame.AbsoluteSize
		if s.X > 0 and s.Y > 0 then return s.X, s.Y end
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(844, 390)
		return v.X, v.Y
	end

	local function drawRoad()
		for _, p in ipairs(pieces) do p.edge:Destroy() p.fill:Destroy() end
		pieces = {}
		local pts = L.road
		local per = 6
		for k = 1, #pts - 1 do
			local a, b = pts[k], pts[k + 1]
			local dx, dy = b.x - a.x, b.y - a.y
			local len = math.sqrt(dx * dx + dy * dy)
			local rot = math.deg(math.atan2(dy, dx))
			local function piece(name, thick, color, z)
				return make("Frame", roadLayer, { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, BackgroundColor3 = color, ZIndex = z,
					Position = UDim2.fromOffset((a.x + b.x) / 2, (a.y + b.y) / 2), Size = UDim2.fromOffset(len + thick * 0.9, thick), Rotation = rot, Active = false })
			end
			local edge = piece("RoadEdge", L.roadWidth + 6, Color3.fromRGB(70, 48, 28), Z + 1)
			round(edge)
			local fill = piece("RoadFill", L.roadWidth, DIRT, Z + 2)
			round(fill)
			pieces[#pieces + 1] = { edge = edge, fill = fill, stop = math.floor((k - 1) / per) + 1 }
		end
	end

	local function layout()
		local w, h = frameSize()
		L = Road.compute(w, h)
		place(bar, L.bar)
		place(title, L.title)
		place(nightText, L.night)
		place(moreButton, { x = L.more.x, y = L.more.y, w = L.more.w, h = L.more.h })
		place(closeButton, L.close)
		title.TextSize, nightText.TextSize = L.titleSize, L.body
		moreButton.TextSize, closeButton.TextSize = L.body, L.titleSize
		nightText.TextXAlignment = Enum.TextXAlignment.Left
		for i, s in ipairs(stops) do
			place(s.button, L.stops[i].rect)
			s.icon.TextSize = math.max(15, math.floor(L.stopSize * 0.3))
			s.check.Position = UDim2.new(0.5, math.floor(L.stopSize * 0.33), 0.5, math.floor(L.stopSize * 0.33))
			s.lock.Position = s.check.Position
			if s.crown then s.crown.Position = UDim2.new(0.5, math.floor(L.stopSize * 0.33), 0.5, -math.floor(L.stopSize * 0.33)) end
		end
		place(card, L.card)
		for _, pair in ipairs({ { cardPic, L.cardPic }, { cardName, L.cardName }, { cardChip, L.cardChip }, { cardTarget, L.cardTarget }, { cardText, L.cardText } }) do
			place(pair[1], Road.within(L.card, pair[2])) -- the card's children sit in the card, not on the screen
		end
		cardName.TextSize, cardTarget.TextSize, cardText.TextSize = L.nameSize, L.body, L.body
		cardIcon.TextSize = L.nameSize + 8
		pillText.TextSize = L.body
		nameCurrent.TextSize, nameNext.TextSize = L.body, L.body
		drawRoad()
	end

	-- ===== Data =====
	local function stopName(i, state)
		local route = state and state.worldRoute
		local pick = type(route) == "table" and WorldMapView.Stops[route[i] or ""]
		return (pick and pick.name) or JourneyMap.Nights[i].name
	end
	local function targetFor(i, state)
		local ok, value = pcall(function()
			local RunStateEngine = require(Engine:WaitForChild("RunState"))
			return MapSelectRules.targetFor(i, state and state.night or 1, state and state.round, state and state.roundTargets, RunStateEngine.targetScoreFor)
		end)
		return ok and value or nil
	end

	local pulses = {} -- running tweens (cancelled on hide)
	local function stopMotion()
		for _, t in ipairs(pulses) do t:Cancel() end
		pulses = {}
		if markerRest then marker.Position = markerRest end
	end
	local function startMotion()
		stopMotion()
		if calm() or not marker.Visible then return end
		local bounce = seconds("roadBounce")
		if bounce > 0 then
			local to = UDim2.new(markerRest.X.Scale, markerRest.X.Offset + markerDir.X * Road.BOUNCE, markerRest.Y.Scale, markerRest.Y.Offset + markerDir.Y * Road.BOUNCE)
			local t = TweenService:Create(marker, TweenInfo.new(bounce, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Position = to })
			t:Play()
			pulses[#pulses + 1] = t
		end
		local glowT = seconds("roadGlow")
		if glowT > 0 then
			for _, s in ipairs(stops) do
				if s.glow.Visible then
					local t = TweenService:Create(s.glow, TweenInfo.new(glowT, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.88 })
					t:Play()
					pulses[#pulses + 1] = t
				end
			end
		end
	end

	local function placeMarker(m)
		if not m then
			marker.Visible = false
			return
		end
		marker.Visible = true
		local r = m.rect
		markerRest = UDim2.fromOffset(r.x, r.y)
		marker.Position = markerRest
		marker.Size = UDim2.fromOffset(r.w, r.h)
		local pw, ph, arrow = m.pill.w, m.pill.h, m.arrow
		if m.side == "above" then
			pill.Position, pill.Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(pw, ph)
			tip.Position = UDim2.fromOffset(m.tip or pw / 2, ph + arrow / 2 - 3)
			markerDir = Vector2.new(0, 1)
		elseif m.side == "below" then
			pill.Position, pill.Size = UDim2.fromOffset(0, arrow), UDim2.fromOffset(pw, ph)
			tip.Position = UDim2.fromOffset(m.tip or pw / 2, arrow / 2 + 3)
			markerDir = Vector2.new(0, -1)
		elseif m.side == "right" then
			pill.Position, pill.Size = UDim2.fromOffset(arrow, 0), UDim2.fromOffset(pw, ph)
			tip.Position = UDim2.fromOffset(arrow / 2 + 3, m.tip or ph / 2)
			markerDir = Vector2.new(-1, 0)
		else
			pill.Position, pill.Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(pw, ph)
			tip.Position = UDim2.fromOffset(pw + arrow / 2 - 3, m.tip or ph / 2)
			markerDir = Vector2.new(1, 0)
		end
	end

	local function setName(lbl, item, text)
		if not item then
			lbl.Visible = false
			return
		end
		lbl.Visible = true
		lbl.Text = text
		place(lbl, item.rect)
	end

	refresh = function()
		if not L then layout() end
		local state = deps.getLatestState()
		local states = Road.stopStates(state)
		local current = Road.currentStop(state)
		local nextStop = current and current < Road.STOPS and current + 1 or nil
		if current ~= lastCurrent or selected == nil then
			selected = Road.defaultSelection(state) -- the card follows the player on to a new Night
			lastCurrent = current
		end
		nightText.Text = Road.nightText(state)
		local backId = ContentArt.getImageId("map_regions", "region_road") or ContentArt.getImageId("map_regions", "region_tavern")
		backdrop.Visible = backId ~= nil
		if backId then backdrop.Image = backId end

		local names = {}
		for i = 1, Road.STOPS do names[i] = stopName(i, state) end
		for i, s in ipairs(stops) do
			local st = states[i]
			local info = JourneyMap.Nights[i]
			local artId = info.art and ContentArt.getImageId("map_nodes", info.art) or nil
			s.art.Visible = artId ~= nil
			if artId then s.art.Image = artId end
			s.icon.Text = info.icon or ""
			s.icon.Visible = artId == nil
			s.dim.Visible = st == "locked"
			s.check.Visible = st == "done"
			s.lock.Visible = st == "locked"
			s.glow.Visible = st == "current"
			s.ring.Color = (st == "current") and GOLD or ((st == "done") and TRAVELLED or Color3.fromRGB(110, 96, 84))
			s.ring.Thickness = (selected == i) and 5 or ((st == "current") and 4 or 3)
			if selected == i and st ~= "current" then s.ring.Color = CREAM end
		end
		for _, p in ipairs(pieces) do
			local travelled = p.stop <= (Road.clearedCount(state))
			p.fill.BackgroundColor3 = travelled and TRAVELLED or DIRT
			p.fill.BackgroundTransparency = travelled and 0 or 0.25
		end

		local P = Road.place(L, current, nextStop, names)
		placeMarker(P.marker)
		setName(nameCurrent, P.current, current and names[current] or "")
		setName(nameNext, P.nextStop, nextStop and names[nextStop] or "")

		-- the one friendly card
		local i = selected
		local info = JourneyMap.Nights[i]
		local target = targetFor(i, state)
		local content = Road.cardContent(state, i, names[i], info.description, target)
		cardName.Text, cardTarget.Text, cardText.Text = content.name, content.target, content.sentence
		cardChip.Visible = target ~= nil
		local artId = info.art and ContentArt.getImageId("map_nodes", info.art) or nil
		cardArt.Visible = artId ~= nil
		if artId then cardArt.Image = artId end
		cardIcon.Text = info.icon or ""
		cardIcon.Visible = artId == nil
		startMotion()
	end

	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if frame.Visible then
			layout()
			refresh()
		end
	end)

	return {
		frame = frame,
		layout = layout,
		refresh = function()
			if frame.Visible then refresh() end
		end,
		setShown = function(shown)
			frame.Visible = shown
			if not shown then
				stopMotion()
				return
			end
			selected = nil
			lastCurrent = nil
			layout()
			refresh()
		end,
	}
end
