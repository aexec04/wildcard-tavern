--[[
	Client/Gameplay2Tray.lua
	The Recipe Shelf (Gameplay v2 consumables). Up to two held Recipes sit on a small painted wooden shelf at the top left, under Mute and
	Calm, as real vertical parchment recipe cards (wax seal, painted icon, a name plate). A free slot is a faint dashed card outline.
	Tap a card to select it: it lifts 8 px, glows gold and a tooltip card (name, what it does, cost or the reason Use waits) opens under
	the shelf. Use (green) and Sell +N (gold, coin) are two painted plates under the shelf. Using a Recipe plays a short flourish
	(Client/RecipeFlourish: card to the table centre, seal breaks, fade; none in Calm mode or Reduce motion).
	On a window too short for the shelf, a small Recipes button (rects.trayCollapsed) opens the same cards in a modal on ModalStage.
	Rules and numbers: Engine/Gameplay2Tray. Rects: Engine/Gameplay2Layout. Remotes: UseRecipe and SellRecipe (the server checks the phase
	and the cards again). This file draws with Instances only and creates no animation of its own.

	install(layer, deps{ selectedIndices }, z) -> { update(rects, state) }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("Gameplay2Tray"))
local Style = require(Engine:WaitForChild("TavernStyle"))
local Kit = require(script.Parent.TavernKit)
local LabelTop = require(script.Parent.ButtonLabelTop)
local Layout = require(Engine:WaitForChild("Gameplay2Layout"))

local okArt, ART = pcall(function() return require(Engine:WaitForChild("RecipeArt")) end)
if not okArt or type(ART) ~= "table" then ART = {} end
-- painted card face, wax seals and shelf board (RecipeShelfArt); a missing id keeps the plain frame versions below
local okShelf, SHELF = pcall(function() return require(Engine:WaitForChild("RecipeShelfArt")) end)
if not okShelf or type(SHELF) ~= "table" then SHELF = {} end

local M = {}

local TIER_RGB = { Common = { 176, 120, 66 }, Uncommon = { 96, 168, 96 }, Rare = { 96, 150, 220 } } -- the card's rim colour; the tier is also a word on the tooltip
local SERIF = Enum.Font[Style.FONTS.title] or Enum.Font.GothamBold
local TS = Rules.TEXT
local LIFT = 8 -- px, a selected card rises this far
local NAME_H = 34 -- the name plate at the foot of a card: two lines of 15 px

local function rgb(c) return Color3.fromRGB(c[1], c[2], c[3]) end
local function place(g, r) g.Position = UDim2.fromOffset(r.x, r.y); g.Size = UDim2.fromOffset(r.w, r.h) end

local function frame(parent, name, fill, z)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = fill
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = parent
	return f
end
local function round(g, px)
	local c = g:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = g
	return c
end
local function stroke(g, color, thick, alpha)
	local s = g:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color, s.Thickness, s.Transparency = color, thick, alpha or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = g
	return s
end

-- Every word is drawn by the plate's OWN label (ButtonLabelTop.own); the button's own text stays blank and clear. One size (Rules.TEXT),
-- serif, colour from Rules.LOOK. o.box = { x, y, w, h } (offsets) places the label, o.align, o.left pad, o.dim transparency.
local function setLabel(b, text, color, o)
	o = o or {}
	local label = LabelTop.own(b, text, TS, b.ZIndex + LabelTop.LIFT, color)
	b.Text = ""
	b.TextTransparency, b.TextStrokeTransparency = 1, 1
	label.Font = SERIF
	label.TextSize = TS
	label.TextScaled = false
	label.TextWrapped = true
	label.TextTruncate = Enum.TextTruncate.None
	label.TextXAlignment = o.align or Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color
	label.TextStrokeTransparency = o.stroke and 0.35 or 1
	label.TextStrokeColor3 = Color3.fromRGB(24, 14, 8)
	label.TextTransparency = o.dim or 0
	local bx = o.box
	if bx then
		label.Position = UDim2.new(0, bx[1], 0, bx[2])
		label.Size = UDim2.new(1, bx[3], 0, bx[4])
		if bx[5] then label.Position = UDim2.new(0, bx[1], 1, bx[2]) end
	else
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromScale(0, 0)
	end
	local pad = label:FindFirstChildOfClass("UIPadding")
	if not pad then pad = Instance.new("UIPadding"); pad.Parent = label end
	pad.PaddingLeft = UDim.new(0, o.left or 4)
	pad.PaddingRight = UDim.new(0, 4)
	label.Visible = true
	return label
end

local function textLabel(parent, name, z, color)
	local t = parent:FindFirstChild(name)
	if t then return t end
	t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Active = false
	t.Font = SERIF
	t.TextSize = TS
	t.TextColor3 = color
	t.TextWrapped = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.ZIndex = z
	t.Parent = parent
	return t
end

-- a faint dashed card outline for a free slot, made of small frames (a stroke cannot dash)
local function dashes(b, w, h)
	local key = w .. "x" .. h
	if b:GetAttribute("DashKey") == key then return end
	b:SetAttribute("DashKey", key)
	for _, c in ipairs(b:GetChildren()) do if c.Name == "Dash" then c:Destroy() end end
	local function dash(x, y, dw, dh)
		local d = frame(b, "Dash", Color3.fromRGB(214, 184, 120), b.ZIndex + 1)
		d.BackgroundTransparency = 0.45
		d.Position, d.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(dw, dh)
	end
	local step, len = 11, 6
	for x = 6, w - 6 - len, step do dash(x, 0, len, 2); dash(x, h - 2, len, 2) end
	for y = 6, h - 6 - len, step do dash(0, y, 2, len); dash(w - 2, y, 2, len) end
end

-- one recipe card face on `b` (a TextButton): parchment, tier rim, wax seal, painted icon, name plate. Compact (a short card) puts the icon left.
local function paintCard(b, slot, armed, z)
	local nameH = Rules.lines(Rules.slotName(slot), (b:GetAttribute("RectW") or 100) - 20) > 2 and 50 or NAME_H -- a narrow card lets the name take a third line
	local L = Rules.LOOK
	local rectH, rectW = b:GetAttribute("RectH") or 100, b:GetAttribute("RectW") or 80
	local compact = rectH < 90
	b.Active = true
	b.BackgroundTransparency = 0
	b.BackgroundColor3 = rgb(armed and L.armedFill or L.slotFill)
	local rim = b:FindFirstChildOfClass("UIStroke") or stroke(b, rgb(L.gold), 2)
	local c = TIER_RGB[slot.tier]
	rim.Transparency = 0
	rim.Color = armed and rgb(L.gold) or (c and Color3.fromRGB(c[1], c[2], c[3]) or rgb(L.gold))
	rim.Thickness = armed and 4 or 2
	b:SetAttribute("Tier", slot.tier)
	for _, d in ipairs(b:GetChildren()) do if d.Name == "Dash" then d:Destroy() end end
	b:SetAttribute("DashKey", nil)
	-- the inset parchment panel the painted icon sits in
	local inset = b:FindFirstChild("Inset") or frame(b, "Inset", Color3.fromRGB(226, 205, 158), z + 1)
	inset.ZIndex = z + 1
	round(inset, 6)
	local plate = b:FindFirstChild("NamePlate") or frame(b, "NamePlate", Color3.fromRGB(214, 188, 136), z + 1)
	plate.ZIndex = z + 1
	round(plate, 6)
	stroke(plate, Color3.fromRGB(176, 140, 80), 1)
	local art = b:FindFirstChild("TrayArt")
	if not art then
		art = Instance.new("ImageLabel")
		art.Name = "TrayArt"
		art.BackgroundTransparency = 1
		art.ScaleType = Enum.ScaleType.Fit
		art.Active = false
		art.Parent = b
	end
	art.ZIndex = z + 2
	local ic = textLabel(b, "TrayIcon", z + 2, Color3.new(1, 1, 1))
	ic.TextXAlignment = Enum.TextXAlignment.Center
	ic.Font = Enum.Font.GothamBold
	ic.TextSize = Rules.ICON_SIZE
	local imgId = ART[slot.id]
	art.Image = imgId or ""
	art.Visible = imgId ~= nil
	ic.Text = slot.icon or ""
	ic.Visible = imgId == nil and (slot.icon or "") ~= ""
	local seal = b:FindFirstChild("Seal") or frame(b, "Seal", rgb(L.sealFill), z + 4)
	seal.ZIndex = z + 4
	round(seal, 10)
	stroke(seal, Color3.fromRGB(96, 18, 18), 1)
	local shine = seal:FindFirstChild("Shine") or frame(seal, "Shine", Color3.fromRGB(214, 96, 84), z + 5)
	shine.ZIndex = z + 5
	round(shine, 3)
	shine.Position, shine.Size = UDim2.fromOffset(4, 4), UDim2.fromOffset(6, 6)
	-- painted pieces (full-size cards only): the parchment face replaces the fill, inset and name plate frames; the wax seal image replaces the seal frame
	local face = b:FindFirstChild("CardFace")
	local facePainted = SHELF.recipe_card_face ~= nil and not compact
	if facePainted and not face then
		face = Instance.new("ImageLabel")
		face.Name = "CardFace"
		face.BackgroundTransparency = 1
		face.ScaleType = Enum.ScaleType.Stretch
		face.Active = false
		face.Size = UDim2.fromScale(1, 1)
		face.Parent = b
	end
	if face then
		face.Image = SHELF.recipe_card_face or ""
		face.ZIndex = z
		face.Visible = facePainted
	end
	if facePainted then
		b.BackgroundTransparency = 1
		rim.Transparency = armed and 0 or 1 -- the painted rim is gold; only the armed card keeps the thick stroke
		inset.BackgroundTransparency, plate.BackgroundTransparency = 1, 0.55
		for _, o in ipairs(plate:GetChildren()) do if o:IsA("UIStroke") then o.Enabled = false end end
	else
		inset.BackgroundTransparency, plate.BackgroundTransparency = 0, 0
		for _, o in ipairs(plate:GetChildren()) do if o:IsA("UIStroke") then o.Enabled = true end end
	end
	local sealArt = seal:FindFirstChild("SealArt")
	local sealPainted = SHELF.recipe_seal ~= nil
	if sealPainted and not sealArt then
		sealArt = Instance.new("ImageLabel")
		sealArt.Name = "SealArt"
		sealArt.BackgroundTransparency = 1
		sealArt.ScaleType = Enum.ScaleType.Fit
		sealArt.Active = false
		sealArt.Size = UDim2.fromScale(1, 1)
		sealArt.Parent = seal
	end
	if sealArt then
		sealArt.Image = SHELF.recipe_seal or ""
		sealArt.ZIndex = z + 5
		sealArt.Visible = sealPainted
	end
	seal.BackgroundTransparency = sealPainted and 1 or 0
	for _, o in ipairs(seal:GetChildren()) do
		if o:IsA("UIStroke") then o.Enabled = not sealPainted end
	end
	shine.Visible = not sealPainted
	if compact then
		inset.Visible, seal.Visible = false, false
		plate.Visible = false
		local s = math.min(rectH - 10, 34)
		art.Position, art.Size = UDim2.fromOffset(6, math.floor((rectH - s) / 2)), UDim2.fromOffset(s, s)
		ic.Position, ic.Size = art.Position, art.Size
		setLabel(b, Rules.slotName(slot), rgb(armed and L.armedText or L.slotText), { align = Enum.TextXAlignment.Left, left = s + 12 })
	else
		inset.Visible, seal.Visible, plate.Visible = true, true, true
		local insetH = rectH - nameH - 18
		inset.Position, inset.Size = UDim2.fromOffset(6, 10), UDim2.new(1, -12, 0, insetH)
		local side = math.max(24, math.min(rectW - 24, insetH - 8))
		art.Position = UDim2.new(0.5, -math.floor(side / 2), 0, 10 + math.floor((insetH - side) / 2))
		art.Size = UDim2.fromOffset(side, side)
		ic.Position, ic.Size = art.Position, art.Size
		ic.TextSize = math.floor(side * 0.7)
		seal.Position, seal.Size = UDim2.new(0.5, -10, 0, -4), UDim2.fromOffset(20, 20)
		plate.Position, plate.Size = UDim2.new(0, 4, 1, -(nameH + 4)), UDim2.new(1, -8, 0, nameH)
		setLabel(b, Rules.slotName(slot), rgb(armed and L.armedText or L.slotText), { box = { 4, -(nameH + 4), -8, nameH, true } })
	end
end

local function paintEmpty(b)
	b.Active = false
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.Text = ""
	for _, n in ipairs({ "Inset", "NamePlate", "TrayArt", "TrayIcon", "Seal", "CardFace" }) do
		local c = b:FindFirstChild(n)
		if c then c.Visible = false end
	end
	local lbl = b:FindFirstChild("KitLabel")
	if lbl then lbl.Visible = false end
	local rim = b:FindFirstChildOfClass("UIStroke")
	if rim then rim.Transparency = 1 end
	b:SetAttribute("Tier", "")
	dashes(b, b:GetAttribute("RectW") or 80, b:GetAttribute("RectH") or 100)
end

-- the Use / Sell / tooltip plates and the two cards, built once per view (the shelf and the compact modal each own one)
local function makeView(parent, z, prefix, cb)
	local v = { prefix = prefix }
	-- a painted plate: our own fill, gold rim and a rim glow on hover (no skin plate to paint over)
	local function plateButton(name)
		local b = Instance.new("TextButton")
		b.Name = prefix .. name
		b.AutoButtonColor = false
		b.Text = ""
		b.BorderSizePixel = 0
		b.ZIndex = z
		b.Visible = false
		round(b, 8)
		stroke(b, rgb(Rules.LOOK.gold), 2)
		b.Parent = parent
		pcall(function()
			b.MouseEnter:Connect(function() local s = b:FindFirstChildOfClass("UIStroke"); if s then s.Thickness = 3; s.Color = Color3.fromRGB(255, 226, 150) end end)
			b.MouseLeave:Connect(function() local s = b:FindFirstChildOfClass("UIStroke"); if s then s.Thickness = 2; s.Color = b:GetAttribute("Rim") and Color3.fromRGB(150, 122, 74) or rgb(Rules.LOOK.gold) end end)
		end)
		return b
	end
	v.glow = frame(parent, prefix .. "Glow", rgb(Rules.LOOK.gold), math.max(1, z - 1))
	v.glow.BackgroundTransparency = 0.55
	v.glow.Visible = false
	round(v.glow, 12)
	v.slots = {}
	for i = 1, Rules.SLOTS do
		local b = Instance.new("TextButton")
		b.Name = prefix .. "Slot" .. i
		b.AutoButtonColor = false
		b.Text = ""
		b.BorderSizePixel = 0
		b.ZIndex = z
		b.Visible = false
		round(b, 8)
		stroke(b, rgb(Rules.LOOK.gold), 2)
		b.Parent = parent
		b.MouseButton1Click:Connect(function() cb.slot(i) end)
		pcall(function()
			b.MouseEnter:Connect(function() local s = b:FindFirstChildOfClass("UIStroke"); if s and b.Active and b:GetAttribute("Hover") ~= true then b:SetAttribute("Hover", true); s.Thickness = s.Thickness + 1 end end)
			b.MouseLeave:Connect(function() local s = b:FindFirstChildOfClass("UIStroke"); if s and b:GetAttribute("Hover") == true then b:SetAttribute("Hover", false); s.Thickness = math.max(2, s.Thickness - 1) end end)
		end)
		v.slots[i] = b
	end
	v.use, v.sell, v.tip = plateButton("Use"), plateButton("Sell"), plateButton("Prompt")
	v.use.MouseButton1Click:Connect(cb.use)
	v.sell.MouseButton1Click:Connect(cb.sell)
	v.tip.MouseButton1Click:Connect(cb.tip)
	-- the gold coin on the Sell plate
	local coin = frame(v.sell, "SellCoin", Color3.fromRGB(240, 196, 70), z + 4)
	coin.Size = UDim2.fromOffset(20, 20)
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0, 8, 0.5, 0)
	round(coin, 10)
	stroke(coin, Color3.fromRGB(150, 100, 20), 2)
	local coinMark = frame(coin, "Mark", Color3.fromRGB(190, 134, 30), z + 5)
	coinMark.AnchorPoint = Vector2.new(0.5, 0.5)
	coinMark.Position, coinMark.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(8, 8)
	round(coinMark, 4)
	v.coin = coin
	function v.hide()
		for _, g in ipairs({ v.slots[1], v.slots[2], v.use, v.sell, v.tip, v.glow }) do g.Visible = false end
	end
	-- r: rects (traySlot1, traySlot2, trayUse, traySell, trayPrompt?); held; armedIdx; f = flow of the armed slot; n picked
	function v.draw(r, held, armedIdx, f, suit)
		local L = Rules.LOOK
		local armedSlot = armedIdx and held.slots[armedIdx]
		v.glow.Visible = false
		for i = 1, Rules.SLOTS do
			local b, slot, rect = v.slots[i], held.slots[i], r["traySlot" .. i]
			b:SetAttribute("RectW", rect.w); b:SetAttribute("RectH", rect.h)
			local lifted = armedIdx == i and rect.h >= 90
			place(b, { x = rect.x, y = rect.y - (lifted and LIFT or 0), w = rect.w, h = rect.h })
			b.Visible = true
			b.ZIndex = z
			if slot.empty then
				paintEmpty(b)
			else
				paintCard(b, slot, armedIdx == i, z)
				if armedIdx == i then
					v.glow.Visible = true
					v.glow.ZIndex = math.max(1, z - 1)
					place(v.glow, { x = rect.x - 5, y = rect.y - (lifted and LIFT or 0) - 5, w = rect.w + 10, h = rect.h + 10 })
				end
			end
		end
		-- Use: green when it can run, grey when nothing is selected, wood when it still needs cards
		place(v.use, r.trayUse); place(v.sell, r.traySell)
		v.use.ZIndex, v.sell.ZIndex = z, z
		v.use.Visible, v.sell.Visible = true, true
		local usable = armedSlot ~= nil and f.canUse
		v.use:SetAttribute("Rim", not usable)
		v.sell:SetAttribute("Rim", armedSlot == nil)
		local text
		if usable then text = f.useText
		elseif armedSlot and not r.trayPrompt then text = f.reason or f.useText
		else text = "Use" end
		if usable then v.use.BackgroundColor3 = rgb(L.useReadyFill)
		elseif armedSlot then v.use.BackgroundColor3 = rgb(L.useWaitFill)
		else v.use.BackgroundColor3 = Color3.fromRGB(92, 78, 62) end
		local dimUse = (not usable) and 0.35 or 0
		setLabel(v.use, text, usable and rgb(L.useReadyText) or (armedSlot and rgb(L.useWaitText) or Color3.fromRGB(236, 228, 212)), { dim = dimUse, stroke = usable })
		v.sell.BackgroundColor3 = armedSlot and rgb(L.sellFill) or Color3.fromRGB(92, 78, 62)
		v.coin.Visible = armedSlot ~= nil
		setLabel(v.sell, armedSlot and Rules.sellText(armedSlot) or "Sell", armedSlot and rgb(L.sellText) or Color3.fromRGB(236, 228, 212), { left = armedSlot and 30 or 4, dim = armedSlot and 0 or 0.2 })
		-- the tooltip card: name, one plain sentence, then the cost line (or why Use waits)
		if r.trayPrompt and armedSlot then
			local t = v.tip
			place(t, r.trayPrompt)
			t.ZIndex = z
			t.Visible = true
			t.BackgroundColor3 = rgb(L.promptFill)
			local rim = t:FindFirstChildOfClass("UIStroke")
			if rim then rim.Color = rgb(L.gold); rim.Thickness = 2; rim.Transparency = 0 end
			local line = Rules.tipText(Rules.promptLine(f, armedSlot))
			local body = setLabel(t, line ~= "" and line or armedSlot.name, rgb(L.promptText), { box = { 6, 22, -12, r.trayPrompt.h - 46 }, align = Enum.TextXAlignment.Left })
			body.LineHeight = 0.92 -- three 15 px lines fit the body of the tooltip card
			local nm = textLabel(t, "TipName", z + LabelTop.LIFT, Color3.fromRGB(110, 58, 18))
			nm.Position, nm.Size = UDim2.fromOffset(10, 4), UDim2.new(1, -20, 0, 20)
			nm.Text = armedSlot.name .. "  (" .. (armedSlot.tier or "") .. ")"
			nm.TextColor3 = Color3.fromRGB(110, 58, 18)
			local cost = textLabel(t, "TipCost", z + LabelTop.LIFT, Color3.fromRGB(52, 32, 18))
			cost.Position, cost.Size = UDim2.new(0, 10, 1, -24), UDim2.new(1, -20, 0, 20)
			if armedSlot.needsSuit and f.phase == "ready" then
				cost.Text, cost.TextColor3 = f.prompt, Color3.fromRGB(52, 32, 18)
			elseif not f.canUse and f.reason then
				cost.Text, cost.TextColor3 = f.reason, Color3.fromRGB(140, 36, 28)
			else
				cost.Text, cost.TextColor3 = Rules.costLine(armedSlot), Color3.fromRGB(52, 32, 18)
			end
		else
			v.tip.Visible = false
		end
	end
	return v
