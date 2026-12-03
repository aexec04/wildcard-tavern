--[[
	Client/ShopStage.lua
	Counter v2 stage director. Puts the existing Shop controls and card rows onto the painted counter scene
	(Client/ShopBackdrop) using the tested rects of Engine/ShopSceneLayout. Look only: it never changes a handler, price,
	remote or rule; it moves and restyles what Shop.lua already built.

	  * Shop tab: the Buy list stops being a scrolling list. Section headers hide, the Patron row and the smaller Pack row lie on
	    the oval card table (Engine/ShopSceneLayout `table`), every card at its own fixed angle (-5, +4, -3, +6 by slot; the slot
	    keeps it in its Tilt attribute), the Reroll button becomes the service bell with a name plate, the table count sits on
	    the counter front.
	  * Haggle becomes the ledger on the counter, the tabs become slim plates along the top, the Next boss chip sits
	    under them, Next Round is the sign at the bottom right.
	  * My Patrons / My Recipes keep their panels on a calm dark plate over the dimmed scene.
	  * When the backdrop art is missing (backdrop == nil) nothing here runs and the old Shop shows unchanged.

	ShopStage.new(deps) -> stage | nil
	  deps: shopFrame, buyList, contentArea, tabBar, plaque, nextRoundButton, backdrop (ShopBackdrop instance or nil),
	        cardRowHeight(kind, scale) -> number, setCardScale(s)
	stage.active, stage.scales(state) -> { patron, pack }, stage.arrange(parts), stage.setTab(key), stage.relayout(),
	  stage.keepOut() -> the controls a Counter tooltip must stay clear of
]]

local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local Layout = require(Engine:WaitForChild("ShopSceneLayout"))
local ClientSettings = require(script.Parent.ClientSettings)
local SoftGlow = require(script.Parent.SoftGlow)
local ShopPaint = require(script.Parent.ShopPaint)

local ShopStage = {}

local GOLD = Color3.fromRGB(222, 182, 104)
local INK = Color3.fromRGB(60, 40, 22)

local PLATE_TEXT_MIN = 14 -- the text floor: a label shrinks to fit but never below it

local function calm()
	return ClientSettings.get("reduceShake") == true
end

local function place(obj, r)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

-- hide the painted look of a polished button (stroke, gradient) so only a transparent hit area stays
local function quiet(button)
	button.BackgroundTransparency = 1
	button.TextTransparency = 1
	button.TextStrokeTransparency = 1
	for _, child in ipairs(button:GetChildren()) do
		if child:IsA("UIStroke") or child:IsA("UIGradient") then
			child.Enabled = false
		end
	end
end

-- The gold price tag hangs TAG_GAP under its prop and is TAG_H tall. It is only a label (Active = false), so a click on it goes
-- to whatever is under it: the control's hit area is therefore made TAG_H + TAG_GAP taller (and as wide as the tag), which is what
-- makes the pill itself clickable. (Before, only the small transparent rect over the painted prop was, and the pill did nothing.)
local TAG_H, TAG_GAP = 28, 12 -- the plate hangs 12 px under the prop so the painted bell stays fully visible
ShopStage.TAG_H, ShopStage.TAG_GAP = TAG_H, TAG_GAP
-- Reroll and Haggle are objects in the room, so their words are a Menu-style name plate (dark, brass edge, cream text at 12:1)
-- under the painted prop, not a gold pill. The plate and the soft warm glow behind the prop light up while the pointer is on it.
local PLATE = Color3.fromRGB(90, 60, 30) -- TavernKit secondary: brown fill, gold trim, cream text
local PLATE_HOVER = Color3.fromRGB(122, 84, 44)
local CREAM = Color3.fromRGB(250, 235, 200)
local BRASS = Color3.fromRGB(200, 165, 90)

local REROLL_ON_BELL = true -- Reroll is the painted service bell itself, with a compact name plate under it that is always visible

-- A phone or tablet has no pointer to hover with, so the bell would never show its name: there the plate stays up.
local function noPointer()
	local ok, touchOnly = pcall(function()
		local uis = game:GetService("UserInputService")
		return uis.TouchEnabled and not uis.MouseEnabled
	end)
	return ok and touchOnly == true
end
ShopStage.noPointer = noPointer

