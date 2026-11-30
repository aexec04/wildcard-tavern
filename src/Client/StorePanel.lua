-- The Tavern Store: four painted bundle cards (Starter Pack, Card Set Bundle, VIP, One More Round) with what they
-- hold, an owned ribbon and a price. FAIR: cosmetics and convenience only; the header says so. Prices come from
-- MarketplaceService when the item has a real id, otherwise honest fallback text ("Coming soon" in the live game,
-- "Free in Studio" in Studio). Buying sends the `StorePurchase` remote; the server prompts the real purchase and
-- grants through ProcessReceipt / pass checks. Art is emoji until the `store_subjects` images exist.
--
-- init(deps): { screenGui, openButton, polishPanel, polishButton, roundCorner, playClickSfx, popIn, popOut, purchaseRemote }
-- update(state): called from render in a pcall; keeps an open panel current and opens it once per state.storePrompt.
local MarketplaceService = game:GetService("MarketplaceService")

local OverlayManager = require(script.Parent.OverlayManager)
local PanelLayout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PanelLayout"))
local Kit = require(script.Parent.TavernKit)
local StoreLayout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("StoreLayout")) -- panel numbers, tested at every size

local Store = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Store"))
local StoreStyle = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("StoreStyle")) -- tints, tags, chips, outline numbers (tested)

local StorePanel = {}

local INK = Color3.fromRGB(60, 40, 22)
local PARCHMENT = Color3.fromRGB(222, 198, 150)
local GOLD = Color3.fromRGB(222, 182, 104)
local CREAM = Color3.fromRGB(250, 235, 200)
local WOOD = Color3.fromRGB(86, 58, 34)
local GREEN = Color3.fromRGB(70, 110, 65)

local ui
local lastPromptSeq = 0
local priceCache = {} -- [roblox id] = text
local pricePending = {}

-- Text under an item's name: owned, free in Studio, coming soon, a real price, or a plain fallback.
function StorePanel.priceText(row, cache)
	return Store.priceLine(row, cache)
end

local function fetchPrice(row)
	if row.robloxId <= 0 or priceCache[row.robloxId] or pricePending[row.robloxId] then
		return
	end
	pricePending[row.robloxId] = true
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(row.robloxId, row.kind == "pass" and Enum.InfoType.GamePass or Enum.InfoType.Product)
		end)
		pricePending[row.robloxId] = nil
		local price = ok and info and info.PriceInRobux or nil
		if price then
			priceCache[row.robloxId] = "R$ " .. tostring(math.floor(price))
			if ui and ui.backdrop.Visible then
				StorePanel.refresh()
			end
		end
	end)
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	l.ZIndex = 33
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- Button looks (numbers in Engine/StoreLayout.BUTTON, tested): a brown plate with cream text for Owned, Info and Coming soon,
-- the normal green with cream text for Buy and the Studio free state. Always fully opaque, 16 px.
local function paintButton(button, kind, outline)
	local B = StoreLayout.BUTTON[kind]
	button.BackgroundColor3 = Color3.fromRGB(B.fill[1], B.fill[2], B.fill[3])
	button.BackgroundTransparency = 0
	button.TextColor3 = Color3.fromRGB(B.text[1], B.text[2], B.text[3])
	button.TextTransparency = 0
	button.TextStrokeTransparency = 1
	button.TextSize = StoreLayout.BUTTON.textSize
	for _, c in ipairs(button:GetChildren()) do
		if c:IsA("UIGradient") then c:Destroy() end
	end
	if outline then
		local st = button:FindFirstChildOfClass("UIStroke")
		if st then st.Color = GOLD; st.Thickness = 2 end
	end
end

-- Heavy dark outline and pill chips (Client/LabelOutline); a missing module (a test stub) leaves the plain look.
local function outline(l, opts)
	pcall(function() require(script.Parent.LabelOutline).apply(l, opts) end)
end
local function pill(parent, text, fill, rect, z)
	local ok, p = pcall(function() return require(script.Parent.LabelOutline).pill(parent, text, fill, rect, z) end)
	return ok and p or nil
end

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

