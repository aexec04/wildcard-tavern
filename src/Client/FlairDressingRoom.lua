--[[
	Client/FlairDressingRoom.lua
	The inside of the Flair panel, v2: three calm columns. Left, one tab per Flair category (taken from Flair.view, nothing
	hardcoded). Centre, a grid of solid flair tiles for the open category: one round icon each, the name and a status line
	on the tile (Equipped, Unlocked, or the unlock goal), locked pieces as muted silhouettes. Right, a preview plate with a
	live preview (name plate, score numbers, pop effect) and a detail card with Equip, Unequip, Preview and Buy. On phones
	the tabs become a row on top and the preview plate drops to the bottom. Nothing overlaps; text never sits on art.
	One art layer (flair_stage) sits behind the preview plate at very low opacity. One reusable tooltip lives on the
	ScreenGui, clamped on screen and kept off the live preview.
	"Reduce screen shake" skips every tween and loop. Data mapping and layout maths: Engine/FlairRoomLayout.lua (tested).
	Display only: the server validates equip and purchase (remotes EquipFlair, StorePurchase). Unequip equips the
	category's default piece.

	FlairDressingRoom.build(deps, panel) -> { closeButton, bundleButton, refresh(state), reset(), startStage(), stopStage(), hideTip() }
	deps: screenGui, roundCorner, polishButton, playClickSfx, particleBurst
]]

local Layers = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Layers"))
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")

local FlairDressingRoom = {}

