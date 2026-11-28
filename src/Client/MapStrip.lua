--[[
	Client/MapStrip.lua
	The ONE slim strip on Round Select, centred under the subtitle (rects: Engine/RoundStripLayout, wording: Engine/MapStripRules):

	  rule badges (the Night boon and other Night rules, icon plus a 2 word label)  |  the current stop (painted icon and name)  |
	  a tiny road with the hero dot and the next event stop  |  event icon plates (Night Market, side stops, the Shrine; only on the Nights
	  they exist)  |  a map button that opens the full Tavern Map (OverlayManager "journey").

	One tooltip at a time, standing in the header row beside the subtitle (never over the title, the subtitle, the Tips plate, the cards or their
	tags). A window under 1400 x 800 collapses the strip to one 44 px map button with a count badge; a tap opens a modal on ModalStage that holds
	the same lines, the event plates and the map button.
	The post-Night walk lives in Client/MapBeat (Heartbeat driven, skippable, 6 s hard timeout, Calm snaps to the end).

	Built once by RoundSelect.lua: require(MapStrip)({ root, roundCorner, playClickSfx, header }) -> { update(state), relayout(), eventHost, strip }.
	header() returns the title text and the subtitle text. Event plates made by SideStopPanel and MapEventPanel are parented to M.eventHost and
	placed here; each carries a "TipText" attribute for the tooltip. Text is 15 px or larger, tap targets 44 px. No tween anywhere, so Calm mode and
	Reduce motion need nothing extra. The strip only reads state; nothing here talks to the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Layout = require(Engine:WaitForChild("RoundStripLayout"))

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(246, 232, 198)
local WOOD = Color3.fromRGB(58, 40, 26)
local BRASS = Color3.fromRGB(200, 160, 84)
local GOLD = Color3.fromRGB(222, 182, 104)
local ROAD = Color3.fromRGB(140, 104, 62)
local PARCHMENT = Color3.fromRGB(222, 198, 150)

return function(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local playClickSfx = deps.playClickSfx or function() end
	local headerTexts = deps.header or function() return "", "" end

	local function text(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Merriweather
		l.TextSize = 15
		l.TextColor3 = CREAM
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.Active = false
		for k, v in pairs(props) do l[k] = v end
		l.Parent = parent
		return l
	end

	-- a dark wood plate with gold trim (the Round Select plate look); the flat fill is the whole look, so it never depends on a picture loading
	local function plate(parent, name, r, z)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AutoButtonColor = false
		b.Text = ""
		b.BackgroundColor3 = WOOD
		b.BorderSizePixel = 0
		b.Position = UDim2.fromOffset(r.x, r.y)
		b.Size = UDim2.fromOffset(r.w, r.h)
		b.ZIndex = z or 9
		b.Parent = parent
		roundCorner(b, 8)
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 2
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = b
		return b
	end

	-- a painted icon (existing art) with a drawn fallback (a moon or a gold diamond) so a missing picture never leaves a hole
	local function icon(parent, category, key, r, kind, z)
		local holder = Instance.new("Frame")
		holder.Name = "Icon"
		holder.BackgroundTransparency = 1
		holder.Active = false
		holder.Position = UDim2.fromOffset(r.x, r.y)
		holder.Size = UDim2.fromOffset(r.w, r.h)
		holder.ZIndex = z or 10
		holder.Parent = parent
		local id
		pcall(function() id = require(Engine:WaitForChild("ContentArt")).getImageId(category, key) end)
		if id then
			local img = Instance.new("ImageLabel")
			img.Name = "Art"
			img.BackgroundTransparency = 1
			img.Active = false
			img.Image = id
			img.ScaleType = Enum.ScaleType.Fit
			img.Size = UDim2.fromScale(1, 1)
			img.ZIndex = (z or 10) + 1
			img.Parent = holder
			roundCorner(img, 6)
		elseif kind == "moon" then
			local disc = Instance.new("Frame")
			disc.BackgroundColor3 = GOLD
			disc.BorderSizePixel = 0
			disc.Size = UDim2.fromScale(0.8, 0.8)
			disc.Position = UDim2.fromScale(0.1, 0.1)
			disc.ZIndex = (z or 10) + 1
			disc.Parent = holder
			roundCorner(disc, 100)
			local bite = Instance.new("Frame")
			bite.BackgroundColor3 = WOOD
			bite.BorderSizePixel = 0
			bite.Size = UDim2.fromScale(0.6, 0.6)
			bite.Position = UDim2.fromScale(0.42, 0.1)
			bite.ZIndex = (z or 10) + 2
			bite.Parent = holder
			roundCorner(bite, 100)
		else
			local d = Instance.new("Frame")
			d.BackgroundColor3 = GOLD
			d.BorderSizePixel = 0
			d.Rotation = 45
			d.Size = UDim2.fromScale(0.5, 0.5)
			d.Position = UDim2.fromScale(0.25, 0.25)
			d.ZIndex = (z or 10) + 1
			d.Parent = holder
			roundCorner(d, 4)
		end
		return holder
	end

	local function size()
		local s = root.AbsoluteSize
		if s.X > 0 and s.Y > 0 then return s.X, s.Y end
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize.X or 1280, cam and cam.ViewportSize.Y or 720
	end

	-- ===== strip =====
	local strip = Instance.new("Frame")
	strip.Name = "MapStrip"
	strip.BackgroundColor3 = WOOD
	strip.BorderSizePixel = 0
	strip.ZIndex = 8
	strip.Visible = false
	strip.Parent = root
	roundCorner(strip, 10)
	local stripEdge = Instance.new("UIStroke")
	stripEdge.Color = BRASS
	stripEdge.Thickness = 2
	stripEdge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stripEdge.Parent = strip
	pcall(function() require(script.Parent.TavernKit).painted(strip, "count_tab") end) -- the painted wood and gold frame, the flat look above if it does not load

	local parts = Instance.new("Frame") -- everything that is rebuilt on a state push lives here
	parts.Name = "StripParts"
	parts.BackgroundTransparency = 1
	parts.Active = false
	parts.Size = UDim2.fromScale(1, 1)
	parts.ZIndex = 9
	parts.Parent = strip
	local eventHost = Instance.new("Frame") -- the event plates of SideStopPanel and MapEventPanel are children of this
	eventHost.Name = "EventPlates"
	eventHost.BackgroundTransparency = 1
	eventHost.Active = false
	eventHost.Size = UDim2.fromScale(1, 1)
	eventHost.ZIndex = 9
	eventHost.Parent = strip

	-- ===== the one tooltip =====
	local tip = Instance.new("TextLabel")
	tip.Name = "StripTip"
	tip.BackgroundColor3 = WOOD
	tip.BorderSizePixel = 0
	tip.Font = Enum.Font.Merriweather
	tip.TextSize = 15
	tip.TextColor3 = CREAM
	tip.TextTransparency = 0
	tip.TextStrokeTransparency = 1
	tip.TextWrapped = true
	tip.TextTruncate = Enum.TextTruncate.AtEnd
	tip.Active = false
	tip.Visible = false
	tip.ZIndex = 40
	tip.Parent = root
	roundCorner(tip, 8)
	local tipEdge = Instance.new("UIStroke")
	tipEdge.Color = BRASS
	tipEdge.Thickness = 1.5
	tipEdge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	tipEdge.Parent = tip

	local lay, latest, active = nil, nil, false
	local rectOf = setmetatable({}, { __mode = "k" }) -- plate -> its strip relative rect
	local tipSubject = nil

	local function hideTip()
		tipSubject = nil
		tip.Visible = false
	end

	local function showTip(subject, str)
		if not (lay and lay.strip and strip.Visible) or not subject or str == nil or str == "" then hideTip() return end
		local r = rectOf[subject]
		if not r then hideTip() return end
		local w, h = size()
		local abs = Layout.rect(lay.strip.x + r.x, lay.strip.y + r.y, r.w, r.h)
		local at = Layout.tipRect(w, h, lay, abs, str)
		if not at then -- no clear slot in the header row: hang it under the strip (never happens at 1400 px wide or more)
			local tw, th = Layout.tipSize(300, str)
			at = Layout.rect(math.max(8, math.min(w - tw - 8, math.floor(abs.x + abs.w / 2 - tw / 2))), lay.strip.y + lay.strip.h + 6, tw, th)
		end
		tip.Text = str
		tip.Position = UDim2.fromOffset(at.x, at.y)
		tip.Size = UDim2.fromOffset(at.w, at.h)
		tipSubject = subject
		tip.Visible = true
	end

	-- hover or tap: one subject at a time; tapping the same subject again closes it (touch has no hover)
	local function bindTip(b, str)
		b.MouseEnter:Connect(function() showTip(b, str()) end)
		b.MouseLeave:Connect(function() if tipSubject == b then hideTip() end end)
	end

	-- ===== collapsed: one map button and a modal =====
	local button = Instance.new("TextButton")
	button.Name = "MapStripButton"
	button.AutoButtonColor = false
	button.Text = ""
	button.BackgroundColor3 = WOOD
	button.BorderSizePixel = 0
	button.ZIndex = 8
	button.Visible = false
	button.Parent = root
	roundCorner(button, 8)
	local buttonEdge = Instance.new("UIStroke")
	buttonEdge.Color = BRASS
	buttonEdge.Thickness = 2
	buttonEdge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	buttonEdge.Parent = button
	icon(button, "menu_icons", "menu_maptable", Layout.rect(6, 6, 32, 32), "diamond", 9)
	local countDot = Instance.new("TextLabel")
	countDot.Name = "Count"
	countDot.BackgroundColor3 = GOLD
	countDot.BorderSizePixel = 0
	countDot.Font = Enum.Font.GothamBold
	countDot.TextSize = 15
	countDot.TextColor3 = INK
	countDot.TextStrokeTransparency = 1
	countDot.AnchorPoint = Vector2.new(1, 0)
	countDot.Position = UDim2.new(1, -1, 0, 1)
	countDot.Size = UDim2.fromOffset(20, 20)
	countDot.Active = false
	countDot.ZIndex = 12
	countDot.Parent = button
	roundCorner(countDot, 10)

	local backdrop = Instance.new("Frame") -- a "...Backdrop" locks the table hit areas while it is up (InputGuard)
	backdrop.Name = "MapStripBackdrop"
	backdrop.BackgroundTransparency = 1
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = 28
	backdrop.Visible = false
	backdrop.Parent = root
	pcall(function() require(script.Parent.ModalStage).mount(backdrop, "event") end)
	local window = Instance.new("Frame")
	window.Name = "MapStripWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(480, 0)
	window.AutomaticSize = Enum.AutomaticSize.Y
	window.BackgroundColor3 = WOOD
	window.BorderSizePixel = 0
	window.ZIndex = 30
	window.Parent = backdrop
	roundCorner(window, 12)
	local winEdge = Instance.new("UIStroke")
	winEdge.Color = BRASS
	winEdge.Thickness = 3
	winEdge.Parent = window
	local winPad = Instance.new("UIPadding")
	winPad.PaddingTop, winPad.PaddingBottom, winPad.PaddingLeft, winPad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14), UDim.new(0, 14), UDim.new(0, 14)
	winPad.Parent = window
	local winList = Instance.new("UIListLayout")
	winList.Padding = UDim.new(0, 8)
	winList.SortOrder = Enum.SortOrder.LayoutOrder
	winList.Parent = window
	local winBody = Instance.new("Frame") -- the lines, rebuilt each time the modal opens
	winBody.Name = "Lines"
	winBody.BackgroundTransparency = 1
	winBody.Size = UDim2.new(1, 0, 0, 0)
	winBody.AutomaticSize = Enum.AutomaticSize.Y
	winBody.LayoutOrder = 1
	winBody.ZIndex = 31
	winBody.Parent = window
	local bodyList = Instance.new("UIListLayout")
	bodyList.Padding = UDim.new(0, 6)
	bodyList.SortOrder = Enum.SortOrder.LayoutOrder
	bodyList.Parent = winBody
	local eventRow = Instance.new("Frame") -- the event plates ride here while the strip is collapsed
	eventRow.Name = "EventRow"
	eventRow.BackgroundTransparency = 1
	eventRow.Size = UDim2.new(1, 0, 0, Layout.PLATE)
	eventRow.LayoutOrder = 2
	eventRow.ZIndex = 31
	eventRow.Visible = false
	eventRow.Parent = window
	local function winButton(name, label, order, onClick)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AutoButtonColor = true
		b.Text = label
		b.Font = Enum.Font.Merriweather
		b.TextSize = 17
		b.TextColor3 = CREAM
		b.BackgroundColor3 = Color3.fromRGB(110, 76, 44)
		b.BorderSizePixel = 0
		b.Size = UDim2.new(1, 0, 0, Layout.PLATE)
		b.LayoutOrder = order
		b.ZIndex = 31
		b.Parent = window
		roundCorner(b, 8)
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 2
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = b
		b.MouseButton1Click:Connect(function() playClickSfx() onClick() end)
		return b
	end

	local function closeModal()
		backdrop.Visible = false
	end
	local function openMap()
		closeModal()
		pcall(function() require(script.Parent.OverlayManager).open("journey") end)
	end
	winButton("OpenMap", "Open the Tavern Map", 3, openMap)
	winButton("CloseModal", "Close", 4, closeModal)
	require(script.Parent.PopupDismiss).attach(backdrop, {
		panel = window, policy = "dismiss", button = true, close = closeModal, -- Escape and a click outside act like Close
	})

	local function addLine(str, order, bold)
		text(winBody, {
			Name = "Line", LayoutOrder = order, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, Font = bold and Enum.Font.GothamBold or Enum.Font.Merriweather, Text = str, ZIndex = 32,
		})
	end

	local function openModal()
		for _, c in ipairs(winBody:GetChildren()) do
			if c:IsA("TextLabel") then c:Destroy() end
		end
		local spec = Layout.spec(latest)
		addLine("This Night", 1, true)
		addLine(spec.hereLine, 2)
		addLine(spec.nextLine, 3)
		for i, b in ipairs(spec.badges) do addLine(b.text, 10 + i) end
		backdrop.Visible = true
	end
	button.MouseButton1Click:Connect(function()
		playClickSfx()
		hideTip()
		openModal()
	end)

	-- ===== the post-Night walk =====
	local mapBeat = require(script.Parent.MapBeat)({ root = root, roundCorner = roundCorner })

	-- ===== build and place =====
	local shrinePlate -- an info plate owned here (the Shrine itself lives on the boon pick)

	local function clearParts()
		for _, c in ipairs(parts:GetChildren()) do c:Destroy() end
	end

	local function lift(p, on) -- plates ride above the modal while the strip is collapsed (ZIndex is absolute), and drop back afterwards
		if (p:GetAttribute("Lifted") == true) == on then return end
		p:SetAttribute("Lifted", on)
		local d = on and 24 or -24
		p.ZIndex = p.ZIndex + d
		for _, c in ipairs(p:GetDescendants()) do
			if c:IsA("GuiObject") then c.ZIndex = c.ZIndex + d end
		end
	end

	local function eventPlates()
		local list = {}
		for _, c in ipairs(eventHost:GetChildren()) do
			if c:IsA("GuiButton") and c.Visible then list[#list + 1] = c end
		end
		table.sort(list, function(a, b)
			if a.LayoutOrder ~= b.LayoutOrder then return a.LayoutOrder < b.LayoutOrder end
			return a.Name < b.Name
		end)
		return list
	end

	local function relayout()
		hideTip()
		if not active then
			strip.Visible, button.Visible = false, false
			return
		end
		local spec = Layout.spec(latest)
		-- the Shrine note plate, only on the Nights it exists
		local wantShrine = false
		for _, e in ipairs(spec.events) do
			if e.kind == "shrine" then wantShrine = e end
		end
		if wantShrine and not shrinePlate then
			shrinePlate = plate(eventHost, "ShrinePlate", Layout.rect(0, 0, Layout.PLATE, Layout.PLATE), 9)
			shrinePlate.LayoutOrder = 1000
			icon(shrinePlate, "map_nodes", "side_shrine", Layout.rect(6, 6, 32, 32), "diamond", 10)
			shrinePlate:SetAttribute("TipText", wantShrine.text)
		end
		if shrinePlate then
			shrinePlate.Visible = wantShrine ~= false
			if wantShrine then shrinePlate:SetAttribute("TipText", wantShrine.text) end
		end
		local plates = eventPlates()
		local titleText, subText = headerTexts()
		local w, h = size()
		local count = #spec.badges + #plates
		lay = Layout.layout(w, h, {
			badges = spec.badges, stopName = spec.stopName, hasNext = spec.hasNext, events = #plates, count = count,
			titleChars = utf8.len(titleText or "") or #(titleText or ""), subChars = utf8.len(subText or "") or #(subText or ""),
		})
		clearParts()
		if lay.strip then
			eventHost.Parent = strip
			eventRow.Visible = false
			button.Visible = false
			strip.Position = UDim2.fromOffset(lay.strip.x, lay.strip.y)
			strip.Size = UDim2.fromOffset(lay.strip.w, lay.strip.h)
			strip.Visible = true
			-- rule badges
			for i, r in ipairs(lay.badges) do
				local b = spec.badges[i]
				local label, tipText = b.label, b.text
				if i == Layout.MAX_BADGES and lay.overflow > 0 then
					label = "+" .. lay.overflow
					local names = {}
					for j = i, #spec.badges do names[#names + 1] = spec.badges[j].text end
					tipText = table.concat(names, "  ")
				end
				local p = plate(parts, "RuleBadge_" .. tostring(b.id), r, 9)
				rectOf[p] = r
				local holder = icon(p, b.art, b.artKey, Layout.rect(8, 8, Layout.ICON, Layout.ICON), "diamond", 10)
				if b.emoji and not holder:FindFirstChild("Art") and i ~= Layout.MAX_BADGES then
					holder:ClearAllChildren()
					text(holder, { Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 20, Text = b.emoji, ZIndex = 11 })
				end
				text(p, {
					Name = "Label", Position = UDim2.fromOffset(8 + Layout.ICON + 6, 0), Size = UDim2.new(1, -(8 + Layout.ICON + 6 + 6), 1, 0),
					TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Font = Enum.Font.Merriweather, Text = label, ZIndex = 10,
				})
				bindTip(p, function() return tipText end)
				p.MouseButton1Click:Connect(function() -- tap on touch: open this one, or close it when it is the one showing
					playClickSfx()
					if tipSubject == p then hideTip() else showTip(p, tipText) end
				end)
			end
			-- the current stop
			icon(parts, "map_nodes", spec.stopArt, lay.here.icon, "moon", 10)
			text(parts, {
				Name = "StopName", Position = UDim2.fromOffset(lay.here.text.x, lay.here.text.y), Size = UDim2.fromOffset(lay.here.text.w, lay.here.text.h),
				TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = spec.stopName, ZIndex = 10,
			})
			-- the tiny road: hero dot, the road, the next event stop
			local road = Instance.new("TextButton")
			road.Name = "Road"
			road.AutoButtonColor = false
			road.Text = ""
			road.BackgroundTransparency = 1
			road.Position = UDim2.fromOffset(lay.road.x, lay.road.y)
			road.Size = UDim2.fromOffset(lay.road.w, lay.road.h)
			road.ZIndex = 9
			road.Parent = parts
			rectOf[road] = lay.road
			local line = Instance.new("Frame")
			line.Name = "RoadLine"
			line.BackgroundColor3 = ROAD
			line.BorderSizePixel = 0
			line.AnchorPoint = Vector2.new(0, 0.5)
			line.Position = UDim2.new(0, 8, 0.5, 0)
			line.Size = UDim2.new(1, -16, 0, 6)
			line.Active = false
			line.ZIndex = 10
			line.Parent = road
			roundCorner(line, 3)
			local hero = Instance.new("Frame")
			hero.Name = "Hero"
			hero.BackgroundColor3 = GOLD
			hero.BorderSizePixel = 0
			hero.AnchorPoint = Vector2.new(0.5, 0.5)
			hero.Position = UDim2.new(0, 10, 0.5, 0)
			hero.Size = UDim2.fromOffset(16, 16)
			hero.Active = false
			hero.ZIndex = 12
			hero.Parent = road
			roundCorner(hero, 8)
			if spec.hasNext then
				local ev = icon(road, "map_nodes", "side_shrine", Layout.rect(lay.road.w - 36, 6, 32, 32), "diamond", 11)
				ev.Name = "NextStopIcon"
			end
			bindTip(road, function() return spec.nextLine end)
			road.MouseButton1Click:Connect(function()
				if tipSubject == road then hideTip() else showTip(road, spec.nextLine) end
			end)
			-- event plates
			for i, p in ipairs(plates) do
				local r = lay.events[i]
				p.Position, p.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
				rectOf[p] = r
				lift(p, false)
				if not p:GetAttribute("StripBound") then
					p:SetAttribute("StripBound", true)
					bindTip(p, function() return p:GetAttribute("TipText") end)
					p.MouseButton1Click:Connect(function()
						closeModal()
						if p.Name == "ShrinePlate" then
							local str = p:GetAttribute("TipText")
							if tipSubject == p then hideTip() else showTip(p, str) end
						end
					end)
				end
			end
			-- the map button
			local mb = plate(parts, "MapButton", lay.map, 9)
			rectOf[mb] = lay.map
			icon(mb, "menu_icons", "menu_maptable", Layout.rect(6, 6, 32, 32), "diamond", 10)
			bindTip(mb, function() return "Open the Tavern Map" end)
			mb.MouseButton1Click:Connect(function()
				playClickSfx()
				hideTip()
				pcall(function() require(script.Parent.OverlayManager).open("journey") end)
			end)
		else
			strip.Visible = false
			button.Position = UDim2.fromOffset(lay.button.x, lay.button.y)
			button.Size = UDim2.fromOffset(lay.button.w, lay.button.h)
			countDot.Text = tostring(count)
			countDot.Visible = count > 0
			button.Visible = true
			-- the event plates ride in the modal so they stay reachable
			eventHost.Parent = eventRow
			eventRow.Visible = #plates > 0
			for i, p in ipairs(plates) do
				p.Position, p.Size = UDim2.fromOffset((i - 1) * (Layout.PLATE + Layout.GAP), 0), UDim2.fromOffset(Layout.PLATE, Layout.PLATE)
				lift(p, true)
				if not p:GetAttribute("StripBound") then
					p:SetAttribute("StripBound", true)
					p.MouseButton1Click:Connect(closeModal)
				end
			end
		end
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if active then relayout() end end)

	local M = { strip = strip, button = button, eventHost = eventHost, backdrop = backdrop, tip = tip, relayout = relayout }
	M.layout = function() return lay end

	function M.update(state)
		active = type(state) == "table" and state.phase == "roundSelect"
		latest = state
		if not active then
			hideTip()
			strip.Visible, button.Visible, backdrop.Visible = false, false, false
			mapBeat.stop()
			return
		end
		relayout()
		mapBeat.update(state)
	end

	return M
end
