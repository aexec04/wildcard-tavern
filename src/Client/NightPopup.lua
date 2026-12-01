--[[
	Client/NightPopup.lua
	The "This Night" popup: what a tap on the small map button (Round Select, narrow or short windows) opens. A parchment panel with the
	gold frame and the set title band floats over the DIMMED game (plain 45 percent black, no stripes, no stage): a round picture of
	the stop, "Night 3 of 8" in big letters with the place under it, ONE friendly line about what is next, a row of small night pips
	(the current one glows), then two buttons: Open the Map and Close. The Night rule notes and the event plates (Night Market, side
	stops, the Shrine) ride in a small scrolling area under the pips, only on the Nights that have them.

	Rects come from Engine/NightPopupLayout (tested at phone, tablet and desktop sizes), words from Engine/MapStripRules.friendly.
	Pops in with the shared Engine/PopMotion plan: instant on a tab or overlay switch and in Calm mode. Text 15 px or larger, buttons 48 px.
	Built once by Client/MapStrip: require(NightPopup)({ root, roundCorner, playClickSfx, openMap }) ->
	  { backdrop, panel, eventRow, show(info), hide(), relayout(), isOpen() }; info = { words, stopArt, badges, events }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Layout = require(Engine:WaitForChild("NightPopupLayout"))
local PopMotion = require(Engine:WaitForChild("PopMotion"))

local INK = Color3.fromRGB(60, 40, 22)
local PARCHMENT = Color3.fromRGB(226, 204, 160)
local PARCHMENT_LOW = Color3.fromRGB(205, 180, 135)
local WOOD = Color3.fromRGB(86, 58, 34)
local BRASS = Color3.fromRGB(200, 165, 90)
local GOLD = Color3.fromRGB(236, 190, 70)
local CREAM = Color3.fromRGB(250, 240, 220)
local DIM = 0.45 -- the game stays visible behind: plain black at 45 percent

local Z = 30

return function(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local playClickSfx = deps.playClickSfx or function() end
	local openMap = deps.openMap or function() end
	local M = {}

	local backdrop = Instance.new("Frame") -- a "...Backdrop" locks the table hit areas while it is up (InputGuard)
	backdrop.Name = "MapStripBackdrop"
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = DIM
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = Z - 2
	backdrop.Visible = false
	backdrop.Parent = root
	pcall(function() require(script.Parent.ModalStage).gateOnly(backdrop) end) -- counts as an open modal and sinks clicks, draws no stage (the game shows through)

	local panel = Instance.new("Frame")
	panel.Name = "MapStripWindow"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(Layout.MAX_W, 300)
	panel.BackgroundColor3 = PARCHMENT
	panel.BorderSizePixel = 0
	panel.Active = true -- the panel body sinks clicks
	panel.ZIndex = Z
	panel.Parent = backdrop
	roundCorner(panel, 16)
	do
		local shade = Instance.new("UIGradient") -- colour only, never transparency
		shade.Rotation = 90
		shade.Color = ColorSequence.new(Color3.new(1, 1, 1), PARCHMENT_LOW:Lerp(Color3.new(1, 1, 1), 0.2))
		shade.Parent = panel
		local edge = Instance.new("UIStroke")
		edge.Color = BRASS
		edge.Thickness = 3
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Parent = panel
	end
	local scale = Instance.new("UIScale")
	scale.Parent = panel

	-- title strip: a solid wood plate (so the title reads even in the Classic look), the set band over it
	local woodBand = Instance.new("Frame")
	woodBand.Name = "TitlePlate"
	woodBand.BackgroundColor3 = WOOD
	woodBand.BorderSizePixel = 0
	woodBand.Active = false
	woodBand.ZIndex = Z + 1
	woodBand.Parent = panel
	roundCorner(woodBand, 8)
	do
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 1.5
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = woodBand
	end
	local setBand
	pcall(function() setBand = require(script.Parent.TitleBand).attach(panel, { z = Z + 2 }) end)

	local function label(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham
		l.TextSize = 16
		l.TextColor3 = INK
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.Active = false
		l.ZIndex = Z + 4
		for k, v in pairs(props) do l[k] = v end
		l.Parent = parent
		return l
	end

	local titleLabel = label(panel, {
		Name = "Title", Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = Layout.TEXT.band, TextColor3 = CREAM,
		Text = "This Night", ZIndex = Z + 4,
	})

	local iconRing = Instance.new("Frame")
	iconRing.Name = "StopPicture"
	iconRing.BackgroundColor3 = Color3.fromRGB(60, 44, 30)
	iconRing.BorderSizePixel = 0
	iconRing.Active = false
	iconRing.ClipsDescendants = true
	iconRing.ZIndex = Z + 2
	iconRing.Parent = panel
	roundCorner(iconRing, 100)
	do
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 3
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = iconRing
	end
	local nightLabel = label(panel, { Name = "NightWords", Font = Enum.Font.GothamBold, TextSize = Layout.TEXT.title, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local placeLabel = label(panel, { Name = "PlaceName", Font = Enum.Font.GothamMedium, TextSize = Layout.TEXT.place, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local nextLabel = label(panel, { Name = "NextLine", Font = Enum.Font.GothamMedium, TextSize = Layout.TEXT.next, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center })
	local pipHolder = Instance.new("Frame")
	pipHolder.Name = "NightPips"
	pipHolder.BackgroundTransparency = 1
	pipHolder.Active = false
	pipHolder.Size = UDim2.fromScale(1, 1)
	pipHolder.ZIndex = Z + 2
	pipHolder.Parent = panel

	local extras = Instance.new("ScrollingFrame")
	extras.Name = "Extras"
	extras.BackgroundTransparency = 1
	extras.BorderSizePixel = 0
	extras.ScrollBarThickness = 4
	extras.ScrollBarImageColor3 = WOOD
	extras.ScrollingDirection = Enum.ScrollingDirection.Y
	extras.ClipsDescendants = true
	extras.ZIndex = Z + 2
	extras.Visible = false
	extras.Parent = panel
	local eventRow = Instance.new("Frame") -- the event plates of the map strip ride here (MapStrip parents its event host to this)
	eventRow.Name = "EventRow"
	eventRow.BackgroundTransparency = 1
	eventRow.Size = UDim2.new(1, 0, 0, Layout.EVENT_PLATE)
	eventRow.ZIndex = Z + 3
	eventRow.Visible = false
	eventRow.Parent = extras
	local notes = Instance.new("Folder")
	notes.Name = "Notes"
	notes.Parent = extras

	local function actionButton(kind, name, text)
		local TavernKit = require(script.Parent.TavernKit)
		local b = kind == "primary" and TavernKit.primaryButton(panel, text) or TavernKit.secondaryButton(panel, text)
		b.Name = name
		b.TextSize = Layout.TEXT.button
		b.ZIndex = Z + 4
		return b
	end
	local openButton = actionButton("primary", "OpenMap", "Open the Map")
	local closeButton = actionButton("secondary", "CloseModal", "Close")

	local shown, tweens = false, {}
	local lastInfo
	local function cancelTweens()
		for _, t in ipairs(tweens) do pcall(function() t:Cancel() end) end
		tweens = {}
	end
	function M.hide()
		cancelTweens()
		shown = false
		backdrop.Visible = false
	end
	function M.isOpen() return shown and backdrop.Visible end

	openButton.MouseButton1Click:Connect(function()
		playClickSfx()
		M.hide()
		openMap()
	end)
	closeButton.MouseButton1Click:Connect(function()
		playClickSfx()
		M.hide()
	end)
	require(script.Parent.PopupDismiss).attach(backdrop, {
		panel = panel, policy = "dismiss", button = true, close = M.hide, -- Escape and a click outside act like Close
	})

	local function size()
		local s = root.AbsoluteSize
		if s.X > 0 and s.Y > 0 then return s.X, s.Y end
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize.X or 1280, cam and cam.ViewportSize.Y or 720
	end

	local function place(r, inst)
		inst.Position = UDim2.fromOffset(r.x, r.y)
		inst.Size = UDim2.fromOffset(r.w, r.h)
	end

	local function drawIcon(info)
		for _, c in ipairs(iconRing:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		local id
		if info.stopArt then
			pcall(function() id = require(Engine:WaitForChild("ContentArt")).getImageId("map_nodes", info.stopArt) end)
		end
		if id then
			local img = Instance.new("ImageLabel")
			img.Name = "Art"
			img.BackgroundTransparency = 1
			img.Active = false
			img.Image = id
			img.ScaleType = Enum.ScaleType.Crop
			img.Size = UDim2.fromScale(1, 1)
			img.ZIndex = Z + 3
			img.Parent = iconRing
		else -- a drawn moon, so a missing picture never leaves a hole
			local disc = Instance.new("Frame")
			disc.Name = "Moon"
			disc.BackgroundColor3 = GOLD
			disc.BorderSizePixel = 0
			disc.Size = UDim2.fromScale(0.6, 0.6)
			disc.Position = UDim2.fromScale(0.2, 0.2)
			disc.Active = false
			disc.ZIndex = Z + 3
			disc.Parent = iconRing
			roundCorner(disc, 100)
			local bite = Instance.new("Frame")
			bite.BackgroundColor3 = Color3.fromRGB(60, 44, 30)
			bite.BorderSizePixel = 0
			bite.Size = UDim2.fromScale(0.45, 0.45)
			bite.Position = UDim2.fromScale(0.42, 0.18)
			bite.Active = false
			bite.ZIndex = Z + 4
			bite.Parent = iconRing
			roundCorner(bite, 100)
		end
	end

	local function drawPips(lay, night)
		for _, c in ipairs(pipHolder:GetChildren()) do c:Destroy() end
		for i, r in ipairs(lay.pips) do
			local cell = Instance.new("Frame")
			cell.Name = "Pip" .. i
			cell.BackgroundTransparency = 1
			cell.Active = false
			cell.Position = UDim2.fromOffset(r.x, r.y)
			cell.Size = UDim2.fromOffset(r.w, r.h)
			cell.ZIndex = Z + 3
			cell.Parent = pipHolder
			local now = (i == night)
			local d = now and Layout.PIP_NOW - 6 or Layout.PIP
			if now then -- the glow: a soft gold ring behind the bright pip
				local glow = Instance.new("Frame")
				glow.Name = "Glow"
				glow.AnchorPoint = Vector2.new(0.5, 0.5)
				glow.Position = UDim2.fromScale(0.5, 0.5)
				glow.Size = UDim2.fromOffset(Layout.PIP_NOW, Layout.PIP_NOW)
				glow.BackgroundColor3 = GOLD
				glow.BackgroundTransparency = 0.6
				glow.BorderSizePixel = 0
				glow.Active = false
				glow.ZIndex = Z + 3
				glow.Parent = cell
				roundCorner(glow, 100)
			end
			local pip = Instance.new("Frame")
			pip.Name = "Dot"
			pip.AnchorPoint = Vector2.new(0.5, 0.5)
			pip.Position = UDim2.fromScale(0.5, 0.5)
			pip.Size = UDim2.fromOffset(d, d)
			pip.BorderSizePixel = 0
			pip.Active = false
			pip.ZIndex = Z + 4
			pip.BackgroundColor3 = now and GOLD or (i < night and Color3.fromRGB(176, 128, 52) or Color3.fromRGB(120, 92, 62))
			pip.Parent = cell
			roundCorner(pip, 100)
			local s = Instance.new("UIStroke")
			s.Color = now and Color3.fromRGB(255, 240, 170) or Color3.fromRGB(86, 58, 34)
			s.Thickness = now and 3 or 1.5
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Parent = pip
		end
	end

	-- Draws the popup for `info` at the current window size (no motion): called on open and when the window changes size.
	local function render(info)
		local w, h = size()
		local words = info.words
		local badges = info.badges or {}
		local lay = Layout.layout(w, h, {
			pips = (words.total and words.total <= 12) and words.total or 0, badges = #badges, events = info.events or 0, nextChars = utf8.len(words.nextLine) or #words.nextLine,
		})
		M.layoutNow = lay
		panel.Size = UDim2.fromOffset(lay.panel.w, lay.panel.h)
		place(lay.band, woodBand)
		if setBand then setBand.Size = UDim2.new(1, -8, 0, lay.band.h) end
		titleLabel.Size = UDim2.fromOffset(lay.band.w, lay.band.h)
		titleLabel.Position = UDim2.fromOffset(lay.band.x, lay.band.y)
		titleLabel.TextSize = Layout.TEXT.band
		place(lay.icon, iconRing)
		drawIcon(info)
		place(lay.title, nightLabel)
		nightLabel.TextSize = lay.compact and Layout.TEXT.titleCompact or Layout.TEXT.title
		nightLabel.Text = words.nightLine
		place(lay.place, placeLabel)
		placeLabel.Text = words.place
		place(lay.nextLine, nextLabel)
		nextLabel.Text = words.nextLine
		drawPips(lay, words.night)
		place(lay.buttons.open, openButton)
		place(lay.buttons.close, closeButton)
		-- notes and event plates
		for _, c in ipairs(notes:GetChildren()) do c:Destroy() end
		if lay.extras then
			extras.Visible = true
			place(lay.extras, extras)
			local y = 0
			if (info.events or 0) > 0 then
				eventRow.Visible = true
				eventRow.Position = UDim2.fromOffset(0, 0)
				y = Layout.EVENT_PLATE + Layout.NOTE_GAP
			else
				eventRow.Visible = false
			end
			for i, b in ipairs(badges) do
				local chip = label(notes, {
					Name = "Note" .. i, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, -8, 0, Layout.NOTE_H), Font = Enum.Font.Gotham,
					TextSize = Layout.TEXT.note, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = b.text, ZIndex = Z + 3,
					BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(238, 222, 184), TextXAlignment = Enum.TextXAlignment.Left,
				})
				roundCorner(chip, 8)
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
				pad.Parent = chip
				y = y + Layout.NOTE_H + Layout.NOTE_GAP
			end
			extras.CanvasSize = UDim2.fromOffset(0, y)
			extras.ScrollBarThickness = y > lay.extras.h and 4 or 0
		else
			extras.Visible = false
			eventRow.Visible = false
		end
	end

	function M.relayout()
		if shown and backdrop.Visible and lastInfo then render(lastInfo) end
	end
	function M.update(info) -- the strip's lines changed while the popup is up
		lastInfo = info
		if shown and backdrop.Visible then render(info) end
	end

	function M.show(info)
		lastInfo = info
		cancelTweens()
		render(info)
		shown = true
		backdrop.Visible = true
		panel.Position = UDim2.fromScale(0.5, 0.5)
		local ClientSettings = require(script.Parent.ClientSettings)
		local switching = false
		pcall(function() switching = require(script.Parent.OverlayManager).switching() end)
		local plan = PopMotion.plan(ClientSettings.get("reduceShake") == true, false, ClientSettings.get("animSpeed") == "fast", switching)
		if not plan.animate then -- Calm mode and a tab switch: simply there
			backdrop.BackgroundTransparency = DIM
			scale.Scale = 1
			return
		end
		backdrop.BackgroundTransparency = PopMotion.startTransparency(DIM)
		scale.Scale = plan.fromScale
		panel.Position = UDim2.new(0.5, 0, 0.5, plan.slide)
		local info1 = TweenInfo.new(plan.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tweens = {
			TweenService:Create(backdrop, info1, { BackgroundTransparency = DIM }),
			TweenService:Create(scale, info1, { Scale = 1 }),
			TweenService:Create(panel, info1, { Position = UDim2.fromScale(0.5, 0.5) }),
		}
		for _, t in ipairs(tweens) do t:Play() end
	end

	M.backdrop, M.panel, M.eventRow = backdrop, panel, eventRow
	return M
end