function FlairDressingRoom.build(deps, panel)
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local Layout = require(Engine:WaitForChild("FlairRoomLayout"))
	local Scene = require(Engine:WaitForChild("FlairSceneLayout"))
	local TomeFallback = require(Engine:WaitForChild("TomeFallback"))
	local ContentArt = require(Engine:WaitForChild("ContentArt"))
	local ArtIcon = require(script.Parent.ArtIcon)
	local FlairFX = require(script.Parent.FlairFX)
	local ClientSettings = require(script.Parent.ClientSettings)
	local StorePanel = require(script.Parent.StorePanel)
	local Remotes = ReplicatedStorage:WaitForChild("Remotes")
	local EquipRemote = Remotes:WaitForChild("EquipFlair")
	local PurchaseRemote = Remotes:WaitForChild("StorePurchase")

	local INK = Color3.fromRGB(60, 40, 22)
	local CREAM = Color3.fromRGB(250, 235, 200)
	local GOLD = Color3.fromRGB(222, 182, 104)
	local BRASS = Color3.fromRGB(176, 138, 70)
	local VELVET = Color3.fromRGB(96, 26, 46)
	local GREEN = Color3.fromRGB(86, 140, 80)
	local PLATE = Color3.fromRGB(38, 28, 22)
	local TILE = Color3.fromRGB(52, 38, 28)
	local function rowSkin() return require(script.Parent.RowSkin).get() end -- the equipped Card Set's row plate and ink (nil for classic)
	local PARCHMENT = Color3.fromRGB(226, 208, 170)
	local Z = 43

	local function tween(inst, seconds, props, style)
		if ClientSettings.get("reduceShake") == true then
			for k, v in pairs(props) do inst[k] = v end
			return
		end
		TweenService:Create(inst, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
	end

	local function make(class, parent, props)
		local o = Instance.new(class)
		if o:IsA("GuiObject") then
			o.BorderSizePixel = 0
			if o:IsA("TextLabel") or o:IsA("TextButton") then
				o.BackgroundTransparency = 1
				o.Font = Enum.Font.GothamBold
				o.TextColor3 = CREAM
				o.TextTransparency = 0
				o.TextStrokeTransparency = 1
				o.TextSize = 15
			end
			o.ZIndex = Z
		end
		for k, v in pairs(props or {}) do o[k] = v end
		o.Parent = parent
		return o
	end

	local function rectUdim(r)
		return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
	end
	local function setRect(inst, r)
		inst.Position, inst.Size = rectUdim(r)
	end

	local function round(inst, radius)
		deps.roundCorner(inst, radius)
	end
	local function circle(inst)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = inst
	end
	local function stroke(inst, color, thickness)
		local s = Instance.new("UIStroke")
		s.Color = color
		s.Thickness = thickness
		s.Parent = inst
		return s
	end

	-- A recorded flair_ui Image id is laid behind the content (parented to the piece so Clone() keeps it).
	local function artOver(parent, key, props)
		local id = ContentArt.getImageId("flair_ui", key)
		if not id then return nil end
		local img = make("ImageLabel", parent, { Name = "Art_" .. key, BackgroundTransparency = 1, Image = id, Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Fit, ZIndex = Z, Active = false })
		for k, v in pairs(props or {}) do img[k] = v end
		return img
	end

	-- ===== placement bookkeeping: everything the layout owns is re-placed when the panel size changes =====
	local placed = {} -- { inst, fn(R) -> rect }
	local function bind(inst, fn)
		placed[#placed + 1] = { inst = inst, fn = fn }
		return inst
	end

	-- ===== state =====
	local view = nil
	local drawers = {} -- categories: { id, name, icon, ownedCount, total, items }
	local openSlot = nil -- slot id of the open category
	local chosenId = nil -- piece shown in the detail card
	local previewed = {} -- slotId -> option row (Preview taps)
	local equippedBySlot = {}
	local firstSightOwned = nil
	local lastEquipped = {}
	local scrollMemory = {}
	local R = Layout.rects(1000, 600)

	-- ===== painted scene (flair_room_a): drawn under everything once its Image id is recorded and the panel is big enough =====
	local sceneId = ContentArt.getImageId("panel_scene", Scene.ART_KEY)
	local sceneHolder = make("Frame", panel, { Name = "FlairScene", BackgroundColor3 = Color3.fromRGB(26, 18, 12), ClipsDescendants = true, Visible = false, Active = false })
	local sceneWall = make("Frame", sceneHolder, { Name = "Wall", BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Active = false }) -- the shared painted wall: no flat dark side voids
	require(script.Parent.RoomWall).fill(sceneWall, Z)
	local sceneBack = make("ImageLabel", sceneHolder, { Name = "Backdrop", BackgroundTransparency = 1, Image = sceneId or "", ScaleType = Enum.ScaleType.Stretch, Active = false, Visible = false })
	local sceneWash = make("Frame", sceneHolder, { Name = "BackdropWash", BackgroundColor3 = Color3.fromRGB(26, 18, 12), BackgroundTransparency = 0.3, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Active = false, Visible = false })
	local sceneBase = 0
	local sceneImage = make("ImageLabel", sceneHolder, { Name = "Picture", BackgroundTransparency = 1, Image = sceneId or "", ScaleType = Enum.ScaleType.Stretch, Active = false })
	local sceneVignette = make("Frame", sceneHolder, { Name = "Vignette", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false }) -- over the picture
	local sceneMarks = make("Frame", sceneHolder, { Name = "SoonMarks", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Active = false })
	local roomLights = require(script.Parent.RoomLights).attach(sceneHolder, { room = "flair", zIndex = Z, visible = function() return sceneHolder.Visible and panel.Visible and (panel.Parent == nil or not panel.Parent:IsA("GuiObject") or panel.Parent.Visible) end })
	local sceneOn = false
	local sceneUp = 0 -- how far the painted room runs up under the header
	local cardPaint = nil -- the painted parchment under the detail card (on the room and on the plain layout)
	local platePaint = nil -- the painted wood under the plain layout's preview plate
	local sceneS = nil -- the last Scene.place result while the painted room is on
	local truncatedLabels = 0 -- cubby names that do not fit their two lines (reset on every relayout)
	-- the dark vignette: strips in the holder colour, opaque at the picture's uncovered edge and fading inward (no stretched picture pixels)
	local function paintVignette(items, pageW, pageH)
		for _, ch in ipairs(sceneVignette:GetChildren()) do ch:Destroy() end
		if sceneId then -- the join is the same room picture (cover fitted, dimmed), faded by the shared helper, never a flat wall-colour strip
			require(script.Parent.PanelScene).surroundEdges(sceneVignette, sceneId, items, { w = math.max(pageW or 1, 1), h = math.max(pageH or 1, 1) }, Z)
			return
		end
		for _, it in ipairs(items) do
			local f = make("Frame", sceneVignette, { Name = it.name, BackgroundColor3 = require(script.Parent.RoomWall).COLOR, BackgroundTransparency = 0,
				Position = UDim2.fromOffset(it.rect.x, it.rect.y), Size = UDim2.fromOffset(it.rect.w, it.rect.h), Active = false })
			local g = Instance.new("UIGradient")
			g.Rotation = it.rotation
			local keys = {}
			for _, k in ipairs(it.points) do keys[#keys + 1] = NumberSequenceKeypoint.new(k[1], sceneBase + (1 - sceneBase) * k[2]) end
			g.Transparency = NumberSequence.new(keys)
			g.Parent = f
		end
	end
	-- plates of categories that do not exist stay intact painted plates with a faint "More soon" (no hole in the wall)
	local tileCount = 0 -- pieces in the open category (set by buildGrid), read by paintPatches
	local function paintPatches()
		for _, ch in ipairs(sceneMarks:GetChildren()) do ch:Destroy() end
		if not sceneS or #drawers == 0 then return end
		for i = #drawers + 1, #sceneS.tabs do
			local t = sceneS.tabs[i]
			local sp = Layout.soonParts(t.w, t.h)
			make("TextLabel", sceneMarks, { Name = "SoonPlate" .. i, Position = UDim2.fromOffset(t.x + sp.x, t.y + sp.y), Size = UDim2.fromOffset(sp.w, sp.h),
				TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
				Text = "Coming soon", TextSize = 15, Font = Enum.Font.GothamMedium, TextTransparency = 0.25, TextStrokeTransparency = 0.5, TextColor3 = Color3.fromRGB(226, 208, 170), Active = false })
		end
		-- cubbies with no piece stay as the painted empty alcoves: no cover patch is drawn (flat squares looked like stickers on the shelf)
	end

	-- ===== title, bundle, close =====
	local titleBox = bind(make("Frame", panel, { Name = "TitleBox", BackgroundTransparency = 1 }), function(r) return r.title end)
	local titleLabel = make("TextLabel", titleBox, { Size = UDim2.new(1, 0, 0, 34), TextSize = 28, Text = "Flair: the Dressing Room",
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	local subLabel = make("TextLabel", titleBox, { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 22), Font = Enum.Font.GothamMedium, TextSize = 16,
		Text = "Looks only. Flair never changes your score.", TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
	-- The header words sit on carved wood plates that hug them, over the painted room (no flat dark strip across the page). The labels and
	-- their box rise above the scene holder so the plates (one level under the words) stay over the painting.
	titleBox.ZIndex, titleLabel.ZIndex, subLabel.ZIndex = Z + 3, Z + 3, Z + 3
	pcall(function()
		require(script.Parent.TomeHeaderPlate).attach(panel, "flair", titleLabel, subLabel, { hug = true, single = true, pad = Layout.TITLE_PAD,
			page = { titleInk = { 255, 226, 140 }, subInk = { 250, 240, 220 } } })
	end)

	local bundleButton = bind(make("TextButton", panel, { Name = "FlairBundle", TextSize = 15, TextWrapped = true, TextColor3 = INK, BackgroundColor3 = GOLD, BackgroundTransparency = 0,
		Text = "Flair Bundle", Visible = false }), function(r) return r.bundle end)
	deps.polishButton(bundleButton, 8)
	bundleButton.MouseButton1Click:Connect(function()
		deps.playClickSfx()
		PurchaseRemote:FireServer("flair_bundle")
	end)

	local closeButton = bind(make("TextButton", panel, { Name = "FlairClose", TextSize = 15, BackgroundColor3 = Color3.fromRGB(70, 55, 40), BackgroundTransparency = 0,
		Text = "Close" }), function(r) return r.close end)
	deps.polishButton(closeButton, 8)

	-- ===== the single reusable tooltip =====
	local tip = make("Frame", deps.screenGui, { Name = "FlairTooltip", BackgroundColor3 = Color3.fromRGB(30, 22, 16), Visible = false, ZIndex = Layers.effect + 90, Active = false })
	round(tip, 8)
	stroke(tip, GOLD, 1.5)
	local tipText = make("TextLabel", tip, { Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 1, -12), ZIndex = Layers.effect + 91, Font = Enum.Font.GothamMedium,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
	local mirror -- assigned below; the tooltip stays off it

	local function hideTip() tip.Visible = false end
	local function showTip(target, text)
		if not target or not target.Parent or text == "" then return end
		local screen = deps.screenGui.AbsoluteSize
		local maxW = math.min(280, screen.X - 16)
		local ok, bounds = pcall(TextService.GetTextSize, TextService, text, 14, Enum.Font.GothamMedium, Vector2.new(maxW - 16, 1000))
		bounds = ok and bounds or Vector2.new(maxW - 16, 36)
		local size = { w = math.min(maxW, math.ceil(bounds.X) + 18), h = math.ceil(bounds.Y) + 14 }
		local ap, asz = target.AbsolutePosition, target.AbsoluteSize
		local avoid = nil
		if mirror and mirror.Parent then
			avoid = { x = mirror.AbsolutePosition.X, y = mirror.AbsolutePosition.Y, w = mirror.AbsoluteSize.X, h = mirror.AbsoluteSize.Y }
		end
		local x, y = Layout.placeTooltip({ x = ap.X, y = ap.Y, w = asz.X, h = asz.Y }, size, { w = screen.X, h = screen.Y }, avoid)
		tipText.Text = text
		tip.Size = UDim2.fromOffset(size.w, size.h)
		tip.Position = UDim2.fromOffset(x, y)
		tip.Visible = true
	end
	local function hoverTip(gui, textFn)
		gui.MouseEnter:Connect(function() showTip(gui, textFn()) end)
		gui.MouseLeave:Connect(hideTip)
	end

	-- ===== preview plate: live preview on top, detail card below =====
	local plate = bind(make("Frame", panel, { Name = "PreviewPlate", BackgroundColor3 = PLATE, ClipsDescendants = true }), function(r) return r.plate end)
	round(plate, 12)
	local plateStroke = stroke(plate, BRASS, 1.5)
	local stageArt = artOver(plate, "flair_stage", { ScaleType = Enum.ScaleType.Crop, ImageTransparency = 0.9 }) -- the one art layer, barely there

	mirror = bind(make("Frame", plate, { Name = "Mirror", BackgroundColor3 = Color3.fromRGB(26, 30, 40), ClipsDescendants = true }),
		function(r) return { x = r.mirror.x - r.plate.x, y = r.mirror.y - r.plate.y, w = r.mirror.w, h = r.mirror.h } end)
	round(mirror, 10)
	local mirrorStroke = stroke(mirror, GOLD, 2)
	-- on the painted door the glass is an arch: a circle on top and a rectangle below it (a UICorner cannot round only two corners). It is a framed
	-- mirror drawn in code (no art): a brass arch behind, the glass inset inside it with a soft vertical gradient and a small highlight streak.
	-- Static: no tween, so Calm mode and Reduce motion look the same.
	local GLASS_TOP, GLASS_BOTTOM = Color3.fromRGB(38, 46, 62), Color3.fromRGB(12, 14, 20)
	local function lerpC(a, b, t) return Color3.fromRGB(math.floor(a.R * 255 + (b.R - a.R) * 255 * t + 0.5), math.floor(a.G * 255 + (b.G - a.G) * 255 * t + 0.5), math.floor(a.B * 255 + (b.B - a.B) * 255 * t + 0.5)) end
	local function glassGradient(inst, span)
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(lerpC(GLASS_TOP, GLASS_BOTTOM, span[1]), lerpC(GLASS_TOP, GLASS_BOTTOM, span[2]))
		g.Parent = inst
		return g
	end
	local frameTop = make("Frame", mirror, { Name = "FrameTop", BackgroundColor3 = BRASS, BorderSizePixel = 0, Visible = false, ZIndex = Z })
	round(frameTop, 9999)
	local frameBody = make("Frame", mirror, { Name = "FrameBody", BackgroundColor3 = BRASS, BorderSizePixel = 0, Visible = false, ZIndex = Z })
	round(frameBody, 8)
	local glassTop = make("Frame", mirror, { Name = "GlassTop", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.05, BorderSizePixel = 0, Visible = false, ZIndex = Z + 1 })
	round(glassTop, 9999)
	local glassBody = make("Frame", mirror, { Name = "GlassBody", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.05, BorderSizePixel = 0, Visible = false, ZIndex = Z + 1 })
	round(glassBody, 6)
	local glassTopGrad, glassBodyGrad = glassGradient(glassTop, { 0, 1 }), glassGradient(glassBody, { 0, 1 })
	local glassStreak = make("Frame", mirror, { Name = "GlassStreak", BackgroundColor3 = Color3.fromRGB(236, 240, 255), BackgroundTransparency = 0.82, BorderSizePixel = 0, Visible = true, ZIndex = Z + 2 })
	round(glassStreak, 3)
	-- the plain layout: the mirror frame itself is the glass (gradient) with a thin inner frame line inside its brass edge
	local plainGrad = glassGradient(mirror, { 0, 1 })
	local plainInner = make("Frame", mirror, { Name = "InnerFrame", BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = Z + 1 })
	round(plainInner, 7)
	local plainInnerStroke = stroke(plainInner, BRASS, 1.5)
	local liveLabel

	liveLabel = make("TextLabel", mirror, { Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(112, 20), Text = "Live preview", TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = Z + 3 })
	local previewingLabel = make("TextLabel", mirror, { Position = UDim2.fromOffset(126, 4), Size = UDim2.new(1, -136, 0, 20), Text = "",
		TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = Z + 3 })
	local plaque = bind(make("Frame", panel, { Name = "ScenePlaque", BackgroundTransparency = 1, Visible = false, Active = false }), function(r) return r.plaque or r.close end)
	local stageScore = make("TextLabel", mirror, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromScale(1, 0.3),
		Text = "12,480", ZIndex = Z + 3 })
	local stageScoreStroke = stroke(stageScore, CREAM, 0)
	local stageName = make("TextLabel", mirror, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.new(0.8, 0, 0.14, 0),
		Text = "You", ZIndex = Z + 3, BackgroundColor3 = Color3.fromRGB(18, 14, 12), BackgroundTransparency = 0.25 })
	round(stageName, 8) -- "You" sits on a small plaque under the sample number
	local auraRing = make("Frame", mirror, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.fromOffset(90, 30),
		BackgroundTransparency = 1, Visible = false, ZIndex = Z + 2 })
	round(auraRing, 15)
	local auraRingStroke = stroke(auraRing, CREAM, 3)
	local stagePoint = make("Frame", mirror, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1 })

	local scoreBase, nameBase = 40, 20
	local function sizeStageText()
		-- the sample "12,480" is about 3.7 em wide and pops to 1.3x, so it must fit the mirror glass (width W): em <= W / 4.8
		local glassW = math.max(1, mirror.AbsoluteSize.X - 12)
		scoreBase = math.clamp(math.floor(math.min(math.max(36, mirror.AbsoluteSize.Y * 0.2), glassW / 4.8)), 15, 56)
		nameBase = math.clamp(math.floor(math.min(mirror.AbsoluteSize.Y * 0.09, glassW / 5.5)), 15, 26)
		-- a short glass (a phone's 70 px) stacks the caption, the sample number and the name so none shares area
		local mw = mirror.AbsoluteSize.X > 0 and mirror.AbsoluteSize.X or R.mirror.w
		local mh = mirror.AbsoluteSize.Y > 0 and mirror.AbsoluteSize.Y or R.mirror.h
		local mp = Layout.mirrorParts(mw, mh)
		if mp.short then
			stageScore.AnchorPoint, stageScore.Position, stageScore.Size = Vector2.new(0, 0), UDim2.fromOffset(0, mp.score.y), UDim2.new(1, 0, 0, mp.score.h)
			stageName.AnchorPoint, stageName.Position, stageName.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, mp.name.y), UDim2.new(0.8, 0, 0, mp.name.h)
			scoreBase = math.max(15, math.min(scoreBase, math.floor(mp.scoreMax)))
		else
			stageScore.AnchorPoint, stageScore.Position, stageScore.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.4), UDim2.fromScale(1, 0.3)
			stageName.AnchorPoint, stageName.Position, stageName.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.74), UDim2.new(0.8, 0, 0.14, 0)
		end
		stageScore.TextSize = scoreBase
		stageName.TextSize = nameBase
	end

	local function rgbOf(option, fallback)
		local c = option and option.color or fallback
		return Color3.fromRGB(c[1], c[2], c[3])
	end
	local function currentOption(slotId) return previewed[slotId] or equippedBySlot[slotId] end

	local function paintStage()
		local num, aura = currentOption("scoreNumbers"), currentOption("nameAura")
		local numColor = rgbOf(num, { 250, 235, 200 })
		stageScore.TextColor3 = numColor
		stageScoreStroke.Color = numColor
		stageScoreStroke.Thickness = math.max(0, (num and num.glow or 0))
		stageName.TextColor3 = rgbOf(aura, { 250, 235, 200 })
		stageName.Text = ((aura and aura.crest and aura.crest ~= "") and (aura.crest .. " ") or "") .. "You"
	end

	local function pulseAura(option)
		if not FlairFX.canAnimate() then return end
		auraRingStroke.Color = rgbOf(option, { 250, 235, 200 })
		auraRingStroke.Transparency = 0.2
		auraRing.Size = UDim2.fromOffset(90, 30)
		auraRing.Visible = true
		tween(auraRing, 0.7, { Size = UDim2.fromOffset(190, 44) })
		tween(auraRingStroke, 0.7, { Transparency = 1 })
		tween(stageName, 0.12, { TextSize = nameBase + 6 }, Enum.EasingStyle.Back)
		task.delay(0.15, function() tween(stageName, 0.2, { TextSize = nameBase }) end)
	end
	local function popNumbers()
		if not FlairFX.canAnimate() then return end
		tween(stageScore, 0.15, { TextSize = math.floor(scoreBase * 1.3) }, Enum.EasingStyle.Back)
		task.delay(0.18, function() tween(stageScore, 0.25, { TextSize = scoreBase }) end)
	end
	local function burstPos()
		return UDim2.fromOffset(stagePoint.AbsolutePosition.X, stagePoint.AbsolutePosition.Y)
	end

	local stageToken = 0
	local function stopStage() stageToken = stageToken + 1 end
	local function startStage()
		stopStage()
		sizeStageText()
		paintStage()
		if ClientSettings.get("reduceShake") == true or not deps.particleBurst then return end
		local mine = stageToken
		task.spawn(function()
			while stageToken == mine and panel.Parent and panel.Parent.Visible do
				local trail, finisher = currentOption("playTrail"), currentOption("finisher")
				if trail then pcall(FlairFX.preview, deps.particleBurst, "playTrail", trail, burstPos()) end
				tween(stageScore, 0.15, { TextSize = math.floor(scoreBase * 1.15) }, Enum.EasingStyle.Back)
				task.wait(0.15)
				tween(stageScore, 0.2, { TextSize = scoreBase })
				task.wait(0.85)
				if stageToken ~= mine then break end
				if finisher then pcall(FlairFX.preview, deps.particleBurst, "finisher", finisher, burstPos()) end
				task.wait(1.8)
			end
		end)
	end

	local function previewSample(option)
		previewed[option.slotId] = option.option
		paintStage()
		previewingLabel.Text = "Previewing: " .. tostring(option.name)
		local slotId, row = option.slotId, option.option
		if slotId == "playTrail" or slotId == "finisher" then
			if deps.particleBurst and FlairFX.canAnimate() then pcall(FlairFX.preview, deps.particleBurst, slotId, row, burstPos()) end
		elseif slotId == "scoreNumbers" then
			popNumbers()
		elseif slotId == "nameAura" then
			pulseAura(row)
		end
	end

	-- ===== detail card (below the preview) =====
	local card = bind(make("Frame", plate, { Name = "DetailCard", BackgroundColor3 = TILE, ZIndex = Z + 4 }),
		function(r) return { x = r.detail.x - r.plate.x, y = r.detail.y - r.plate.y, w = r.detail.w, h = r.detail.h } end)
	round(card, 10)
	local cardStroke = stroke(card, BRASS, 2)
	cardStroke.Enabled = false
	local cardName = make("TextLabel", card, { Name = "CardName", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = Z + 5 })
	local cardHow = make("TextLabel", card, { Font = Enum.Font.GothamMedium, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = Z + 5 })
	local function cardButton(text, color, textColor)
		local b = make("TextButton", card, { Text = text, TextColor3 = textColor or CREAM, BackgroundColor3 = color, BackgroundTransparency = 0, ZIndex = Z + 5, Visible = false })
		deps.polishButton(b, 6)
		return b
	end
	local equipButton = cardButton("Equip", GREEN)
	local unequipButton = cardButton("Unequip", Color3.fromRGB(110, 70, 50))
	local previewButton = cardButton("Preview", Color3.fromRGB(80, 62, 44))
	local buyButton = cardButton("Buy", GOLD, INK)
	local statusLabel = make("TextLabel", card, { Name = "StatusLabel", Text = "", TextSize = 16, Font = Enum.Font.GothamBold, ZIndex = Z + 5, Visible = false,
		BackgroundColor3 = Color3.fromRGB(46, 38, 32), BackgroundTransparency = 0, TextColor3 = Color3.fromRGB(176, 164, 140) })
	round(statusLabel, 6)

	local chosenItem = nil
	local function findItem(id)
		for _, d in ipairs(drawers) do
			for _, item in ipairs(d.items) do
				if item.id == id then return item end
			end
		end
	end
	local function paintCard()
		chosenItem = chosenId and findItem(chosenId) or nil
		local d = Layout.detail(chosenItem)
		cardName.Text = d.title
		cardHow.Text = d.how
		local nButtons = (d.status ~= nil and 1 or 0) + (d.canEquip and 1 or 0) + (d.canUnequip and 1 or 0) + (d.canBuy and 1 or 0)
		local parts = Layout.detailParts({ w = R.detail.w, h = R.detail.h }, true, nButtons) -- always the parchment's safe area
		setRect(cardName, parts.name)
		cardName.TextSize = parts.nameSize or 20
		cardName.TextXAlignment, cardHow.TextXAlignment = Enum.TextXAlignment.Center, Enum.TextXAlignment.Center -- centred over the centred buttons
		setRect(cardHow, parts.how)
		cardHow.Visible = parts.how.h >= 16
		cardHow.TextTruncate = parts.how.h < 40 and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None
		local slot = 1
		local function put(button, on)
			button.Visible = on
			if on then
				setRect(button, parts.buttons[slot])
				slot = slot + 1
			end
		end
		statusLabel.Text = d.status or ""
		statusLabel.TextColor3 = d.status == "Equipped" and Color3.fromRGB(150, 214, 140) or Color3.fromRGB(176, 164, 140)
		put(statusLabel, d.status ~= nil)
		put(equipButton, d.canEquip)
		put(unequipButton, d.canUnequip)
		put(buyButton, d.canBuy)
		-- No Preview button: tapping any tile already plays it on the live preview, so the button only repeated that.
		previewButton.Visible = false
	end
	equipButton.MouseButton1Click:Connect(function()
		if chosenItem and chosenItem.state == "owned" then
			deps.playClickSfx()
			EquipRemote:FireServer(chosenItem.slotId, chosenItem.id)
		end
	end)
	unequipButton.MouseButton1Click:Connect(function()
		if chosenItem and chosenItem.state == "equipped" and not chosenItem.default then
			deps.playClickSfx()
			for _, d in ipairs(drawers) do
				if d.id == chosenItem.slotId then
					for _, it in ipairs(d.items) do
						if it.default then
							chosenId = it.id
							EquipRemote:FireServer(it.slotId, it.id) -- the default piece is the plain look
						end
					end
				end
			end
		end
	end)
	previewButton.MouseButton1Click:Connect(function()
		if chosenItem then
			deps.playClickSfx()
			previewSample(chosenItem)
		end
	end)
	buyButton.MouseButton1Click:Connect(function()
		if chosenItem and chosenItem.store and chosenItem.state == "locked" then
			deps.playClickSfx()
			PurchaseRemote:FireServer("flair_" .. chosenItem.id) -- the server checks the item, Studio grants placeholders free
		end
	end)

	-- ===== category tabs (left column, or a row on phones) =====
	local tabsHolder = bind(make("Frame", panel, { Name = "CategoryTabs", BackgroundTransparency = 1 }), function(r) return r.tabs end)
	local tabButtons = {}

	local function layoutTabs()
		local rects = R.sceneOn and R.tabPlates or Layout.tabRects({ x = 0, y = 0, w = R.tabs.w, h = R.tabs.h }, #tabButtons, R.narrow)
		for i, t in ipairs(tabButtons) do
			local rect = rects[i] or rects[#rects]
			if R.sceneOn then rect = Scene.tapRect(rect) end -- 44 px tall hit target, grown evenly so the words stay centred on the art
			setRect(t.button, rect)
			if R.sceneOn then
				-- text sits on the painted plate, inside its brass corners; the count line only when the plate is tall enough
				local tp = Layout.tabLabelParts(rect.h) -- name and count line centred as one group, 6 px or more clear above and below
				t.sub.Visible = tp.sub
				t.name.Size = UDim2.new(1, -32, 0, tp.name.h)
				t.name.Position = UDim2.fromOffset(16, tp.name.y)
				t.name.TextYAlignment, t.sub.TextYAlignment = Enum.TextYAlignment.Center, Enum.TextYAlignment.Center
				t.sub.Position = UDim2.fromOffset(16, tp.subY)
				t.sub.Size = UDim2.new(1, -32, 0, tp.subH)
				t.name.TextXAlignment = Enum.TextXAlignment.Left
				t.name.TextSize = 16
				t.name.TextScaled = true -- the whole category name, shrinking to 14 at the smallest, never dots
			else
				t.name.TextScaled = false
				t.sub.Visible = not R.narrow
				local tight = rect.h < 50 -- a 44 px tab (a short window) stacks its two lines 4 px from the top and 1 px from the bottom
				t.sub.Position = UDim2.fromOffset(10, tight and math.max(25, rect.h - 19) or 32)
				t.sub.Size = UDim2.new(1, -16, 0, 18)
				t.name.Size = R.narrow and UDim2.new(1, -8, 1, 0) or UDim2.new(1, -16, 0, tight and 20 or 22)
				t.name.Position = R.narrow and UDim2.fromOffset(4, 0) or UDim2.fromOffset(10, tight and 4 or 8)
				t.name.TextXAlignment = R.narrow and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
				t.name.TextSize = R.narrow and 15 or 16
			end
		end
	end

	-- ===== tile grid (centre) =====
	local gridFrame = bind(make("ScrollingFrame", panel, { Name = "FlairGrid", BackgroundColor3 = PLATE, BackgroundTransparency = 0, ScrollBarThickness = 8,
		ScrollBarImageColor3 = GOLD, ScrollBarImageTransparency = 0, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }), function(r) return r.grid end)
	round(gridFrame, 12)
	local gridStroke = stroke(gridFrame, BRASS, 1.5)

	local tiles = {} -- { frame, itemId, ring }

	local function layoutGrid()
		if R.sceneOn then
			-- one tile per painted cubby (4 x 3, row by row); the grid frame is the cubby block and does not scroll
			for k, t in ipairs(tiles) do
				local c = R.cubbies[k]
				t.frame.Visible = c ~= nil
				if c then setRect(t.frame, { x = c.x - R.grid.x, y = c.y - R.grid.y, w = c.w, h = c.h }) end
			end
			gridFrame.CanvasSize = UDim2.new()
		else
			local g = Layout.grid(R.grid.w - 8, #tiles, Layout.cell(R.compact))
			for k, t in ipairs(tiles) do t.frame.Visible = true; setRect(t.frame, g.cells[k]) end
			gridFrame.CanvasSize = UDim2.fromOffset(0, g.canvasH)
		end
		for _, t in ipairs(tiles) do
			local sel = t.itemId == chosenId
			t.ring.Enabled = sel
			local rs = rowSkin()
			t.frame.BackgroundColor3 = sel and (rs and rs.hot or Color3.fromRGB(74, 54, 36)) or (rs and rs.row or TILE)
			if R.sceneOn then t.frame.BackgroundTransparency = sel and 0.55 or 1 end
		end
	end

	local function buildTile(item)
		local cellSize = (R.sceneOn and R.cubbies[1]) and Scene.cell(R.cubbies[1].w, R.cubbies[1].h) or Layout.cell(R.compact)
		local med = cellSize.med
		local locked = item.state == "locked"
		local rs = rowSkin()
		local f = make("TextButton", gridFrame, { Name = "Tile_" .. item.id, Text = "", AutoButtonColor = false, BackgroundColor3 = rs and rs.row or TILE, BackgroundTransparency = 0, ZIndex = Z + 1 })
		round(f, 10)
		if R.sceneOn then
			stroke(f, GOLD, item.state == "equipped" and 2 or 0)
		else
			stroke(f, item.state == "equipped" and (rs and rs.edge or GOLD) or (rs and rs.edge:Lerp(rs.row, 0.5) or Color3.fromRGB(86, 66, 44)), item.state == "equipped" and 2.5 or 1)
		end
		local sel = stroke(f, CREAM, 2)
		sel.Enabled = false
		local ic = make("Frame", f, { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(med, med),
			BackgroundColor3 = locked and Color3.fromRGB(34, 28, 28) or VELVET, ZIndex = Z + 2 })
		circle(ic)
		local glyph = make("TextLabel", ic, { Size = UDim2.fromScale(1, 1), TextSize = math.floor(med * 0.5), Text = item.icon, ZIndex = Z + 3,
			TextColor3 = locked and Color3.fromRGB(110, 100, 96) or CREAM })
		pcall(ArtIcon.apply, ic, "flair", item.id, glyph, { cornerRadius = med / 2, zIndex = Z + 3, dim = locked })
		if locked then
			local shade = make("Frame", ic, { Name = "Silhouette", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(10, 8, 8), BackgroundTransparency = 0.7, ZIndex = Z + 4 })
			circle(shade)
			make("TextLabel", ic, { Name = "Lock", AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(20, 20), Text = "🔒", TextSize = 15, ZIndex = Z + 5 })
		end
		local nameW = math.max(10, (R.sceneOn and R.cubbies[1] and R.cubbies[1].w or 120) - 8)
		-- whole names: wrap onto two lines, never dots; the room counts any name that still does not fit (the [FlairRoom] line wants 0)
		local okSize, nameBounds = pcall(TextService.GetTextSize, TextService, item.name, 15, Enum.Font.GothamBold, Vector2.new(nameW, 1000))
		if R.sceneOn and okSize and nameBounds.Y > cellSize.nameH then truncatedLabels = truncatedLabels + 1 end
		make("TextLabel", f, { Name = "ItemName", Position = UDim2.fromOffset(4, 6 + med + 4), Size = UDim2.new(1, -8, 0, cellSize.nameH), Text = item.name,
			TextSize = 15, TextWrapped = true, TextTruncate = R.sceneOn and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = Z + 2,
			TextColor3 = locked and (rs and rs.sub or Color3.fromRGB(176, 164, 140)) or (rs and rs.ink or CREAM) })
		local status, statusColor
		if item.state == "equipped" then
			status, statusColor = "Equipped", Color3.fromRGB(150, 214, 140)
		elseif item.state == "owned" then
			status, statusColor = (firstSightOwned and not firstSightOwned[item.id]) and "New" or "Unlocked", rs and rs.badge or GOLD
		else
			status, statusColor = item.tag or "Locked", rs and rs.sub or Color3.fromRGB(190, 160, 110)
		end
		if cellSize.showTag == false then
			status = nil -- a short cubby gives its height to the name; the ring and the lock already say equipped or locked
		end
		if status then make("TextLabel", f, { Name = "Status", Position = UDim2.fromOffset(4, 6 + med + 4 + cellSize.nameH + 2), Size = UDim2.new(1, -8, 0, cellSize.tagH), Text = status,
			TextSize = 15, Font = Enum.Font.GothamMedium, TextColor3 = statusColor, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = Z + 2 }) end
		f.MouseButton1Click:Connect(function()
			deps.playClickSfx()
			chosenId = item.id
			layoutGrid()
			paintCard()
			previewSample(item) -- any tile, locked or not, plays right away (cosmetic only, never equips)
		end)
		hoverTip(f, function()
			if locked then return item.name .. ": " .. (item.store and "Sold in the Tavern Store." or item.hint) end
			return item.name .. (item.state == "equipped" and " (equipped)" or "")
		end)
		-- sparkle on a newly equipped tile
		if item.state == "equipped" and lastEquipped[item.slotId] ~= item.id then
			if lastEquipped[item.slotId] ~= nil and deps.particleBurst and ClientSettings.get("reduceShake") ~= true then
				task.defer(function()
					if f.Parent then
						pcall(deps.particleBurst, UDim2.fromOffset(f.AbsolutePosition.X + f.AbsoluteSize.X / 2, f.AbsolutePosition.Y + 6 + med / 2), GOLD, 10, { size = 7, spread = 60, duration = 0.6 })
					end
				end)
			end
			lastEquipped[item.slotId] = item.id
		end
		tiles[#tiles + 1] = { frame = f, itemId = item.id, ring = sel }
	end

	local function buildTabs()
		for _, t in ipairs(tabButtons) do t.button:Destroy() end
		tabButtons = {}
		for _, d in ipairs(drawers) do
			local on = d.id == openSlot
			local rs = rowSkin()
			local b = make("TextButton", tabsHolder, { Name = "Tab_" .. d.id, Text = "", AutoButtonColor = false, BackgroundColor3 = rs and (on and rs.hot or rs.row) or (on and Color3.fromRGB(86, 62, 38) or TILE), BackgroundTransparency = 0 })
			round(b, 8)
			if sceneOn then
				-- the painted plate is the button: a faint gold wash and a gold edge only on the open tab
				b.BackgroundTransparency = on and 0.7 or 1
				stroke(b, GOLD, on and 2.5 or 0)
			else
				stroke(b, on and (rs and rs.edge or GOLD) or (rs and rs.edge:Lerp(rs.row, 0.5) or Color3.fromRGB(86, 66, 44)), on and 2.5 or 1)
			end
			local name = make("TextLabel", b, { Text = d.name, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = Z + 1,
				TextColor3 = rs and (on and rs.ink or rs.sub) or (on and CREAM or Color3.fromRGB(210, 194, 164)) })
			local nameLimit = Instance.new("UITextSizeConstraint")
			nameLimit.MinTextSize, nameLimit.MaxTextSize = 15, 16
			nameLimit.Parent = name
			local sub = make("TextLabel", b, { Position = UDim2.fromOffset(10, 32), Size = UDim2.new(1, -16, 0, 18), Font = Enum.Font.GothamMedium, TextSize = 15,
				Text = d.ownedCount .. " of " .. d.total .. " unlocked", TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = rs and rs.badge or GOLD, ZIndex = Z + 1 })
			b.MouseButton1Click:Connect(function()
				deps.playClickSfx()
				openSlot = d.id
				chosenId = nil
				for _, it in ipairs(d.items) do if it.state == "equipped" then chosenId = it.id end end
				FlairDressingRoom._rebuild()
			end)
			tabButtons[#tabButtons + 1] = { button = b, name = name, sub = sub }
		end
		layoutTabs()
	end

	local function buildGrid()
		truncatedLabels = 0
		if openSlot then scrollMemory[openSlot] = gridFrame.CanvasPosition.Y end
		for _, t in ipairs(tiles) do t.frame:Destroy() end
		tiles = {}
		for _, d in ipairs(drawers) do
			if d.id == openSlot then
				for _, item in ipairs(d.items) do buildTile(item) end
			end
		end
		tileCount = #tiles
	end

	-- one full redraw of the parts that depend on the open category and the chosen piece
	function FlairDressingRoom._rebuild()
		buildTabs()
		buildGrid()
		layoutGrid()
		paintPatches() -- after the grid: the empty cubbies depend on how many tiles this category has
		paintCard()
		if openSlot and scrollMemory[openSlot] then gridFrame.CanvasPosition = Vector2.new(0, scrollMemory[openSlot]) end
	end

	-- ===== relayout when the panel size changes =====
	local lastKey = ""
	local function relayout(force)
		local w, hFull = math.floor(panel.AbsoluteSize.X), math.floor(panel.AbsoluteSize.Y)
		-- PanelFullScreen.heal may have added height so the panel reaches the ScreenGui bottom (Studio's window can hide it): the content lays out
		-- for the page without that extra, so the detail card and footer always sit inside what the player sees
		local extra = math.max(0, tonumber(panel:GetAttribute("FullScreenExtra")) or 0)
		local h = hFull - extra
		if w < 200 or h < 200 then return end
		local key = w .. "x" .. h .. "x" .. hFull
		if key == lastKey and not force then return end
		lastKey = key
		local nTabs = math.max(#drawers, 4)
		R = Layout.rects(w, h, nil, nTabs)
		local S = nil
		if sceneId and not R.narrow then
			local areaY = R.topH
			local areaH = h - R.topH - R.bottomH
			S = Scene.place(w, areaH)
			if S.ok then S.areaY = areaY else S = nil end
		end
		if not S then R = Layout.rects(w, h, TomeFallback.GO_CLEAR, nTabs) end -- the plain layout keeps the Go tab's strip clear
		sceneOn = S ~= nil
		R.sceneOn = sceneOn
		if S then
			local function down(r) return { x = r.x, y = r.y + S.areaY, w = r.w, h = r.h } end
			R.tabs = { x = 0, y = 0, w = w, h = h }
			R.tabPlates = {}
			for i, t in ipairs(S.tabs) do R.tabPlates[i] = down(t) end -- the rect sits on the painted plate; the button is grown to a 44 px tap in layoutTabs
			R.cubbies = {}
			for i, c in ipairs(S.cubbies) do R.cubbies[i] = down(c) end
			R.grid = down(S.bounds)
			R.plate = { x = 0, y = 0, w = w, h = h }
			R.mirror, R.detail, R.plaque = down(S.mirror), down(S.detail), down(S.plaque)
			-- the painted room runs from the panel top (under the title plates) to the panel bottom: one room, no flat header strip above it
			local up = S.areaY
			sceneMarks.Position = UDim2.fromOffset(0, up) -- the Soon marks are in the area's pixels
			sceneUp = up
			sceneHolder.Position, sceneHolder.Size = UDim2.fromOffset(0, S.areaY - up), UDim2.fromOffset(w, extra + up + h - R.topH) -- the painting runs under the footer to the panel bottom
			sceneImage.Position, sceneImage.Size = UDim2.fromOffset(S.image.x, S.image.y + up), UDim2.fromOffset(S.image.w, S.image.h)
			local aw, ah = w, h - R.topH + up
			local Sx = { image = { x = S.image.x, y = S.image.y + up, w = S.image.w, h = S.image.h } }
			local gap = S.image.x > 0.5 or S.image.y > 0.5 or S.image.x + S.image.w < aw - 0.5 or S.image.y + S.image.h < ah - 0.5
			-- the same room picture, Crop (cover) fitted and dimmed, fills the page behind the picture; its alpha fade (SideFade) joins the two
			sceneBack.ScaleType, sceneBack.Size, sceneBack.Position = Enum.ScaleType.Crop, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0)
			sceneBack.ImageColor3 = Color3.fromRGB(184, 176, 168)
			sceneBack.Visible, sceneWash.Visible = true, false
			sceneBase = 0
			paintVignette(require(Engine:WaitForChild("PanelSceneLayout")).verticalEdges(Sx, aw, ah), aw, ah)
			do -- the picture fades its own uncovered sides into the wall (no hard seam)
				local old = sceneImage:FindFirstChild("SideFade")
				if old then old:Destroy() end
				local pts = require(Engine:WaitForChild("PanelSceneLayout")).sideFade(Sx, aw)
				if pts then
					local g = Instance.new("UIGradient")
					g.Name = "SideFade"
					local keys = {}
					for _, k in ipairs(pts) do keys[#keys + 1] = NumberSequenceKeypoint.new(k[1], k[2]) end
					g.Transparency = NumberSequence.new(keys)
					g.Parent = sceneImage
				end
			end
			sceneS = S
			paintPatches()
		end
		if not S then
			-- every window the painted room's props do not fit still shows the room: the SAME picture cover fitted (Crop) and dimmed full-bleed
			-- behind the plain layout, which lays its plates over it (the old flat dark panel looked like another game)
			sceneS = nil
			paintPatches()
			sceneHolder.Position, sceneHolder.Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(w, hFull)
			sceneBack.ScaleType, sceneBack.Size, sceneBack.Position = Enum.ScaleType.Crop, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0)
			local ic = TomeFallback.IMAGE_COLOR
			sceneBack.ImageColor3 = Color3.fromRGB(ic[1], ic[2], ic[3])
			sceneBack.Visible, sceneWash.Visible = sceneId ~= nil, false
			paintVignette({}, w, h)
		end
		sceneImage.Visible = sceneOn
		sceneHolder.Visible = true
		roomLights.place(sceneOn and sceneS and { x = sceneS.image.x, y = sceneS.image.y + sceneUp, w = sceneS.image.w, h = sceneS.image.h } or nil)
		plaque.Visible = sceneOn
		-- panels drawn by hand give way to the painting
		plate.BackgroundTransparency = sceneOn and 1 or 0.12 -- plain: a dark wood plate over the room, never a flat box
		plateStroke.Enabled = not sceneOn
		if not sceneOn and not platePaint then pcall(function() platePaint = require(script.Parent.TavernKit).painted(plate, "wood_plate") end) end
		if stageArt then stageArt.Visible = not sceneOn end
		gridFrame.BackgroundTransparency = sceneOn and 1 or 0.2
		gridFrame.ScrollBarThickness = sceneOn and 0 or 8
		gridFrame.ScrollingEnabled = not sceneOn
		mirror.BackgroundTransparency = sceneOn and 1 or 0
		mirror.BackgroundColor3 = Color3.new(1, 1, 1) -- the glass takes its colour from the gradient
		mirror.ClipsDescendants = not sceneOn
		glassTop.Visible, glassBody.Visible = sceneOn, sceneOn
		do -- the framed mirror: brass arch, inset glass with its gradient, highlight streak (both layouts)
			local mr = R.mirror or { w = mirror.AbsoluteSize.X, h = mirror.AbsoluteSize.Y }
			local G = Scene.glass({ w = mr.w, h = mr.h })
			frameTop.Visible, frameBody.Visible = sceneOn, sceneOn
			if sceneOn then
				frameTop.Position, frameTop.Size = UDim2.fromOffset(G.frame.top.x, G.frame.top.y), UDim2.fromOffset(G.frame.top.w, G.frame.top.h)
				frameBody.Position, frameBody.Size = UDim2.fromOffset(G.frame.body.x, G.frame.body.y), UDim2.fromOffset(G.frame.body.w, G.frame.body.h)
				glassTop.Position, glassTop.Size = UDim2.fromOffset(G.glass.top.x, G.glass.top.y), UDim2.fromOffset(G.glass.top.w, G.glass.top.h)
				glassBody.Position, glassBody.Size = UDim2.fromOffset(G.glass.body.x, G.glass.body.y), UDim2.fromOffset(G.glass.body.w, G.glass.body.h)
				glassTopGrad.Color = ColorSequence.new(lerpC(GLASS_TOP, GLASS_BOTTOM, G.topSpan[1]), lerpC(GLASS_TOP, GLASS_BOTTOM, G.topSpan[2]))
				glassBodyGrad.Color = ColorSequence.new(lerpC(GLASS_TOP, GLASS_BOTTOM, G.bodySpan[1]), lerpC(GLASS_TOP, GLASS_BOTTOM, G.bodySpan[2]))
			end
			plainGrad.Enabled = not sceneOn
			plainInner.Visible, plainInnerStroke.Enabled = not sceneOn, not sceneOn
			plainInner.Position, plainInner.Size = UDim2.fromOffset(G.inset, G.inset), UDim2.fromOffset(math.max(1, mr.w - 2 * G.inset), math.max(1, mr.h - 2 * G.inset))
			glassStreak.Position, glassStreak.Size = UDim2.fromOffset(G.streak.x, G.streak.y), UDim2.fromOffset(G.streak.w, G.streak.h)
			glassStreak.Visible = mr.h >= 110
		end
		mirrorStroke.Enabled = not sceneOn
		gridStroke.Enabled = not sceneOn
		-- the detail card is a parchment plate with a brass edge on the painted room AND on the plain layout (never a black box); ink text at 9:1
		card.BackgroundColor3 = PARCHMENT
		card.BackgroundTransparency = 0.06
		cardStroke.Enabled = sceneOn
		cardName.TextColor3 = INK
		cardHow.TextColor3 = INK
		-- the detail card is the painted parchment (the Tome's own plate), not a flat cream rectangle
		if not (cardPaint and cardPaint.Parent) then
			card:SetAttribute("NeutralTint", Color3.fromRGB(238, 222, 186)) -- warm room parchment, not the Card Set's hue
			pcall(function() cardPaint = require(script.Parent.TavernKit).painted(card, "parchment") end)
		end
		if sceneOn then
			-- both labels live on the brass plaque under the mirror, so nothing floats over the sample number
			liveLabel.Parent = plaque
			liveLabel.TextYAlignment, previewingLabel.TextYAlignment = Enum.TextYAlignment.Center, Enum.TextYAlignment.Center
			local function centreLabels()
				-- the labels sit centred on the plaque with 6 px or more above and below (FlairRoomLayout.plaqueParts); a plaque too short for two
				-- lines shows only the previewing line (or the caption alone)
				local pw = math.max(1, R.plaque and R.plaque.w or plaque.AbsoluteSize.X)
				local ph = math.max(1, R.plaque and R.plaque.h or plaque.AbsoluteSize.Y)
				local pp = Layout.plaqueParts(pw, ph, previewingLabel.Text ~= "")
				liveLabel.Visible, previewingLabel.Visible = pp.live ~= nil, pp.previewing ~= nil
				liveLabel.TextSize, previewingLabel.TextSize = pp.textSize, pp.textSize
				liveLabel.TextXAlignment, previewingLabel.TextXAlignment = Enum.TextXAlignment.Center, Enum.TextXAlignment.Center
				-- centred by scale on the plaque (0.5 minus half the box), so the text stays inside whatever size the plaque really has
				local function centred(label, r)
					label.Size = UDim2.new(1, -2 * r.x, 0, r.h)
					label.Position = UDim2.new(0, r.x, 0.5, r.y - ph / 2)
				end
				if pp.live then centred(liveLabel, pp.live) end
				if pp.previewing then centred(previewingLabel, pp.previewing) end
			end
			if not previewingLabel:GetAttribute("CentreHooked") then
				previewingLabel:SetAttribute("CentreHooked", true)
				previewingLabel:GetPropertyChangedSignal("Text"):Connect(function() if previewingLabel.Parent == plaque then centreLabels() end end)
			end
			previewingLabel.Parent = plaque
			centreLabels()
		else
			liveLabel.Parent = mirror
			liveLabel.Position, liveLabel.Size, liveLabel.TextXAlignment = UDim2.fromOffset(10, 4), UDim2.fromOffset(112, 20), Enum.TextXAlignment.Left
			previewingLabel.Parent = mirror
			previewingLabel.Position, previewingLabel.Size, previewingLabel.TextXAlignment = UDim2.fromOffset(126, 4), UDim2.new(1, -136, 0, 20), Enum.TextXAlignment.Right
			liveLabel.Visible, previewingLabel.Visible = true, true
		end
		for _, entry in ipairs(placed) do setRect(entry.inst, entry.fn(R)) end
		do -- the title and the info line follow their rect: smaller words, and the info line wraps on a portrait phone (it had 90 px)
			local tp = Layout.titleParts(R.title.w, R.stacked)
			titleLabel.TextSize, titleLabel.Size = tp.titleSize, UDim2.new(1, 0, 0, tp.titleH)
			subLabel.Position, subLabel.Size, subLabel.TextSize = UDim2.fromOffset(0, tp.subY), UDim2.new(1, 0, 0, tp.subH), tp.subSize
			subLabel.TextWrapped = tp.subWrapped
			subLabel.TextTruncate = tp.subWrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
		end
		sizeStageText()
		truncatedLabels = 0
		if #drawers > 0 then FlairDressingRoom._rebuild() end
		if game:GetService("RunService"):IsStudio() then
			local cover = math.max(w / Scene.IMAGE_W, (h - R.topH - R.bottomH) / Scene.IMAGE_H)
			print(string.format("[FlairRoom] %s scale=%.2f cover=%.2f labels=%d truncated=%d", sceneOn and "painted" or "plain", sceneS and sceneS.scale or 0, cover, #tiles, truncatedLabels))
		end
	end
	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() relayout(false) end)
	panel:GetAttributeChangedSignal("FullScreenExtra"):Connect(function() relayout(false) end)

	-- ===== public =====
	local room = { closeButton = closeButton, bundleButton = bundleButton, stopStage = stopStage, startStage = startStage, hideTip = hideTip }

	function room.reset()
		for slotId in pairs(previewed) do previewed[slotId] = nil end
		previewingLabel.Text = ""
		hideTip()
		openSlot = nil
		chosenId = nil
	end

	function room.refresh(state)
		view = state and state.flair
		if not view then return end
		hideTip()
		bundleButton.Visible = false
		if not firstSightOwned then
			firstSightOwned = {}
			for _, slot in ipairs(view.slots) do
				for _, option in ipairs(slot.options) do
					if option.owned then firstSightOwned[option.id] = true end
				end
			end
		end
		drawers = Layout.drawers(view)
		local eq = Layout.equippedSlots(view)
		for _, e in ipairs(eq) do equippedBySlot[e.slotId] = e.option end
		for _, item in ipairs(state.flairStore and state.flairStore.items or {}) do
			if item.id == "flair_bundle" and not item.owned then
				bundleButton.Visible = true
				bundleButton.Text = "Flair Bundle: " .. StorePanel.priceText(item)
			end
		end
		if not openSlot and drawers[1] then openSlot = drawers[1].id end
		if not findItem(chosenId or "") then
			chosenId = nil
			for _, d in ipairs(drawers) do
				if d.id == openSlot then
					for _, it in ipairs(d.items) do if it.state == "equipped" then chosenId = it.id end end
				end
			end
		end
		paintStage()
		relayout(true)
		FlairDressingRoom._rebuild()
	end

	relayout(true)
	return room
end

return FlairDressingRoom
