--[[
	Client/CosmeticSetsPanel.lua
	The "Card Sets & Backs" screen (parchment), opened from a button inside the
	Collection panel. A second section lists every card back (equip any
	unlocked one, or "Match my set"). Lists every Cosmetic Set (CosmeticSets.Definitions):
	icon, name, how it unlocks, and a button -- Equip, Equipped, Buy (Tips),
	or a locked label. All rules live in Shared/Engine/CosmeticSets.lua; the
	server decides (BuyCosmeticSet / EquipCosmeticSet remotes).

	Reads state.cosmetics = { equippedSetId, unlockedSetIds } and
	state.tips. Refreshes on every StateUpdated while open.

	deps: screenGui, polishPanel, polishButton, roundCorner, addSoftShadow,
	playClickSfx, openButton, getLatestState, popIn, popOut,
	addButtonHoverScale, StateUpdatedRemote
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(deps)
	local OverlayManager = require(script.Parent.OverlayManager)
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local CosmeticSets = require(Engine:WaitForChild("CosmeticSets"))
	local CardBacks = require(Engine:WaitForChild("CardBacks"))
	local CardBackView = require(script.Parent.CardBackView)
	local CosmeticSetsView = require(script.Parent.CosmeticSetsView)
	local SetSkin = require(script.Parent.SetSkin)
	local ArtAssets = require(script.Parent.ArtAssets)
	local JourneyMap = require(Engine:WaitForChild("JourneyMap"))
	local ListLayout = require(Engine:WaitForChild("CardSetsListLayout"))
	local listCompact = false -- a phone: the plain list stacks (Engine/CardSetsListLayout)
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local BuyRemote = remotes:WaitForChild("BuyCosmeticSet")
	local EquipRemote = remotes:WaitForChild("EquipCosmeticSet")
	local EquipBackRemote = remotes:WaitForChild("EquipCardBack")

	local polishPanel, polishButton = deps.polishPanel, deps.polishButton
	local roundCorner, playClickSfx = deps.roundCorner, deps.playClickSfx
	local popIn, popOut = deps.popIn, deps.popOut

	local CREAM = Color3.fromRGB(250, 240, 220)
	local SOFT_CREAM = Color3.fromRGB(215, 200, 178)
	local GOLD = Color3.fromRGB(255, 214, 130)
	local BROWN = Color3.fromRGB(70, 55, 40)
	local DIM = Color3.fromRGB(140, 130, 120)

	local function label(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham
		l.TextColor3 = CREAM
		l.TextStrokeTransparency = 1
		l.ZIndex = 41
		for k, v in pairs(props) do
			l[k] = v
		end
		l.Parent = parent
		return l
	end

	local backdrop = Instance.new("Frame")
	backdrop.Name = "CosmeticSetsBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.4
	backdrop.Visible = false
	backdrop.ZIndex = 40
	backdrop.Parent = deps.screenGui

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.64, 0.84)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	panel.ZIndex = 41
	panel.Active = true -- the panel body sinks clicks: nothing reaches the game behind
	panel.Parent = backdrop
	polishPanel(panel, 16, "parchment")
	deps.addSoftShadow(panel, 18)

	local headTitle = label(panel, {
		Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 6), ZIndex = 44,
		Font = Enum.Font.GothamBold, TextSize = 22, Text = "Card Sets & Backs",
	})
	local headSub = label(panel, {
		Size = UDim2.new(1, -30, 0, 20), Position = UDim2.fromOffset(15, 34), ZIndex = 44,
		TextSize = 15, TextColor3 = SOFT_CREAM, TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "Sets theme the table. Backs can be picked on their own. Looks only.",
	})
	-- No title or info line on this page (the tabs name it): hide the labels, draw no plates.
	headTitle.Visible = false
	headSub.Visible = false

	-- Preview mode (local only: never sends a remote, never touches saved ids).
	-- Preview closes this panel, applies the set/back to the live table, and shows a
	-- top-center bar "Preview mode: <name>" with an X. The X (or opening Collection
	-- again) restores the equipped look and reopens this panel at the same scroll spot.
	local previewActive = false
	local savedScroll = Vector2.new(0, 0)
	local lastCollectionClick = 0
	local refresh, scroll -- assigned below
	local previewBar = Instance.new("Frame")
	previewBar.Name = "PreviewModeBar"
	previewBar.AnchorPoint = Vector2.new(0.5, 0)
	previewBar.Size = UDim2.fromOffset(460, 44)
	previewBar.Position = UDim2.new(0.5, 0, 0, 112) -- top centre BELOW the game title (the wordmark spans y 20 to 100) and the PanelTabs strip; never over Sort / Play / Discard
	previewBar.BackgroundColor3 = Color3.fromRGB(70, 48, 28)
	previewBar.Visible = false
	previewBar.ZIndex = 60
	previewBar.Parent = deps.screenGui
	roundCorner(previewBar, 10)
	local barStroke = Instance.new("UIStroke")
	barStroke.Color = Color3.fromRGB(222, 182, 104)
	barStroke.Thickness = 2
	barStroke.Parent = previewBar
	local barText = label(previewBar, {
		Size = UDim2.new(1, -60, 1, 0), Position = UDim2.fromOffset(14, 0), Font = Enum.Font.GothamBold,
		TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = CREAM, Text = "", ZIndex = 61,
	})
	local barX = Instance.new("TextButton")
	barX.Size = UDim2.fromOffset(32, 32)
	barX.AnchorPoint = Vector2.new(1, 0.5)
	barX.Position = UDim2.new(1, -6, 0.5, 0)
	barX.Font = Enum.Font.GothamBold
	barX.TextSize = 18
	barX.TextColor3 = CREAM
	barX.BackgroundColor3 = Color3.fromRGB(140, 60, 50)
	barX.Text = "X"
	barX.ZIndex = 61
	barX.Parent = previewBar
	roundCorner(barX, 8)

	-- Ends preview and restores the equipped look. reopen = bring this panel back.
	local function endPreview(reopen)
		if not previewActive then
			return
		end
		previewActive = false
		previewBar.Visible = false
		pcall(function() require(script.Parent.PreviewMode).finish() end) -- the real run is drawn again, run remotes work again
		pcall(CosmeticSetsView.stopPreview)
		if reopen then
			refresh()
			OverlayManager.closeAllExcept("cosmeticSets")
			popIn(backdrop, panel)
			local pos = savedScroll
			task.defer(function() scroll.CanvasPosition = pos end)
		end
	end
	local function startPreview(name, setId, backId)
		savedScroll = scroll.CanvasPosition
		previewActive = true
		barText.Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PreviewGuard")).barText(name)
		previewBar.Visible = true
		pcall(function() require(script.Parent.PreviewMode).begin(deps.screenGui:FindFirstChild("GameRoot") or deps.screenGui) end) -- look-only: sample hand, inert plates
		pcall(CosmeticSetsView.preview, setId, backId)
		popOut(backdrop, panel)
	end
	-- Escape presses the X (the one button of the preview bar); the dark area is not a thing here
	require(script.Parent.PopupDismiss).attach(previewBar, { policy = "button", press = function() endPreview(true) end, outside = false, button = true })
	barX.MouseButton1Click:Connect(function()
		playClickSfx()
		endPreview(true)
	end)
	if deps.collectionButton then
		deps.collectionButton.MouseButton1Click:Connect(function()
			lastCollectionClick = os.clock()
		end)
	end

	scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -96, 1, -54) -- the page has no title or info line now, so the list starts right under the tab strip; 96 px on the right keep clear of the close X (a phone showed only 1.5 rows under an empty band)
	scroll.Position = UDim2.fromOffset(15, 12) -- refresh() re-places it for a phone (Engine/CardSetsListLayout.scrollRect)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 41
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = scroll

	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(110, 30)
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -10)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 15
	closeButton.TextColor3 = CREAM
	closeButton.BackgroundColor3 = BROWN
	closeButton.Text = "Close"
	closeButton.ZIndex = 42
	closeButton.Parent = panel
	polishButton(closeButton, 8)
	deps.addButtonHoverScale(closeButton)

	-- Short unlock hint for a locked back tile (kept under ~28 characters so it fits at 15px).
	local LockedHints = require(Engine:WaitForChild("LockedHints"))
	local function backUnlockHint(back)
		return LockedHints.forBack(back)
	end

	-- Small round lock badge pinned to a corner of a thumbnail.
	local function lockBadge(parent)
		local badge = Instance.new("Frame")
		badge.Name = "LockBadge"
		badge.Size = UDim2.fromOffset(26, 26)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -4, 0, 4)
		badge.BackgroundColor3 = Color3.fromRGB(60, 44, 30)
		badge.ZIndex = 48
		badge.Parent = parent
		roundCorner(badge, 13)
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(222, 182, 104)
		stroke.Thickness = 1.5
		stroke.Parent = badge
		-- drawn padlock: a ring shackle over a body
		local shackle = Instance.new("Frame")
		shackle.Size = UDim2.fromOffset(10, 10)
		shackle.AnchorPoint = Vector2.new(0.5, 0)
		shackle.Position = UDim2.new(0.5, 0, 0, 4)
		shackle.BackgroundTransparency = 1
		shackle.ZIndex = 49
		shackle.Parent = badge
		roundCorner(shackle, 5)
		local shackleStroke = Instance.new("UIStroke")
		shackleStroke.Color = Color3.fromRGB(246, 232, 200)
		shackleStroke.Thickness = 2
		shackleStroke.Parent = shackle
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(14, 9)
		body.AnchorPoint = Vector2.new(0.5, 0)
		body.Position = UDim2.new(0.5, 0, 0, 12)
		body.BackgroundColor3 = Color3.fromRGB(246, 232, 200)
		body.ZIndex = 50
		body.Parent = badge
		roundCorner(body, 2)
	end

	local function sectionHeader(order, text)
		local holder = Instance.new("Frame")
		holder.Size = UDim2.new(1, -8, 0, 24)
		holder.BackgroundTransparency = 1
		holder.LayoutOrder = order
		holder.ZIndex = 41
		holder.Parent = scroll
		label(holder, {
			Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Text = text,
		})
	end

	-- One tile in the Card Backs grid: tall painted thumbnail (90x135), name, action.
	-- back == nil is the "Match my set" tile (shows the set's back).
	local function backTile(grid, order, back, cosmetics, backsUnlocked)
		local TL = ListLayout.backTile()
		local tile = Instance.new("Frame")
		tile.Size = UDim2.fromOffset(TL.w, TL.h)
		tile.BackgroundColor3 = Color3.fromRGB(35, 26, 18)
		tile.BackgroundTransparency = 0.12
		tile.LayoutOrder = order
		tile.ZIndex = 41
		tile.Parent = grid
		roundCorner(tile, 8)
		pcall(function() require(script.Parent.TavernKit).painted(tile, "wood_plate") end)

		local isOwned = back == nil or backsUnlocked[back.id] == true
		local isEquipped
		if back == nil then
			isEquipped = cosmetics.pickedCardBackId == nil
		else
			isEquipped = cosmetics.pickedCardBackId == back.id
		end

		local shown = back or CardBacks.getById(cosmetics.cardBackId)
		local thumb = CardBackView.thumb(tile, shown, {
			equipped = isEquipped, locked = not isOwned, zIndex = 42,
			isActive = function() return backdrop.Visible end,
		})
		thumb.AnchorPoint = Vector2.new(0.5, 0)
		thumb.Position = UDim2.new(0.5, 0, 0, 8)
		if not isOwned then
			lockBadge(thumb)
			label(thumb, {
				Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), TextSize = 15, TextWrapped = true,
				Font = Enum.Font.GothamBold, TextColor3 = CREAM, TextStrokeTransparency = 0.3,
				Text = backUnlockHint(back), ZIndex = 47,
			})
		end

		label(tile, {
			Size = UDim2.fromOffset(TL.name.w, TL.name.h), Position = UDim2.fromOffset(TL.name.x, TL.name.y),
			Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = isOwned and GOLD or SOFT_CREAM,
			TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, -- two lines, never cut
			Text = back == nil and "Match my set" or back.name,
		})

		local action = Instance.new("TextButton")
		action.Size = UDim2.fromOffset(TL.action.w, TL.action.h)
		action.AnchorPoint = Vector2.new(0.5, 0)
		action.Position = UDim2.new(0.5, 0, 0, TL.action.y)
		action.Font = Enum.Font.GothamBold
		action.TextSize = 15
		action.TextColor3 = CREAM
		action.BackgroundColor3 = BROWN
		action.ZIndex = 42
		action.Parent = tile
		polishButton(action, 8)
		if isEquipped then
			action.Text = "Equipped"
			action.AutoButtonColor = false
			action.BackgroundColor3 = Color3.fromRGB(150, 115, 50)
		elseif isOwned then
			action.Text = back == nil and "Use set's" or "Equip"
			action.MouseButton1Click:Connect(function()
				playClickSfx()
				EquipBackRemote:FireServer(back and back.id or nil)
			end)
		else
			action.Text = "Locked"
			action.AutoButtonColor = false
			action.TextColor3 = DIM
		end

		-- Preview this back on the live table (with the currently equipped set), locked or not.
		if back ~= nil then
			local previewBtn = Instance.new("TextButton")
			previewBtn.Size = UDim2.fromOffset(TL.preview.w, TL.preview.h)
			previewBtn.AnchorPoint = Vector2.new(0.5, 0)
			previewBtn.Position = UDim2.new(0.5, 0, 0, TL.preview.y)
			previewBtn.Font = Enum.Font.GothamBold
			previewBtn.TextSize = 15
			previewBtn.TextColor3 = GOLD
			previewBtn.BackgroundColor3 = Color3.fromRGB(50, 38, 28)
			previewBtn.Text = "Preview"
			previewBtn.ZIndex = 42
			previewBtn.Parent = tile
			polishButton(previewBtn, 8)
			previewBtn.MouseButton1Click:Connect(function()
				playClickSfx()
				startPreview(back.name, cosmetics.equippedSetId or CosmeticSets.DefaultId, back.id)
			end)
		end
	end

	-- 3-part preview for a set row: backdrop thumbnail, its back, a sample card face tinted by the set.
	local function setPreview(row, set, back, isOwned, at)
		local holder = Instance.new("Frame")
		holder.Size = UDim2.fromOffset(330, 126)
		holder.Position = UDim2.fromOffset(at.x, at.y)
		holder.BackgroundTransparency = 1
		holder.ZIndex = 42
		holder.Parent = row

		local bd = Instance.new("ImageLabel")
		bd.Size = UDim2.fromOffset(170, 126)
		bd.Position = UDim2.fromOffset(0, 0)
		bd.BackgroundColor3 = Color3.fromRGB(86, 70, 52)
		local image = set.backdropImage
		bd.Image = (image and image ~= "rbxassetid://0") and image or (ArtAssets.gameplayBackground or "rbxassetid://0")
		bd.ScaleType = Enum.ScaleType.Crop
		bd.ImageColor3 = isOwned and Color3.new(1, 1, 1) or Color3.fromRGB(192, 192, 192) -- dim 25 percent at most, never near-black
		bd.ZIndex = 42
		bd.Parent = holder
		roundCorner(bd, 8)
		local bdStroke = Instance.new("UIStroke")
		local tint = CosmeticSets.themeOf(set).skin.colors
		local tb = tint and tint.button
		bdStroke.Color = tb and Color3.fromRGB(tb[1], tb[2], tb[3]) or Color3.fromRGB(222, 182, 104)
		bdStroke.Thickness = 3
		bdStroke.Parent = bd
		if not isOwned then
			lockBadge(bd)
		end

		local backThumb = CardBackView.thumb(holder, back, {
			size = Vector2.new(70, 105), locked = not isOwned, shimmer = false, zIndex = 42,
		})
		backThumb.Position = UDim2.fromOffset(182, 10)

		local face = Instance.new("Frame")
		face.Size = UDim2.fromOffset(70, 105)
		face.Position = UDim2.fromOffset(260, 10)
		face.BackgroundColor3 = isOwned and Color3.fromRGB(246, 236, 214) or Color3.fromRGB(130, 130, 130)
		face.ZIndex = 42
		face.Parent = holder
		roundCorner(face, 6)
		local faceStroke = Instance.new("UIStroke")
		faceStroke.Thickness = 2.5
		local trim = back and back.colors.trim or { 205, 170, 95 }
		faceStroke.Color = Color3.fromRGB(trim[1], trim[2], trim[3])
		faceStroke.Parent = face
		-- the set's skin on the sample card front: paper, border colour, court ornament and frame art
		local theme = CosmeticSets.themeOf(set)
		if isOwned and not theme.face.neutral then
			local p, b = theme.face.paper, theme.face.border
			face.BackgroundColor3 = Color3.fromRGB(p[1], p[2], p[3])
			faceStroke.Color = Color3.fromRGB(b[1], b[2], b[3])
			local SFT = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SetFaceTheme"))
			if SFT.of(set.id) then -- the themed face: tinted ivory paper, the set's edge colour (SetSkin.cardLayers adds border and ornaments)
				local pp = SFT.paperOf(set.id)
				face.BackgroundColor3 = Color3.fromRGB(pp[1], pp[2], pp[3])
				local e = SFT.of(set.id).edge
				faceStroke.Color = Color3.fromRGB(e[1], e[2], e[3])
			end
		end
		SetSkin.cardLayers(face, 42, "K", theme.skin)
		label(face, {
			Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 30,
			TextColor3 = Color3.fromRGB(60, 40, 22), Text = "K", ZIndex = 44,
		})
	end

	-- the painted shelf wall (cardsets_room_a): a paged grid of framed slots; the plain scrolling list stays for small windows and a missing id
	local room = require(script.Parent.CardSetsRoom).new({
		panel = panel, screenGui = deps.screenGui, roundCorner = roundCorner, playClickSfx = playClickSfx, label = label,
		isOpen = function() return backdrop.Visible end, hide = { scroll },
		CosmeticSets = CosmeticSets, CardBacks = CardBacks, CardBackView = CardBackView, SetSkin = SetSkin,
		getState = deps.getLatestState, backHint = backUnlockHint,
		actions = {
			equipSet = function(id) EquipRemote:FireServer(id) end,
			buySet = function(id) BuyRemote:FireServer(id) end,
			equipBack = function(id) EquipBackRemote:FireServer(id) end,
			preview = function(name, setId, backId) startPreview(name, setId, backId) end,
		},
	})
	deps.screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if backdrop.Visible and not previewActive then refresh() end
	end)

	refresh = function()
		if room.layout() then
			room.paint()
			return
		end
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local state = deps.getLatestState()
		local cosmetics = state and state.cosmetics or { equippedSetId = CosmeticSets.DefaultId, unlockedSetIds = { CosmeticSets.DefaultId } }
		local unlocked = {}
		for _, id in ipairs(cosmetics.unlockedSetIds) do
			unlocked[id] = true
		end
		local tips = state and state.tips or 0
		-- a phone stacks each row and starts the list under the close X (Engine/CardSetsListLayout)
		local sw = backdrop.AbsoluteSize.X > 0 and backdrop.AbsoluteSize.X or deps.screenGui.AbsoluteSize.X
		listCompact = ListLayout.isCompact(sw)
		local sr = ListLayout.scrollRect(listCompact, require(Engine:WaitForChild("TomeFallback")).GO_CLEAR) -- clear of the Go tab
		scroll.Position, scroll.Size = UDim2.fromOffset(sr.x, sr.y), UDim2.new(1, sr.w, 1, sr.h)
		local rowW = sw + sr.w - 8
		local RL = ListLayout.setRow(rowW, listCompact)
		local function textSize(r) return listCompact and UDim2.fromOffset(r.w, r.h) or UDim2.new(1, -490, 0, r.h) end
		local function placeBtn(btn, r, anchorY)
			if listCompact then
				btn.AnchorPoint, btn.Position = Vector2.new(0, 0), UDim2.fromOffset(r.x, r.y)
			else
				btn.AnchorPoint, btn.Position = Vector2.new(1, 0.5), UDim2.new(1, -r.right, 0, r.cy)
			end
			btn.Size = UDim2.fromOffset(r.w, r.h)
		end

		for order, set in ipairs(CosmeticSets.Definitions) do
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, RL.h)
			row.BackgroundColor3 = Color3.fromRGB(35, 26, 18)
			row.BackgroundTransparency = 0.12 -- over the room's wall: a wood plate, not a flat box
			row.LayoutOrder = order
			row.ZIndex = 41
			row.Parent = scroll
			roundCorner(row, 8)
			pcall(function() require(script.Parent.TavernKit).painted(row, "wood_plate") end)

			local isOwned = unlocked[set.id] == true
			local isEquipped = cosmetics.equippedSetId == set.id and table.find(cosmetics.unlockedSetIds or {}, set.id) ~= nil
			local back = CardBacks.getById(set.cardBackId)
			setPreview(row, set, back, isOwned, RL.preview)
			label(row, {
				Size = textSize(RL.name), Position = UDim2.fromOffset(RL.name.x, RL.name.y),
				Font = Enum.Font.GothamBold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = isOwned and GOLD or SOFT_CREAM, Text = set.name,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			label(row, {
				Size = textSize(RL.desc), Position = UDim2.fromOffset(RL.desc.x, RL.desc.y),
				TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = SOFT_CREAM, TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd,
				Text = set.description,
			})
			label(row, {
				Size = textSize(RL.unlock), Position = UDim2.fromOffset(RL.unlock.x, RL.unlock.y),
				TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
				TextWrapped = true, TextColor3 = isOwned and SOFT_CREAM or GOLD,
				TextTruncate = Enum.TextTruncate.AtEnd, Text = CosmeticSets.unlockText(set),
			})

			local action = Instance.new("TextButton")
			placeBtn(action, RL.action)
			action.Font = Enum.Font.GothamBold
			action.TextSize = 15
			action.TextColor3 = CREAM
			action.BackgroundColor3 = BROWN
			action.ZIndex = 42
			action.Parent = row
			polishButton(action, 8)

			if isEquipped then
				action.Text = "Equipped"
				action.AutoButtonColor = false
				action.BackgroundColor3 = Color3.fromRGB(150, 115, 50)
			elseif isOwned then
				action.Text = "Equip"
				action.MouseButton1Click:Connect(function()
					playClickSfx()
					EquipRemote:FireServer(set.id)
				end)
			elseif set.unlock.kind == "tips" then
				action.Text = string.format("Buy (%d)", math.floor(set.unlock.price))
				if tips < set.unlock.price then
					action.TextColor3 = DIM
				end
				action.MouseButton1Click:Connect(function()
					playClickSfx()
					BuyRemote:FireServer(set.id)
				end)
			else
				action.Text = "Locked"
				action.AutoButtonColor = false
				action.TextColor3 = DIM
			end

			-- Preview: local only (CosmeticSetsView override), works for locked sets too.
			local previewButton = Instance.new("TextButton")
			placeBtn(previewButton, RL.previewBtn)
			previewButton.Font = Enum.Font.GothamBold
			previewButton.TextSize = 15
			previewButton.TextColor3 = GOLD
			previewButton.BackgroundColor3 = Color3.fromRGB(50, 38, 28)
			previewButton.Text = "Preview"
			previewButton.ZIndex = 42
			previewButton.Parent = row
			polishButton(previewButton, 8)
			previewButton.MouseButton1Click:Connect(function()
				playClickSfx()
				startPreview(set.name, set.id, set.cardBackId)
			end)
		end

		-- Card backs: pick any unlocked one, independent of the set.
		sectionHeader(100, "Card Backs")
		local backsUnlocked = {}
		for _, id in ipairs(cosmetics.unlockedCardBackIds or { CardBacks.DefaultId }) do
			backsUnlocked[id] = true
		end
		cosmetics.cardBackId = cosmetics.cardBackId or CardBacks.DefaultId
		local grid = Instance.new("Frame")
		grid.Name = "BacksGrid"
		grid.Size = UDim2.new(1, -8, 0, 0)
		grid.AutomaticSize = Enum.AutomaticSize.Y
		grid.BackgroundTransparency = 1
		grid.LayoutOrder = 101
		grid.ZIndex = 41
		grid.Parent = scroll
		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.fromOffset(132, 262)
		gridLayout.CellPadding = UDim2.fromOffset(10, 10)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = grid
		backTile(grid, 0, nil, cosmetics, backsUnlocked)
		for i, back in ipairs(CardBacks.Definitions) do
			backTile(grid, i, back, cosmetics, backsUnlocked)
		end
	end

	require(script.Parent.PanelTabs).attach(backdrop, "cosmeticSets", deps.playClickSfx, panel) -- shared tab strip + Back
	OverlayManager.register("cosmeticSets", function()
		if previewActive then
			-- Another overlay opened: end preview. If it was the Collection button, put this
			-- panel back instead (after that handler finishes) so the player returns to it.
			endPreview(false)
			if os.clock() - lastCollectionClick < 0.5 then
				task.defer(function()
					lastCollectionClick = 0
					refresh()
					OverlayManager.closeAllExcept("cosmeticSets")
					popIn(backdrop, panel)
					local pos = savedScroll
					task.defer(function() scroll.CanvasPosition = pos end)
				end)
			end
			return
		end
		popOut(backdrop, panel)
	end)

	local function openThisPanel()
		playClickSfx()
		endPreview(false)
		OverlayManager.closeAllExcept("cosmeticSets")
		refresh()
		popIn(backdrop, panel)
	end
	OverlayManager.registerOpener("cosmeticSets", openThisPanel) -- Tome tabs and the Menu open it from here
	deps.openButton.MouseButton1Click:Connect(openThisPanel)
	require(script.Parent.CloseX).retire(closeButton)
	require(script.Parent.CloseX).attach(panel, function()
		playClickSfx()
		popOut(backdrop, panel)
	end)

	deps.StateUpdatedRemote.OnClientEvent:Connect(function()
		task.defer(function()
			if backdrop.Visible then
				refresh()
			end
		end)
	end)

	return {}
end