-- One offer card, top to bottom (rects in Engine/StoreLayout.rects): tag pill, icon well, name, description, reward chips, perks, price, Buy plate.
-- On a phone (`pl` = StoreLayout.phone) the card is a slot of the scrolling page: icon, name, one line promise, three perk lines, price and Buy plate
-- (StoreLayout.phoneCard); the reward chips are left out there (the promise and perks say what the offer holds).
local function buildCard(row, order, pl)
	local R = pl and pl.parts or StoreLayout.rects()
	local item = Store.getById(row.id)
	local card = Instance.new("Frame")
	card.Name = "Item_" .. row.id
	card.Size = pl and UDim2.fromOffset(pl.cardW, StoreLayout.PHONE_CARD_H) or UDim2.fromOffset(StoreLayout.CARD_W, StoreLayout.CARD_H)
	if pl then card.Position = UDim2.fromOffset(pl.cards[order].x, pl.cards[order].y) end
	card.LayoutOrder = order
	card.BackgroundColor3 = PARCHMENT
	card.ZIndex = 32
	card.Parent = pl and ui.scroll or ui.row
	ui.roundCorner(card, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color = row.owned and GREEN or GOLD
	stroke.Thickness = 2.5
	stroke.Parent = card

	local well = Instance.new("Frame")
	well.Name = "Well"
	well.Size = UDim2.fromOffset(R.well.w, R.well.h)
	well.Position = UDim2.fromOffset(R.well.x, R.well.y)
	well.BackgroundColor3 = WOOD
	well.ZIndex = 33
	well.Parent = card
	ui.roundCorner(well, R.well.w / 2)
	local ring = Instance.new("UIStroke")
	ring.Color = GOLD
	ring.Thickness = 2
	ring.Parent = well
	local icon = label(well, { Size = UDim2.fromScale(1, 1), Text = row.icon, TextSize = pl and 30 or 40, TextColor3 = CREAM, ZIndex = 34 })
	pcall(function() -- a recorded launch icon wins, then the bundle art, then the emoji
		local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
		local artId = require(Engine:WaitForChild("LaunchIcons")).imageFor(row.id, require(Engine:WaitForChild("ContentArt")).store_bundles)
		if artId then
			require(script.Parent.PatronPlaque).applyById(well, artId, { emojiLabel = icon, zIndex = 35, cornerRadius = R.well.w / 2 })
		end
	end)

	local nameLabel = label(card, { Name = "Name", Size = UDim2.fromOffset(R.name.w, R.name.h), Position = UDim2.fromOffset(R.name.x, R.name.y), Text = row.name, TextSize = pl and 18 or 19, TextTruncate = pl and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None, TextXAlignment = pl and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center })
	local descLabel = label(card, {
		Name = "Desc", Size = UDim2.fromOffset(R.desc.w, R.desc.h), Position = UDim2.fromOffset(R.desc.x, R.desc.y), Text = row.description, TextSize = 15,
		Font = Enum.Font.GothamMedium, TextWrapped = not pl, TextYAlignment = pl and Enum.TextYAlignment.Center or Enum.TextYAlignment.Top,
		TextXAlignment = pl and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd, -- three lines at most (one line on a phone), so every card lines up
	})
	local perksLabel = label(card, {
		Name = "Perks", Size = UDim2.fromOffset(R.perks.w, R.perks.h), Position = UDim2.fromOffset(R.perks.x, R.perks.y), Text = "• " .. table.concat(row.perks or {}, "\n• "),
		TextSize = 15, Font = Enum.Font.GothamMedium, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = INK,
		TextTruncate = Enum.TextTruncate.AtEnd, -- three lines at most, so a long list ends in an ellipsis and never runs into the price and the Buy plate
	})
	local priceText = StorePanel.priceText(row, priceCache)
	local priceOnPlate = row.available and StoreStyle.buyText("Buy", priceText) ~= "Buy" -- a real price rides on the green plate
	local priceLabel = label(card, {
		Name = "Price", Size = UDim2.fromOffset(R.price.w, R.price.h), Position = UDim2.fromOffset(R.price.x, R.price.y), Text = priceOnPlate and "" or priceText, TextSize = 15,
		TextColor3 = row.owned and GREEN or INK, TextXAlignment = pl and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center,
	})

	pcall(function() -- the equipped Card Set's paper, edge and dark ink (7:1); Owned keeps its green ring and price, classic keeps parchment
		local labels = { { nameLabel, INK }, { descLabel, INK }, { perksLabel, INK } }
		if not row.owned then table.insert(labels, { priceLabel, INK }) end
		require(script.Parent.PopupSkin).paper(card, nil, (not row.owned) and stroke or nil, labels, { fill = PARCHMENT, edge = GOLD })
	end)

	-- the type tint: a soft top-to-bottom gradient over the paper (sees through, so a Card Set's paper still shows); ink stays 4.5:1 or better
	local tint = StoreStyle.tint(row)
	local wash = Instance.new("Frame")
	wash.Name = "Tint"
	wash.Size = UDim2.fromScale(1, 1)
	wash.BackgroundColor3 = rgb(tint.top)
	wash.BackgroundTransparency = StoreStyle.WASH_TRANSPARENCY
	wash.BorderSizePixel = 0
	wash.ZIndex = 32
	wash.Parent = card
	ui.roundCorner(wash, 12)
	pcall(function()
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(rgb(tint.top), rgb(tint.bottom))
		g.Parent = wash
	end)

	-- reward chips: an icon and a count for each kind of thing the offer holds
	local chips = pl and {} or StoreStyle.chips(row, item and item.contents)
	local chipRects = StoreLayout.chipRects(#chips)
	for i, chip in ipairs(chips) do
		local cr = chipRects[i]
		local frame = Instance.new("Frame")
		frame.Name = "Chip_" .. i
		frame.Position = UDim2.fromOffset(cr.x, cr.y)
		frame.Size = UDim2.fromOffset(cr.w, cr.h)
		frame.BackgroundColor3 = WOOD
		frame.BorderSizePixel = 0
		frame.ZIndex = 33
		frame.Parent = card
		ui.roundCorner(frame, 10)
		local rim = Instance.new("UIStroke")
		rim.Color = GOLD
		rim.Thickness = 1.5
		rim.Parent = frame
		local count = label(frame, { Name = "Count", Size = UDim2.fromScale(1, 1), Text = chip.icon .. " " .. StoreStyle.chipText(chip), TextSize = 15, TextColor3 = CREAM, ZIndex = 34 })
		outline(count, { thickness = 2 })
	end

	-- the tag pill (Owned, Best Value, Limited, One time, Soon)
	local tag = StoreStyle.tagFor(row, item)
	if tag then
		pill(card, tag.text, tag.fill, R.tag, 35)
	end

	local button = Instance.new("TextButton")
	button.Name = "Buy"
	button.Size = pl and UDim2.fromOffset(R.buy.w, R.buy.h) or UDim2.new(1, -36, 0, 44) -- 44 px touch target (TavernKit look)
	button.Position = pl and UDim2.fromOffset(R.buy.x, R.buy.y) or UDim2.new(0, 18, 1, -52)
	button.ZIndex = 34
	button.Parent = card
	if row.owned then
		Kit.skin(button, "Thank you", "secondary") -- the Owned pill above already says Owned; the button must not repeat it
		paintButton(button, "plate")
		button.Active = false
	elseif row.available then
		Kit.skin(button, StoreStyle.buyText(row.studioFree and "Take for free" or "Buy", priceText), "primary")
		paintButton(button, "buy")
		pcall(function() Kit.setPlateButton(button, "primary") end) -- the equipped Card Set's green plate; classic keeps the flat green
		button.MouseButton1Click:Connect(function()
			ui.playClickSfx()
			ui.purchaseRemote:FireServer(row.id)
		end)
	else
		Kit.skin(button, row.listOnly and "Info" or "Coming soon", "secondary")
		paintButton(button, "plate", row.listOnly) -- Info keeps the gold outline of an active button
		button.Active = false
	end
	outline(button) -- the plate word wears the shared heavy outline
	return card
end

function StorePanel.refresh()
	if not ui then
		return
	end
	local state = ui.getLatestState and ui.getLatestState()
	local view = state and state.store
	if view then
		local built = false
		for _, child in ipairs((ui.phone and ui.scroll or ui.row):GetChildren()) do
			if child:IsA("GuiObject") and child.Name:sub(1, 5) == "Item_" then built = true break end
		end
		-- the same items, owned states and prices as the cards on screen: keep them (no teardown on every state tick)
		if not ui.buildCache:shouldBuild(Store.viewKey(view, priceCache)) and built then return end
	else
		ui.buildCache:reset()
	end
	for _, host in ipairs({ ui.row, ui.scroll }) do -- the cards of either layout
		for _, child in ipairs(host:GetChildren()) do
			if child:IsA("GuiObject") and child.Name:sub(1, 5) == "Item_" then
				child:Destroy()
			end
		end
	end
	if not view then
		return
	end
	local shown = {}
	for _, row in ipairs(view.items) do
		fetchPrice(row)
		if not ui.phone or ui.tab == "all" or row.category == ui.tab then shown[#shown + 1] = row end
	end
	if ui.phone then ui.phone = StoreLayout.phone(ui.phone.panel.w, ui.phone.panel.h + ui.phone.panel.y, #shown) end -- the page is as tall as its cards
	for i, row in ipairs(shown) do
		buildCard(row, i, ui.phone)
	end
	if ui.phone then
		ui.scroll.CanvasSize = UDim2.fromOffset(0, ui.phone.canvasH)
		ui.scroll.CanvasPosition = Vector2.new(0, math.min(ui.scroll.CanvasPosition.Y, math.max(0, ui.phone.canvasH - ui.scroll.AbsoluteSize.Y)))
	end
	if ui.resize then ui.resize() end -- new Buy plates take the 44 px on screen height
end

function StorePanel.init(deps)
	local backdrop = Instance.new("Frame")
	backdrop.Name = "StoreBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.4
	backdrop.Visible = false
	backdrop.Active = true -- the dark area sinks clicks too: nothing reaches the game behind
	backdrop.ZIndex = 30
	backdrop.Parent = deps.screenGui
	require(script.Parent.MenuTitleHider).bind(deps.screenGui, backdrop)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(StoreLayout.PANEL_W, StoreLayout.PANEL_H)
	panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	panel.ZIndex = 31
	panel.Active = true -- the panel body sinks clicks: nothing reaches the game behind
	panel.Parent = backdrop
	deps.polishPanel(panel, 16, "wood")
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	local wasPhone = false
	local function resize()
		local size = deps.screenGui.AbsoluteSize
		local phone = StoreLayout.isPhone(size.X, size.Y)
		if phone then
			-- phone page: scale 1 (no word shrinks), full width below the tab strip, the cards scroll (StoreLayout.phone)
			fit.Scale = 1
			local count = 0
			for _, c in ipairs(ui and ui.scroll and ui.scroll:GetChildren() or {}) do
				if c:IsA("GuiObject") and c.Name:sub(1, 5) == "Item_" then count = count + 1 end
			end
			local L = StoreLayout.phone(size.X, size.Y, count)
			local rebuild = ui and (not ui.phone or ui.phone.key ~= L.key)
			if ui then ui.phone = L end
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.fromOffset(L.panel.x, L.panel.y)
			panel.Size = UDim2.fromOffset(L.panel.w, L.panel.h)
			wasPhone = true
			if ui then
				ui.row.Visible = false
				ui.scroll.Visible, ui.tabs.Visible = true, true
				ui.scroll.Position, ui.scroll.Size = UDim2.fromOffset(L.scroll.x, L.scroll.y), UDim2.fromOffset(L.scroll.w, L.scroll.h)
				ui.tabs.Position, ui.tabs.Size = UDim2.fromOffset(L.tabs.x, L.tabs.y), UDim2.fromOffset(L.tabs.w, L.tabs.h)
				ui.tabs.CanvasSize = UDim2.fromOffset(L.tabs.canvasW, 0)
				ui.promise.Parent = ui.scroll
				ui.promise.Position, ui.promise.Size = UDim2.fromOffset(L.note.x, L.note.y), UDim2.fromOffset(L.note.w, L.note.h)
				ui.promise.TextWrapped, ui.promise.TextSize = true, 15
				ui.promise.TextXAlignment, ui.promise.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
				ui.title.Position, ui.title.Size, ui.title.TextSize = UDim2.fromOffset(L.title.x, L.title.y), UDim2.fromOffset(L.title.w, L.title.h), L.title.size
				ui.title.TextXAlignment = Enum.TextXAlignment.Left
				ui.title.Visible = true
				if rebuild then
					ui.buildCache:reset()
					StorePanel.refresh() -- other card width or column count: build the cards again
				end
			end
			local x = panel:FindFirstChild("CloseX")
			if x then x.Size = UDim2.fromOffset(44, 44) end
			return
		end
		if ui then ui.phone = nil end
		if wasPhone then -- back to the wide panel (a rotated window): centred, below the strip like PanelTabs left it
			wasPhone = false
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.new(0.5, 0, 0.5, PanelLayout.STRIP_NUDGE)
			panel:SetAttribute("TabShifted", true)
			panel.Size = UDim2.fromOffset(StoreLayout.PANEL_W, StoreLayout.PANEL_H)
			if ui then
				ui.row.Visible = true
				ui.scroll.Visible, ui.tabs.Visible = false, false
				ui.promise.Parent = panel
				ui.promise.Position, ui.promise.Size = UDim2.fromOffset(56, 46), UDim2.new(1, -112, 0, 22)
				ui.promise.TextWrapped, ui.promise.TextSize = false, 16
				ui.promise.TextXAlignment, ui.promise.TextYAlignment = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center
				ui.title.Position, ui.title.Size, ui.title.TextSize = UDim2.fromOffset(56, 8), UDim2.new(1, -112, 0, 36), 26
				ui.title.TextXAlignment = Enum.TextXAlignment.Center
				ui.buildCache:reset()
				StorePanel.refresh()
			end
		end
		fit.Scale = StoreLayout.scale(size.X, size.Y)
		local bh = StoreLayout.touchH(fit.Scale) -- stays 44 px on screen when the panel shrinks
		local c = panel:FindFirstChild("Close")
		if c then c.Size = UDim2.fromOffset(160, bh) end
		local x = panel:FindFirstChild("CloseX") -- the round X keeps a 44 px hit area on screen (the disc stays the same size)
		if x then x.Size = UDim2.fromOffset(bh, bh) end
		for _, d in ipairs(panel:GetDescendants()) do
			if d.Name == "Price" and d:IsA("TextLabel") then d.Position = UDim2.fromOffset(8, StoreLayout.rects(fit.Scale).price.y) end
			if d.Name == "Perks" then d.Visible = StoreLayout.showPerks(fit.Scale) end
			if d.Name == "Buy" and d:IsA("TextButton") then
				d.Size = UDim2.new(1, -36, 0, bh)
				d.Position = UDim2.new(0, 18, 1, -4 - bh)
			end
		end
	end
	resize()
	deps.screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)

	local titleLabel = label(panel, { Name = "Title", Size = UDim2.new(1, -112, 0, 36), Position = UDim2.fromOffset(56, 8), Text = "The Tavern Store", TextSize = 26, TextColor3 = CREAM })
	local promiseLabel = label(panel, {
		Name = "Promise", Size = UDim2.new(1, -112, 0, 22), Position = UDim2.fromOffset(56, 46),
		Text = "Cosmetics and small conveniences only. Nothing here helps you win.", TextSize = 16, TextColor3 = GOLD,
		Font = Enum.Font.GothamMedium,
	})

	outline(titleLabel)
	outline(promiseLabel, { thickness = 2 })

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.Size = UDim2.new(1, -30, 0, StoreLayout.CARD_H)
	row.Position = UDim2.fromOffset(StoreLayout.ROW_X, StoreLayout.ROW_Y)
	row.BackgroundTransparency = 1
	row.ZIndex = 31
	row.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 14)
	layout.Parent = row

	-- phone page (StoreLayout.phone): category tabs in a horizontal scroller and one vertical scroller of cards; hidden on the wide panel
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Cards"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = GOLD
	scroll.ScrollBarImageTransparency = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	scroll.CanvasSize = UDim2.new()
	scroll.ClipsDescendants = true
	scroll.Active = true
	scroll.ZIndex = 31
	scroll.Visible = false
	scroll.Parent = panel
	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "Tabs"
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.ScrollBarThickness = 0
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.None
	tabs.CanvasSize = UDim2.new()
	tabs.ClipsDescendants = true
	tabs.Active = true
	tabs.ZIndex = 32
	tabs.Visible = false
	tabs.Parent = panel
	local tabButtons = {}
	local function paintTabs(selected)
		for id, b in pairs(tabButtons) do
			b.BackgroundColor3 = id == selected and Color3.fromRGB(40, 100, 50) or WOOD
			b.TextColor3 = CREAM
		end
	end
	for _, r in ipairs(StoreLayout.tabRects()) do
		local b = Instance.new("TextButton")
		b.Name = "Tab_" .. r.id
		b.Size = UDim2.fromOffset(r.w, r.h)
		b.Position = UDim2.fromOffset(r.x, r.y)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 16
		b.Text = r.text
		b.AutoButtonColor = false
		b.BorderSizePixel = 0
		b.ZIndex = 33
		b.Parent = tabs
		deps.roundCorner(b, 8)
		local st = Instance.new("UIStroke")
		st.Color = GOLD
		st.Thickness = 1.5
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = b
		tabButtons[r.id] = b
		b.MouseButton1Click:Connect(function()
			if ui.tab == r.id then return end
			deps.playClickSfx()
			ui.tab = r.id
			paintTabs(r.id)
			ui.buildCache:reset()
			StorePanel.refresh()
			ui.scroll.CanvasPosition = Vector2.new(0, 0)
		end)
	end
	paintTabs("all")

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Size = UDim2.fromOffset(160, 44)
	close.AnchorPoint = Vector2.new(0.5, 1)
	close.Position = UDim2.new(0.5, 0, 1, -12)
	close.ZIndex = 33
	close.Parent = panel
	Kit.skin(close, "Close", "secondary")
	pcall(function() -- the equipped Card Set's panel colours and ink (7:1); classic keeps the wood panel
		local pStroke = panel:FindFirstChildOfClass("UIStroke")
		require(script.Parent.PopupSkin).dark(panel, pStroke, { { titleLabel, CREAM }, { promiseLabel, GOLD } },
			{ plate = Color3.fromRGB(40, 30, 22), edge = pStroke and pStroke.Color })
		Kit.setPlateButton(close, "secondary")
	end)
	resize() -- the Close plate exists now

	ui = {
		resize = resize, buildCache = Store.newBuildCache(), scroll = scroll, tabs = tabs, promise = promiseLabel, title = titleLabel, tab = "all",
		backdrop = backdrop, panel = panel, row = row, roundCorner = deps.roundCorner, polishButton = deps.polishButton,
		playClickSfx = deps.playClickSfx, purchaseRemote = deps.purchaseRemote, getLatestState = deps.getLatestState,
		popIn = deps.popIn, popOut = deps.popOut,
	}

	local function open()
		deps.playClickSfx()
		OverlayManager.closeAllExcept("store")
		StorePanel.refresh()
		deps.popIn(backdrop, panel)
		pcall(function() -- tuning data: the Store panel was opened (server counts it against the hourly event budget)
			local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
			local remote = remotes and remotes:FindFirstChild("StoreOpened")
			if remote then
				remote:FireServer()
			end
		end)
	end
	ui.open = open
	require(script.Parent.PanelTabs).attach(backdrop, "store", deps.playClickSfx, panel) -- shared tab strip + Back
	OverlayManager.register("store", function() deps.popOut(backdrop, panel) end)
	OverlayManager.registerOpener("store", open)
	deps.openButton.MouseButton1Click:Connect(open)
	require(script.Parent.CloseX).retire(close) -- the round X replaces the text Close
	require(script.Parent.CloseX).attach(panel, function()
		deps.playClickSfx()
		deps.popOut(backdrop, panel)
	end)
	ui.resize() -- the round X exists now: give it its 44 px on screen hit area
end

function StorePanel.update(state)
	if not ui and type(state) == "table" and type(state.storePrompt) == "number" and state.storePrompt > lastPromptSeq and StorePanel.lazyBuild then
		StorePanel.lazyBuild() -- the one-time Starter Pack prompt needs the panel: build it now (Client/LazyPanel)
	end
	if not ui or type(state) ~= "table" then
		return
	end
	if ui.backdrop.Visible then
		StorePanel.refresh()
	end
	local seq = state.storePrompt
	if type(seq) == "number" and seq > lastPromptSeq then
		lastPromptSeq = seq
		if not ui.backdrop.Visible then
			ui.open() -- the one-time Starter Pack prompt after the second run
		end
	end
end

return StorePanel
