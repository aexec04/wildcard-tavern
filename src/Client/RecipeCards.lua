--[[
	Client/RecipeCards.lua
	One clear card per held Recipe, for My Recipes (the Counter tab) and the pack screen's Recipes tray. Words, states and rects come from
	Engine/RecipeTray (view, cardLayout; tested): icon, name, kind and tier, the plain effect at 14 px, then Use and Sell buttons 44 px
	tall. A button that cannot be pressed says why on itself ("Finish the pack first", "Pick 2 cards first"). Above the cards: the title with
	the box count ("Recipes 2/2"), one line saying what Recipes are, and the last Recipe used. Nothing tweens, so Calm mode and Reduce motion
	need nothing special.

	RecipeCards.build(parent, view, opts) -> container
	  parent  a GuiObject (a list tab or a panel body); the container fills its width and grows down (AutomaticSize Y)
	  view    Engine/RecipeTray.view(state, ctx)
	  opts    { Rules = Engine/RecipeTray, width = list width in px, z = ZIndex, order = LayoutOrder, onUse(card), onSell(card), playClick() }
]]

local RecipeCards = {}

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local function label(parent, name, r, text, size, color, z, bold)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(r.x, r.y)
	l.Size = UDim2.fromOffset(r.w, r.h)
	l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
	l.TextSize = size
	l.TextColor3 = color
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.Text = text
	l.ZIndex = z
	l.Parent = parent
	return l
end

local function button(parent, name, r, state, fill, textColor, waitFill, waitText, z, onClick)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = UDim2.fromOffset(r.x, r.y)
	b.Size = UDim2.fromOffset(r.w, r.h) -- 44 px tall
	b.BackgroundColor3 = state.enabled and fill or waitFill
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = state.enabled and textColor or waitText
	b.TextStrokeTransparency = 1
	b.TextWrapped = true
	b.AutoButtonColor = state.enabled
	b.Text = state.text
	b.ZIndex = z
	b:SetAttribute("Enabled", state.enabled)
	if state.reason then b:SetAttribute("Reason", state.reason) end
	b.Parent = parent
	corner(b, 8)
	if state.enabled then
		b.MouseButton1Click:Connect(onClick)
	end
	return b
end

function RecipeCards.build(parent, view, opts)
	local Rules = opts.Rules
	local LOOK = Rules.LOOK
	local z = opts.z or 10
	local width = math.max(opts.width or 400, 188)

	local box = Instance.new("Frame")
	box.Name = "RecipeCards"
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.LayoutOrder = opts.order or 1
	box.ZIndex = z
	box.Parent = parent
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 8)
	list.Parent = box

	-- the header plate: title with the box count, what Recipes are, the last Recipe used
	local head = Instance.new("Frame")
	head.Name = "Header"
	head.LayoutOrder = 0
	head.BackgroundColor3 = rgb(LOOK.panel)
	head.BorderSizePixel = 0
	head.ZIndex = z
	head.Parent = box
	corner(head, 8)
	local innerW = math.min(width, Rules.CARD_MAX_W) - 16
	local function lines(text) return math.max(1, math.ceil(#text * Rules.CHAR_W / math.max(innerW, 60))) end
	local explainH = lines(view.explain) * Rules.LINE_H
	local lastH = lines(view.last) * Rules.LINE_H
	label(head, "Title", { x = 8, y = 6, w = innerW, h = 24 }, view.title, 18, rgb(LOOK.panelText), z + 1, true)
	label(head, "Explain", { x = 8, y = 32, w = innerW, h = explainH }, view.explain, 14, rgb(LOOK.panelText), z + 1, false)
	label(head, "Last", { x = 8, y = 36 + explainH, w = innerW, h = lastH }, view.last, 14, rgb(LOOK.cardDim), z + 1, false)
	head.Size = UDim2.fromOffset(innerW + 16, 36 + explainH + lastH + 8)

	if view.empty then
		local e = label(box, "Empty", { x = 0, y = 0, w = innerW + 16, h = 40 }, view.empty, 14, rgb(LOOK.panelText), z + 1, false)
		e.LayoutOrder = 1
		e.Size = UDim2.fromOffset(innerW + 16, 40)
		return box
	end

	for i, card in ipairs(view.cards) do
		local L = Rules.cardLayout(width, card.effect)
		local frame = Instance.new("Frame")
		frame.Name = "Recipe_" .. card.id
		frame.LayoutOrder = i
		frame.BackgroundColor3 = rgb(LOOK.card)
		frame.BorderSizePixel = 0
		frame.Size = UDim2.fromOffset(L.w, L.h)
		frame.ZIndex = z
		frame.Active = true -- sinks clicks on the card itself
		frame.Parent = box
		corner(frame, 8)
		local icon = label(frame, "Icon", L.icon, card.icon, 30, rgb(LOOK.cardText), z + 1, true)
		icon.TextXAlignment = Enum.TextXAlignment.Center
		icon.TextYAlignment = Enum.TextYAlignment.Center
		label(frame, "Name", L.name, card.name, 16, rgb(LOOK.cardText), z + 1, true).TextTruncate = Enum.TextTruncate.AtEnd
		label(frame, "Kind", L.kind, card.kindWord .. ", " .. card.tier, 14, rgb(LOOK.cardDim), z + 1, false)
		label(frame, "Effect", L.effect, card.effect, 14, rgb(LOOK.cardText), z + 1, false)
		button(frame, "Use", L.use, card.use, rgb(LOOK.useFill), rgb(LOOK.useText), rgb(LOOK.waitFill), rgb(LOOK.waitText), z + 2, function()
			if opts.playClick then opts.playClick() end
			if opts.onUse then opts.onUse(card) end
		end)
		button(frame, "Sell", L.sell, card.sellBtn, rgb(LOOK.sellFill), rgb(LOOK.sellText), rgb(LOOK.waitFill), rgb(LOOK.waitText), z + 2, function()
			if opts.playClick then opts.playClick() end
			if opts.onSell then opts.onSell(card) end
		end)
	end
	return box
end

return RecipeCards