end

function M.install(layer, deps, z)
	local self = { armed = nil, suit = Rules.SUITS[1], last = nil }
	local function cue(name) pcall(function() require(script.Parent.Cue).play(name) end) end

	-- the wood shelf: a dark panel with gold trim, its heading, and the lighter shelf board the cards stand on
	local panel = Instance.new("Frame")
	panel.Name = "TrayPanel"
	panel.BackgroundColor3 = Color3.fromRGB(58, 40, 26)
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.Active = false
	panel.Visible = false
	panel.ZIndex = math.max(1, z - 3)
	round(panel, 10)
	stroke(panel, Color3.fromRGB(222, 182, 104), 2)
	panel.Parent = layer
	local board = frame(layer, "TrayShelfBoard", Color3.fromRGB(122, 84, 48), math.max(1, z - 2))
	board.Visible = false
	round(board, 3)
	local boardStroke = stroke(board, Color3.fromRGB(222, 182, 104), 1)
	if SHELF.recipe_shelf_board then
		-- painted board: a tiled image child (it survives the board being resized), the plain frame fill and stroke stay as the fallback
		local img = Instance.new("ImageLabel")
		img.Name = "BoardArt"
		img.BackgroundTransparency = 1
		img.Active = false
		img.Size = UDim2.fromScale(1, 1)
		img.Image = SHELF.recipe_shelf_board
		img.ScaleType = Enum.ScaleType.Stretch
		img.ZIndex = board.ZIndex
		img.Parent = board
		board.BackgroundTransparency = 1
		if boardStroke then boardStroke.Enabled = false end
	end
	local heading = Instance.new("TextLabel")
	heading.Name = "TrayHeading"
	heading.BackgroundTransparency = 1
	heading.Font = SERIF
	heading.TextSize = TS
	heading.TextColor3 = Color3.fromRGB(250, 235, 200)
	heading.TextTransparency, heading.TextStrokeTransparency = 0, 1
	heading.Text = Rules.SHELF_TITLE
	heading.TextXAlignment = Enum.TextXAlignment.Center
	heading.Active = false
	heading.Visible = false
	heading.ZIndex = z
	heading.Parent = layer

	local function selection()
		local idx = deps.selectedIndices and deps.selectedIndices() or {}
		return idx, #idx
	end
	local function remote(name)
		local f = ReplicatedStorage:FindFirstChild("Remotes")
		return f and f:FindFirstChild(name)
	end
	local function slotAt(i)
		local held = Rules.held(self.last)
		return held.slots[i], held
	end
	local function refresh() if self.refresh then self.refresh() end end

	local cb = {}
	function cb.slot(i)
		local slot = slotAt(i)
		if not slot or slot.empty then return end
		cue("button_click")
		if self.armed == i then
			if slot.needsSuit then self.suit = Rules.nextSuit(self.suit) else self.armed = nil end
		else
			self.armed = i
		end
		refresh()
	end
	function cb.tip()
		local slot = self.armed and slotAt(self.armed)
		if slot and slot.needsSuit then
			cue("button_click")
			self.suit = Rules.nextSuit(self.suit)
			refresh()
		end
	end
	function cb.use()
		local slot = self.armed and slotAt(self.armed)
		if not slot or slot.empty then return end
		local idx, n = selection()
		local f = Rules.flow(slot, n, self.suit, true)
		if not f.canUse then cue("shop_cant"); return end
		local cat, id, indices, suit = Rules.useArgs(slot, idx, self.suit)
		local rem = remote("UseRecipe")
		if rem then rem:FireServer(cat, id, indices, suit) end
		cue("shop_buy")
		local view = (self.modal and self.modal.Visible and self.modalView) or self.shelf
		local cardBtn = view and view.slots[self.armed]
		local stageRect = self.rects and self.rects.stage
		pcall(function() require(script.Parent.RecipeFlourish).play(layer, cardBtn, stageRect) end)
		self.armed = nil
		refresh()
	end
	function cb.sell()
		local slot = self.armed and slotAt(self.armed)
		if not slot or slot.empty then return end
		local rem = remote("SellRecipe")
		if rem then rem:FireServer(slot.category, slot.id) end
		cue("shop_buy")
		self.armed = nil
		refresh()
	end

	local shelf = makeView(layer, z, "Tray", cb)
	self.shelf = shelf

	-- compact: a small Recipes button and the same cards in a modal on ModalStage
	local collapsed = Kit.secondaryButton(layer, Rules.COMPACT_TEXT)
	collapsed.Name = "TrayCollapsed"
	collapsed.ZIndex = z
	collapsed.Visible = false
	local modalView
	local function ensureModal()
		if self.modal then return end
		local back = Instance.new("TextButton")
		back.Name = "RecipeModalBackdrop"
		back.AutoButtonColor = false
		back.Text = ""
		back.BackgroundColor3 = Color3.fromRGB(14, 9, 6)
		back.BackgroundTransparency = 0.25
		back.BorderSizePixel = 0
		back.Size = UDim2.fromScale(1, 1)
		back.ZIndex = z + 40
		back.Visible = false
		back.Parent = layer
		pcall(function() require(script.Parent.ModalStage).mount(back, "detail") end)
		local win = Instance.new("Frame")
		win.Name = "RecipeModalPlate"
		win.BackgroundColor3 = Color3.fromRGB(58, 40, 26)
		win.BorderSizePixel = 0
		win.ZIndex = z + 41
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromScale(0.5, 0.5)
		round(win, 12)
		stroke(win, Color3.fromRGB(222, 182, 104), 2)
		win.Parent = back
		local close = Kit.secondaryButton(win, "Close")
		close.Name = "RecipeModalClose"
		close.ZIndex = z + 43
		close.MouseButton1Click:Connect(function() back.Visible = false; refresh() end)
		pcall(function()
			require(script.Parent.PopupDismiss).attach(back, { panel = win, policy = "dismiss", button = true, close = function() back.Visible = false; refresh() end })
		end)
		local head = Instance.new("TextLabel")
		head.Name = "RecipeModalHeading"
		head.BackgroundTransparency = 1
		head.Font = SERIF
		head.TextSize = TS + 3
		head.TextColor3 = Color3.fromRGB(250, 235, 200)
		head.Text = Rules.SHELF_TITLE
		head.TextXAlignment = Enum.TextXAlignment.Left
		head.ZIndex = z + 42
		head.Parent = win
		self.modal, self.modalWin, self.modalClose, self.modalHead = back, win, close, head
		modalView = makeView(win, z + 42, "Modal", cb)
		self.modalView = modalView
	end
	collapsed.MouseButton1Click:Connect(function()
		cue("button_click")
		ensureModal()
		self.modal.Visible = true
		refresh()
	end)

	local function drawModal(held, f)
		local vp = layer.AbsoluteSize
		local vw, vh = (vp.X > 0 and vp.X or 844), (vp.Y > 0 and vp.Y or 390)
		local cw, chh = 110, 140
		local pw = math.min(vw - 16, 2 * cw + 3 * 14 + 40)
		local ph = math.min(vh - 8, 30 + chh + 8 + 44 + 8 + Layout.TIP_H + 40)
		self.modalWin.Size = UDim2.fromOffset(pw, ph)
		local ox = math.floor((pw - (2 * cw + 14)) / 2)
		local y = 34
		local rr = {
			traySlot1 = { x = ox, y = y + 10, w = cw, h = chh },
			traySlot2 = { x = ox + cw + 14, y = y + 10, w = cw, h = chh },
			trayUse = { x = ox, y = y + 10 + chh + 10, w = cw, h = 44 },
			traySell = { x = ox + cw + 14, y = y + 10 + chh + 10, w = cw, h = 44 },
		}
		local tipY = rr.trayUse.y + 44 + 8
		if tipY + Layout.TIP_H <= ph - 4 then rr.trayPrompt = { x = ox, y = tipY, w = 2 * cw + 14, h = Layout.TIP_H } end
		self.modalHead.Position, self.modalHead.Size = UDim2.fromOffset(14, 6), UDim2.fromOffset(pw - 120, 24)
		self.modalClose.Position, self.modalClose.Size = UDim2.fromOffset(pw - 94, 4), UDim2.fromOffset(84, 30)
		setLabel(self.modalClose, "Close", Color3.fromRGB(255, 244, 220), { stroke = true })
		modalView.draw(rr, held, self.armed, f, self.suit)
	end

	local function hideAll()
		shelf.hide()
		for _, g in ipairs({ panel, board, heading, collapsed }) do g.Visible = false end
		if self.modal then self.modal.Visible = false end
	end

	function self.update(r, state)
		self.last = state
		self.rects = r
		self.refresh = function() self.update(self.rects, self.last) end
		local held = Rules.held(state)
		local any = false
		for _, s in ipairs(held.slots) do if not s.empty then any = true end end
		if not (r.traySlot1 or r.trayCollapsed) or not any or not state or state.phase ~= "playing" then
			self.armed = nil
			hideAll()
			return
		end
		local armedSlot = self.armed and held.slots[self.armed]
		if not armedSlot or armedSlot.empty then self.armed, armedSlot = nil, nil end
		local _, n = selection()
		local f = Rules.flow(armedSlot, n, self.suit, armedSlot ~= nil)
		if r.trayCollapsed and not r.traySlot1 then
			shelf.hide()
			for _, g in ipairs({ panel, board, heading }) do g.Visible = false end
			place(collapsed, r.trayCollapsed)
			collapsed.Visible = true
			collapsed.ZIndex = z
			setLabel(collapsed, Rules.COMPACT_TEXT, Color3.fromRGB(255, 244, 220), { stroke = true })
			if self.modal and self.modal.Visible then drawModal(held, f) else if modalView then modalView.hide() end end
			return
		end
		collapsed.Visible = false
		if self.modal then self.modal.Visible = false end
		shelf.draw(r, held, self.armed, f, self.suit)
		-- the wood panel, its heading and the shelf board under the cards
		local pr = Layout.trayPanel(r)
		if pr then place(panel, pr); panel.Visible = true else panel.Visible = false end
		if r.trayHeading then
			place(heading, r.trayHeading)
			heading.Visible = true
			heading.TextXAlignment = Enum.TextXAlignment.Center
		else
			heading.Visible = false
		end
		local sy = r.traySlot1.y + r.traySlot1.h
		if pr then place(board, { x = pr.x + 4, y = sy, w = pr.w - 8, h = Layout.SHELF_H }); board.Visible = true else board.Visible = false end
	end

	return self
end

return M