local function bindHover(button, tagLabel, glow, showOnHover)
	if button:GetAttribute("TagHover") then return end
	button:SetAttribute("TagHover", true)
	showOnHover = showOnHover and not noPointer()
	if showOnHover then tagLabel.Visible = false end
	local function on()
		if showOnHover then tagLabel.Visible = true end
		tagLabel.BackgroundColor3 = PLATE_HOVER
		ShopPaint.hover(tagLabel, true)
		if glow and not calm() then glow.root.Visible = true end
	end
	local function off()
		if showOnHover then tagLabel.Visible = false end
		tagLabel.BackgroundColor3 = PLATE
		ShopPaint.hover(tagLabel, false)
		if glow then glow.root.Visible = false end
	end
	button.MouseEnter:Connect(on)
	button.MouseLeave:Connect(off)
	pcall(function() -- a gamepad cursor on the bell shows its name too
		button.SelectionGained:Connect(on)
		button.SelectionLost:Connect(off)
	end)
end

-- The ONE name plate Reroll and Haggle share: a compact label sized by Layout.plateWidth, painted the same way. r = { x, y, w, h } in the
-- parent's own pixels (Layout.platePlace gives it).
local function tag(parent, name, text, r)
	local t = parent:FindFirstChild(name)
	if not t then
		t = Instance.new("TextLabel")
		t.Name = name
		t.AnchorPoint = Vector2.new(0, 0)
		t.BackgroundColor3 = PLATE
		t.BorderSizePixel = 0
		t.Font = Enum.Font.GothamBold
		t.TextSize = 16
		t.TextScaled = true -- a long line shrinks to the plate (14 px at the least); a short one stays at 16 px
		t.TextTruncate = Enum.TextTruncate.AtEnd
		local fit = Instance.new("UITextSizeConstraint")
		fit.MinTextSize, fit.MaxTextSize = PLATE_TEXT_MIN, 16 -- never under the 14 px floor; a line that still does not fit ends in an ellipsis
		fit.Parent = t
		local inner = Instance.new("UIPadding")
		inner.PaddingLeft, inner.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
		inner.Parent = t
		t.TextColor3 = CREAM
		t.TextTransparency = 0
		t.TextStrokeColor3 = Color3.fromRGB(46, 30, 14)
		t.TextStrokeTransparency = 0.7
		t.ZIndex = 8
		t.Active = false
		t.Parent = parent
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 7)
		c.Parent = t
		local s = Instance.new("UIStroke")
		s.Color = BRASS
		s.Thickness = 1.5
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = t
		-- the word is never blank: if another writer clears it (a sweep over the button's text), the control's own Label comes back
		t:GetPropertyChangedSignal("Text"):Connect(function()
			local want = parent:GetAttribute("Label")
			if t.Text == "" and type(want) == "string" and want ~= "" then t.Text = want end
		end)
	end
	t.Text = text
	t.AnchorPoint = Vector2.new(0, 0)
	t.Size = UDim2.fromOffset(r.w, r.h)
	t.Position = UDim2.fromOffset(r.x, r.y)
	ShopPaint.plate(t, "tag") -- painted wood frame under the word; the flat plate stays if the picture does not load
	return t
end

-- A control that is a painted prop AND its name plate (the bell with "Reroll 5", the ledger with "Haggle"). `host` carries the plate and sits
-- at hostRect (play area pixels); `button` is the control to click (the host itself for Haggle) and gets a hit area that covers prop and
-- plate, because the plate is only a label. Returns the plate. Same placing rule for both: Layout.platePlace.
local function propPlate(host, hostRect, button, name, text, prop, W, H, avoid)
	local p = Layout.platePlace(prop, text, W, H, avoid)
	local cover = Layout.union(prop, p)
	if button ~= host then
		button.Position = UDim2.fromOffset(cover.x - hostRect.x, cover.y - hostRect.y)
		button.Size = UDim2.fromOffset(cover.w, cover.h)
	end
	return tag(host, name, text, { x = p.x - hostRect.x, y = p.y - hostRect.y, w = p.w, h = p.h }), cover
end

-- The dealt cards' rects (offers then packs) of a layout: the Reroll and Haggle plates keep clear of them.
local function cardRects(r)
	local out = {}
	for _, list in ipairs({ r.offers or {}, r.packs or {} }) do
		for _, c in ipairs(list) do out[#out + 1] = c end
	end
	return out
end

function ShopStage.new(deps)
	local backdrop = deps.backdrop
	if not backdrop then
		return nil
	end
	local shopFrame, buyList = deps.shopFrame, deps.buyList
	local self = { active = true }
	local last = nil -- last parts handed to arrange

	-- The warm glow behind a prop (the Menu room's hover look), made once per prop and moved with the layout; hidden until the
	-- pointer is on the control, and never lit in calm mode.
	local glows = {}
	local function propGlow(key, r)
		local g = glows[key]
		if not g then
			g = SoftGlow.build(shopFrame, {
				name = "Glow_" .. key, color = Color3.fromRGB(255, 196, 110), position = UDim2.fromOffset(0, 0),
				size = UDim2.fromOffset(10, 10), peak = 0.4, zIndex = 6,
			})
			g.root.Visible = false
			glows[key] = g
		end
		g.root.Position = UDim2.fromOffset(r.x + r.w / 2, r.y + r.h / 2)
		g.root.Size = UDim2.fromOffset(r.w * 2, r.h * 2)
		return g
	end

	-- the older flat art behind the scene is not needed any more
	for _, name in ipairs({ "ShopBackgroundArt", "ShopScrim" }) do
		local old = shopFrame:FindFirstChild(name)
		if old then old.Visible = false end
	end
	if deps.plaque then deps.plaque.Visible = false end

	-- calm dark plate for the My Patrons / My Recipes tabs (z 5: under the tab lists at z 6, over the scene)
	local dim = Instance.new("Frame")
	dim.Name = "SceneDim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.fromRGB(10, 6, 4)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Active = false
	dim.Visible = false
	dim.ZIndex = 5
	dim.Parent = shopFrame
	local plate = Instance.new("Frame")
	plate.Name = "TabPlate"
	plate.Position = UDim2.new(0, 10, 0, 84)
	plate.Size = UDim2.new(1, -20, 1, -148)
	plate.BackgroundColor3 = Color3.fromRGB(34, 24, 16)
	plate.BackgroundTransparency = 0.1
	plate.BorderSizePixel = 0
	plate.Active = false
	plate.Visible = false
	plate.ZIndex = 5
	plate.Parent = shopFrame
	do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = plate
		local s = Instance.new("UIStroke")
		s.Color = GOLD
		s.Thickness = 1.5
		s.Transparency = 0.3
		s.Parent = plate
		-- the My Patrons / My Recipes plate wears the equipped or previewed Card Set's bar and edge (classic keeps its brown and gold)
		local function restyle()
			pcall(function()
				local E = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
				local skin = require(script.Parent.HudTheme).skin()
				local okV, view = pcall(function() return require(script.Parent.CosmeticSetsView) end)
				local previewId = okV and view and view.previewSetId and view.previewSetId() or nil
				local sid = require(E:WaitForChild("ThemeScenes")).effectiveSetId(skin and skin.id, previewId)
				local look = require(E:WaitForChild("CosmeticSets")).tabPlateStyleOf(sid)
				plate.BackgroundColor3 = look and Color3.fromRGB(look.fill[1], look.fill[2], look.fill[3]) or Color3.fromRGB(34, 24, 16)
				s.Color = look and Color3.fromRGB(look.edge[1], look.edge[2], look.edge[3]) or GOLD
			end)
		end
		restyle()
		pcall(function() require(script.Parent.HudTheme).onSkin(restyle) end)
		pcall(function() require(script.Parent.CosmeticSetsView).onPreview(restyle) end)
	end

	local tabKey = "buy"
	-- Left padding (inside the tab lists, which start at x 10) that keeps My Patrons / My Recipes clear of Marlo.
	function self.tabPadLeft()
		local W, H = shopFrame.AbsoluteSize.X, shopFrame.AbsoluteSize.Y
		if W < 1 or H < 1 then return 0 end
		local zone = Layout.tabZone(W, H, backdrop.marlo == nil, backdrop.roomId ~= nil)
		return math.max(zone.x - 10, 0)
	end
	-- Width of the free area right of Marlo (the My Patrons / My Recipes rows must fit inside it).
	function self.tabWidth()
		local W, H = shopFrame.AbsoluteSize.X, shopFrame.AbsoluteSize.Y
		if W < 1 or H < 1 then return 0 end
		return Layout.tabZone(W, H, backdrop.marlo == nil, backdrop.roomId ~= nil).w
	end
	-- The My Recipes tab layout (Engine/RecipesTabLayout, the same function its tests use) for the current Counter size.
	function self.recipesLayout(view, chipText)
		local W, H = shopFrame.AbsoluteSize.X, shopFrame.AbsoluteSize.Y
		if W < 1 or H < 1 then return nil end
		return require(Engine:WaitForChild("RecipesTabLayout")).compute(W, H, view, { chipText = chipText, noMarlo = backdrop.marlo == nil, room = backdrop.roomId ~= nil })
	end
	function self.setTab(key)
		tabKey = key
		local onBuy = key == "buy"
		dim.Visible = not onBuy
		plate.Visible = not onBuy
		-- the tab bar and Next Round stay where the scene put them; only the list area changes
	end

	local function size()
		local s = shopFrame.AbsoluteSize
		if s.X < 1 or s.Y < 1 then
			local cam = workspace.CurrentCamera
			local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
			return math.max(vp.X - 300, 320), math.max(vp.Y, 400)
		end
		return s.X, s.Y
	end

	local function counts(state)
		local offers = #(state and state.shopOffers or {}) + ((state and state.voucherOffer) and 1 or 0)
		local packs = #(state and state.packOffers or {})
		return { offers = math.max(offers, 1), packs = packs, noMarlo = backdrop.marlo == nil, room = backdrop.roomId ~= nil }
	end

	local lastCounts = { offers = 3, packs = 2, noMarlo = backdrop.marlo == nil, room = backdrop.roomId ~= nil }
	-- Card scales for the current counts (Shop.lua sets them before building each row).
	-- spots (optional): { offers, packs } = how many shelf spots each row will show. A bought card leaves a SOLD spot
	-- behind, so the count is not just what is still for sale (Client/Shop.lua spotsAfter).
	function self.scales(state, spots)
		lastCounts = counts(state)
		if spots then
			lastCounts.offers = math.max(spots.offers or lastCounts.offers, 1)
			lastCounts.packs = spots.packs or lastCounts.packs
		end
		local W, H = size()
		return Layout.cardScales(Layout.rects(W, H, lastCounts))
	end

	-- Controls that live directly on shopFrame (tabs, Next Round, Haggle, boss chip, speech bubble).
	local function placeControls(r)
		if deps.tabBar then
			place(deps.tabBar, r.tabs)
			ShopPaint.tabs(deps.tabBar) -- painted tabs on their own slots (the bar's list layout would lay out the frames too)
			-- phone: short labels at 15 px so three tabs fit the narrow bar right of the Roblox HUD (tabs are 8 px apart, 44 px tall)
			local keys = { "buy", "mypatrons", "myrecipes" }
			local list = {}
			for _, b in ipairs(deps.tabBar:GetChildren()) do if b:IsA("TextButton") then list[#list + 1] = b end end
			table.sort(list, function(x, y) return (x.LayoutOrder or 0) < (y.LayoutOrder or 0) end)
			for i, b in ipairs(list) do
				local text, size = Layout.tabLabel(keys[i] or "buy", r.phone)
				b.Text, b.TextSize = text, size
			end
		end
		if deps.nextRoundButton then
			deps.nextRoundButton.AnchorPoint = Vector2.new(0, 0)
			place(deps.nextRoundButton, r.leave)
			-- the painted stone arch is the way out: it glows while the pointer is on Next Round (not in calm mode)
			if r.arch then
				local g = propGlow("Arch", { x = r.arch.x + r.arch.w * 0.1, y = r.arch.y + r.arch.h * 0.35, w = r.arch.w * 0.8, h = r.arch.h * 0.6 })
				if not deps.nextRoundButton:GetAttribute("ArchHover") then
					deps.nextRoundButton:SetAttribute("ArchHover", true)
					deps.nextRoundButton.MouseEnter:Connect(function() if not calm() then g.root.Visible = true end end)
					deps.nextRoundButton.MouseLeave:Connect(function() g.root.Visible = false end)
				end
			end
		end
		local haggle = shopFrame:FindFirstChild("HaggleButton")
		if haggle and r.props.ledger then
			-- Haggle = the ledger AND its plate: one hit area covering both. ShopHaggle writes the state word ("Haggle" / "Haggled") into the
			-- attribute; a relayout must not reset it. The plate is the same compact one Reroll wears (propPlate).
			local l = r.props.ledger
			local W, H = size()
			haggle.AnchorPoint = Vector2.new(0, 0)
			quiet(haggle)
			haggle.Text = ""
			local label = haggle:GetAttribute("Label") or "Haggle"
			local cover = Layout.union(l, Layout.platePlace(l, label, W, H, cardRects(r)))
			place(haggle, cover)
			local haggleTag = propPlate(haggle, cover, haggle, "HaggleTag", label, l, W, H, cardRects(r))
			bindHover(haggle, haggleTag, propGlow("Haggle", l))
		end
		local chip = shopFrame:FindFirstChild("BossScoutChip", true)
		if chip and chip.Parent == shopFrame then
			chip.AnchorPoint = Vector2.new(0, 0)
			chip.Position = UDim2.fromOffset(r.nextBoss.x, r.nextBoss.y)
			chip.Size = UDim2.fromOffset(r.nextBoss.w, r.nextBoss.h)
			chip.TextSize = 18
			chip.TextScaled = true
			chip.TextTruncate = Enum.TextTruncate.AtEnd
			local pad = chip:FindFirstChild("BossPad") or Instance.new("UIPadding")
			pad.Name = "BossPad"
			pad.PaddingLeft = UDim.new(0, Layout.BOSS_PAD)
			pad.PaddingRight = UDim.new(0, Layout.BOSS_PAD)
			pad.Parent = chip
			local cap = chip:FindFirstChild("BossCap") or Instance.new("UITextSizeConstraint")
			cap.Name = "BossCap"
			cap.MinTextSize = 14
			cap.MaxTextSize = 18
			cap.Parent = chip
			chip.TextColor3 = Color3.fromRGB(246, 236, 210) -- cream on the dark gold strip, well over 4.5:1
			ShopPaint.plate(chip, "chip")
		end
		if deps.onLayout then deps.onLayout(r) end
	end

	function self.arrange(parts)
		last = parts
		local W, H = size()
		if parts.counts then lastCounts = parts.counts end
		lastCounts.room = backdrop.roomId ~= nil
		local r = Layout.rects(W, H, lastCounts)
		Layout.noteLive(W, H, r) -- the Haggle scroll avoids these live rects
		backdrop.relayout(lastCounts)

		-- the Buy list covers the whole play area and stops scrolling
		buyList.Position = UDim2.fromOffset(-10, -84)
		buyList.Size = UDim2.new(1, 20, 1, 148)
		buyList.ScrollingEnabled = false
		buyList.ScrollBarThickness = 0
		buyList.AutomaticCanvasSize = Enum.AutomaticSize.None
		buyList.CanvasSize = UDim2.new()
		buyList.ClipsDescendants = false
		local layout = buyList:FindFirstChildOfClass("UIListLayout")
		if layout then layout.Parent = nil end -- UIListLayout has no Enabled; unparent so children keep manual positions

		for _, child in ipairs(buyList:GetChildren()) do
			if child:IsA("GuiObject") and child ~= parts.patronRow and child ~= parts.packRow and child ~= parts.rerollRow and child ~= parts.tableLabel
				and child.Name ~= "OfferShadow" and child.Name ~= "EmptyScene" then
				child.Visible = false -- section headers
			end
		end

		local rows = Layout.rows(r, parts.patronRowHeight or 0, parts.packRowHeight or 0)
		for _, row in ipairs({ parts.patronRow, parts.packRow }) do
			if row then
				row.Active = false
				row.ScrollBarThickness = 0
			end
		end
		-- the gold price plate hangs under each card: a ScrollingFrame clips, so the rows are taller than their cards by the overhang
		-- (cards sit at the top of the row, so nothing moves) and the plate is no longer cut flat at the card's foot
		local CHIP_HANG = 30
		if rows.patron then rows.patron = { x = rows.patron.x, y = rows.patron.y, w = rows.patron.w, h = rows.patron.h + CHIP_HANG } end
		if rows.pack then rows.pack = { x = rows.pack.x, y = rows.pack.y, w = rows.pack.w, h = rows.pack.h + CHIP_HANG } end
		if parts.patronRow and rows.patron then place(parts.patronRow, rows.patron) end
		if parts.packRow and rows.pack then place(parts.packRow, rows.pack) end
		if parts.emptyScene and rows.patron then
			parts.emptyScene.AnchorPoint = Vector2.new(0.5, 1)
			parts.emptyScene.Position = UDim2.fromOffset(r.bandX0 + (r.bandX1 - r.bandX0) / 2, r.surfaceY - 8)
		end

		-- Reroll = the service bell with its price tag
		if parts.rerollRow and parts.rerollButton then
			local bell = r.props.bell
			-- the Reroll plate is a 44 px cream-text plate directly under the Patron row, left aligned with it (Engine/ShopSceneLayout.rerollPlate);
			-- the painted bell stays as scenery. With no offers it keeps the old place under the bell.
			local plate = (not REROLL_ON_BELL) and Layout.rerollPlate(r) or nil
			local row = plate or bell
			parts.rerollRow.Position = UDim2.fromOffset(row.x, row.y)
			parts.rerollRow.Size = UDim2.fromOffset(row.w, row.h)
			local text = parts.rerollButton.Text
			if text ~= "" then parts.rerollButton:SetAttribute("Label", text) end -- "Reroll 3"; a relayout keeps it
			quiet(parts.rerollButton)
			parts.rerollButton.Text = ""
			local label = parts.rerollButton:GetAttribute("Label") or "Reroll"
			local bellTag
			if plate then -- (the older long plate under the Patron row: off while REROLL_ON_BELL)
				parts.rerollButton.Position = UDim2.fromOffset(0, 0)
				parts.rerollButton.Size = UDim2.fromScale(1, 1)
				bellTag = tag(parts.rerollRow, "BellTag", label, { x = 0, y = 0, w = plate.w, h = plate.h })
				bellTag.TextSize = 18
			else -- the bell with its always visible "Reroll 5" plate: the same compact plate Haggle wears, kept on screen
				bellTag = propPlate(parts.rerollRow, bell, parts.rerollButton, "BellTag", label, bell, W, H, cardRects(r))
			end
			-- the plate is always readable (a touch screen has no hover); the pointer only brightens it and lights the glow
			bindHover(parts.rerollButton, bellTag, propGlow("Reroll", bell), false)
			if parts.tableLabel then
				parts.tableLabel.Parent = buyList
				parts.tableLabel.AnchorPoint = Vector2.new(0, 0)
				local tl = Layout.tableLabelRect(r, W, H) -- the same spot the overlap test checks: clear of every card, prop and control
				parts.tableLabel.Visible = tl ~= nil and not Layout.scrollUp -- hidden while the Haggle scroll covers it (ShopHaggle sets the flag)
				if tl then place(parts.tableLabel, tl) end
				parts.tableLabel.TextSize = 15
				parts.tableLabel.TextXAlignment = Enum.TextXAlignment.Left
				parts.tableLabel.TextStrokeTransparency = 1
				parts.tableLabel.TextWrapped = true -- two short lines fit the 44 px plate on a phone
			end
		end

		placeControls(r)
		if game:GetService("RunService"):IsStudio() then -- live check for chat Claude: the planned and the drawn offer size, and the Reroll plate
			local o, rp = r.offers[1], Layout.rerollPlate(r)
			local drawn = parts.patronRow and parts.patronRow:FindFirstChildWhichIsA("Frame")
			warn(string.format("[ShopSizes] area %dx%d offers=%d packs=%d planned offer %dx%d pack %s reroll %s drawn first slot %s", W, H, lastCounts.offers or 0, lastCounts.packs or 0,
				o and o.w or 0, o and o.h or 0, r.packs[1] and (r.packs[1].w .. "x" .. r.packs[1].h) or "none",
				rp and (rp.x .. "," .. rp.y .. " " .. rp.w .. "x" .. rp.h) or "none", drawn and (math.floor(drawn.AbsoluteSize.X) .. "x" .. math.floor(drawn.AbsoluteSize.Y)) or "none"))
		end

		-- Once the row layout has settled, every card lies on the felt at its own visible, fixed angle, as if dealt by hand (-5, +4, -3,
		-- +6 by slot): the same each visit, calm mode included. The angle goes on the card's inner Tilt wrapper (Roblox ignores Rotation
		-- on a direct child of a ScrollingFrame, which a Card_ slot is); the slot keeps it in its Tilt attribute, because Client/ShopCards
		-- straightens the card while the pointer is on it and turns it back afterwards. The cards lie still (no bob): a card on a table
		-- does not float; each one carries its own soft shadow (ShopCards).
		task.defer(function()
			if not parts.patronRow or not parts.patronRow.Parent then return end
			local dealt = 0
			for _, row in ipairs({ parts.patronRow, parts.packRow }) do
				for _, slot in ipairs(row and row:GetChildren() or {}) do
					local wrapper = slot:IsA("Frame") and slot.Name ~= "SoldSpot" and slot:FindFirstChild("Tilt") or nil
					if wrapper then
						dealt += 1
						local angle = Layout.cardTilt(dealt)
						wrapper.Rotation = angle
						slot:SetAttribute("Tilt", angle)
					end
				end
			end
			-- The Reroll plate was planned from the dealt rects; the drawn pack cards (centred in their row) can stand elsewhere, so
			-- measure them live and move the plate clear of every real pack card and price pill (ShopSceneLayout.clearOfPacks).
			local plate, o = (not REROLL_ON_BELL) and Layout.rerollPlate(r) or nil, r.offers[1]
			local rr = parts.rerollRow
			if plate and o and rr and rr.Parent and parts.packRow and parts.packRow.Parent then
				local origin = rr.Parent.AbsolutePosition
				local live = {}
				for _, slot in ipairs(parts.packRow:GetChildren()) do
					if slot:IsA("Frame") and slot.Name ~= "SoldSpot" and slot:FindFirstChild("Tilt") and slot.AbsoluteSize.X > 0 then
						live[#live + 1] = { x = slot.AbsolutePosition.X - origin.X, y = slot.AbsolutePosition.Y - origin.Y, w = slot.AbsoluteSize.X, h = slot.AbsoluteSize.Y }
					end
				end
				table.sort(live, function(a, b) return a.x < b.x end)
				if #live > 0 then
					local x, y, w = Layout.clearOfPacks(plate.x, plate.y, plate.w, plate.h, live, o, r.area and r.area.h, r.area and r.area.w)
					if x ~= plate.x or y ~= plate.y or w ~= plate.w then
						rr.Position = UDim2.fromOffset(x, y)
						rr.Size = UDim2.fromOffset(w, plate.h)
						local bellTag = rr:FindFirstChild("BellTag")
						if bellTag then bellTag.Size = UDim2.fromOffset(w, plate.h) end
					end
					if game:GetService("RunService"):IsStudio() then
						warn(string.format("[RerollLive] plate %d,%d %dx%d; %d live packs, first %d,%d %dx%d", math.floor(x), math.floor(y), math.floor(w), math.floor(plate.h), #live,
							math.floor(live[1].x), math.floor(live[1].y), math.floor(live[1].w), math.floor(live[1].h)))
					end
				end
			end
		end)
	end

	-- Controls a hover tooltip on the Counter must never cover: the tabs, Next Round, Haggle (the ledger), Reroll (the
	-- bell with its tag) and the Next boss chip. Client/ShopTips hands them to TooltipSpec.placeBeside.
	function self.keepOut()
		local out = {}
		local function add(g) if g then out[#out + 1] = g end end
		add(deps.tabBar)
		add(deps.nextRoundButton)
		add(shopFrame:FindFirstChild("HaggleButton"))
		add(shopFrame:FindFirstChild("BossScoutChip", true))
		if last then add(last.rerollRow); add(last.rerollButton) end -- the button covers the bell AND its plate
		return out
	end

	function self.relayout()
		if last then self.arrange(last) end
	end
	shopFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if shopFrame.Visible then self.relayout() end
	end)
	shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if shopFrame.Visible and last then
			self.relayout()
		end
	end)
	shopFrame.ChildAdded:Connect(function(child)
		if child.Name == "BossScoutChip" and last then
			task.defer(self.relayout)
		end
	end)

	return self
end

return ShopStage
