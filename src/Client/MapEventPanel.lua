--[[
	Client/MapEventPanel.lua
	The two Tavern Map event screens of Nights 4, 7 and 10 (rules: Engine/MapEvents, wording and button state:
	Engine/MapEventRules; the server is the only judge, this only shows and asks through the MapEvent remote).

	  Market  a chip on Round Select ("Night Market") opens a parchment window: pick one of three marks, then one
	          deck card (rank and suit buttons), one plain line of explanation, a clear Leave button.
	  Shrine  MapEventPanel.shrineButton(parent, deps) builds the button + one line note that ChoicePanel shows under
	          the boon cards; update(state) shows it only while the server lists a shrine for that draft.

	Text is 15 px or larger, buttons 44 px or taller. Built once: require(MapEventPanel).market({ root, roundCorner,
	playClickSfx }) -> { update(state) } and require(MapEventPanel).shrineButton(parent, deps) -> { update(state, choice) }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("MapEventRules"))
local Card = require(Engine:WaitForChild("Card"))
local Layout = require(Engine:WaitForChild("MapEventLayout"))

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(250, 235, 200)
local GOLD = Color3.fromRGB(222, 182, 104)
local PARCHMENT = Color3.fromRGB(222, 198, 150)
local GREEN = Color3.fromRGB(86, 140, 70)
local DIM = Color3.fromRGB(130, 100, 80)
local BROWN = Color3.fromRGB(110, 76, 44)
local SUIT_MARK = { Hearts = "H", Diamonds = "D", Clubs = "C", Spades = "S" }

local MapEventPanel = {}

local function fire(...)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	local r = folder and folder:FindFirstChild("MapEvent")
	if r then r:FireServer(...) end
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = Rules.MIN_TEXT
	l.TextColor3 = INK
	l.TextWrapped = true
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end

local function button(parent, props, roundCorner)
	local b = Instance.new("TextButton")
	b.Font = Enum.Font.GothamBold
	b.TextSize = 17
	b.TextColor3 = CREAM
	b.BackgroundColor3 = GREEN
	b.TextWrapped = true
	b.AutoButtonColor = true
	for k, v in pairs(props) do b[k] = v end
	b.Parent = parent
	if roundCorner then roundCorner(b, 8) end
	return b
end

-- ===== Shrine button (sits on the boon pick) =====

function MapEventPanel.shrineButton(parent, deps)
	local holder = Instance.new("Frame")
	holder.Name = "ShrineHolder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Size = UDim2.fromOffset(Layout.SHRINE_W, Layout.SHRINE_H)
	holder.Position = deps.position or UDim2.new(0.5, 0, 1, -90)
	holder.ZIndex = 64
	holder.Visible = false
	holder.Parent = parent
	local function sizeHolder() -- 420 wide at most, 8 px inside a phone window
		local px = parent.AbsoluteSize.X
		holder.Size = UDim2.fromOffset(Layout.shrine(px > 0 and px or 1280, 720).w, Layout.SHRINE_H)
	end
	sizeHolder()
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(sizeHolder)
	local b = button(holder, {
		Name = "Shrine", Size = UDim2.new(1, 0, 0, Rules.MIN_TARGET), ZIndex = 65, BackgroundColor3 = BROWN, Text = "",
	}, deps.roundCorner)
	if deps.polishButton then pcall(deps.polishButton, b, 10) end
	local note = label(holder, {
		Name = "ShrineNote", Position = UDim2.fromOffset(0, Rules.MIN_TARGET + 4), Size = UDim2.new(1, 0, 0, 32),
		TextColor3 = CREAM, Font = Enum.Font.GothamMedium, ZIndex = 65,
	})
	local live = { enabled = false }
	b.MouseButton1Click:Connect(function()
		if not live.enabled then return end
		if deps.playClickSfx then deps.playClickSfx() end
		live.enabled = false -- one ask per answer; the next state push re-enables it if it still can
		fire("shrine")
	end)
	local M = { holder = holder, button = b }
	function M.update(state, choice)
		local view = type(state) == "table" and type(state.mapEvents) == "table" and state.mapEvents.shrine or nil
		local spec = choice and choice.kind == "boon" and Rules.shrineButton(view, state.tips) or nil
		holder.Visible = spec ~= nil
		if not spec then return end
		b.Text = spec.label
		note.Text = spec.note
		b.BackgroundColor3 = spec.enabled and BROWN or DIM
		live.enabled = spec.enabled
	end
	return M
end

-- ===== Market (a chip and a window on Round Select) =====

function MapEventPanel.market(deps)
	local root, roundCorner = deps.root, deps.roundCorner
	local playClickSfx = deps.playClickSfx or function() end

	-- On the Round Select strip (deps.eventHost, Client/MapStrip) the chip is a 44 px dark wood icon plate with the painted market stall and the
	-- name as its tooltip; without a strip host it keeps the old gold chip.
	local chip
	if deps.eventHost then
		chip = button(deps.eventHost, {
			Name = "MarketChip", LayoutOrder = 0, Size = UDim2.fromOffset(Rules.MIN_TARGET, Rules.MIN_TARGET), Text = "",
			BackgroundColor3 = Color3.fromRGB(58, 40, 26), AutoButtonColor = false, ZIndex = 9, Visible = false,
		}, roundCorner)
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(200, 160, 84)
		edge.Thickness = 2
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Parent = chip
		local artId
		pcall(function() artId = require(Engine:WaitForChild("ContentArt")).getImageId("map_nodes", "side_shop") end)
		local pic = Instance.new("ImageLabel")
		pic.Name = "Art"
		pic.BackgroundTransparency = 1
		pic.Active = false
		pic.Image = artId or ""
		pic.ScaleType = Enum.ScaleType.Fit
		pic.Position, pic.Size = UDim2.fromOffset(6, 6), UDim2.fromOffset(32, 32)
		pic.ZIndex = 10
		pic.Parent = chip
		roundCorner(pic, 6)
		chip:SetAttribute("TipText", "Night Market: pay " .. require(Engine:WaitForChild("MapEvents")).MARKET_PRICE .. " Tips to put a Mark on one card.")
	else
		chip = button(root, {
			Name = "MarketChip", Position = UDim2.fromOffset(222, 8), Size = UDim2.fromOffset(170, Rules.MIN_TARGET),
			Text = "Night Market", BackgroundColor3 = GOLD, TextColor3 = INK, ZIndex = 8, Visible = false,
		}, roundCorner)
	end
	-- Clear of the card chips ("You are here", "Up next"): in the header row beside the road strip when the window is wide, else
	-- hung under the Tips chip at the top right (it used to sit at 14, 108 over the first card's chip and the Stats tab).
	local function placeChip()
		if deps.eventHost then return end -- the strip places it
		local w = root.AbsoluteSize.X
		if w >= 1000 or w <= 0 then
			chip.AnchorPoint, chip.Position = Vector2.new(0, 0), UDim2.fromOffset(222, 8)
		else
			chip.AnchorPoint, chip.Position = Vector2.new(1, 0), UDim2.new(1, -20, 0, 52)
		end
	end
	placeChip()
	if not deps.eventHost then root:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeChip) end

	local backdrop = Instance.new("Frame") -- a "...Backdrop" locks the table hit areas while it is up (InputGuard)
	backdrop.Name = "MarketBackdrop"
	backdrop.BackgroundTransparency = 1
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.ZIndex = 29
	backdrop.Visible = false
	backdrop.Parent = root
	pcall(function() require(script.Parent.ModalStage).mount(backdrop, "event") end)
	local window = Instance.new("Frame")
	window.Name = "MarketWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(Layout.MAX_W, Layout.MAX_H)
	window.BackgroundColor3 = PARCHMENT
	window.ZIndex = 30
	window.Parent = backdrop
	roundCorner(window, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(110, 80, 45)
	stroke.Thickness = 3
	stroke.Parent = window
	local open, pickedMark, latest = false, nil, nil
	require(script.Parent.PopupDismiss).attach(backdrop, {
		panel = window, policy = "dismiss", button = false,
		close = function() open, pickedMark = false, nil; backdrop.Visible = false end, -- Escape and a click outside act like Leave
	})
	local title = label(window, { Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 10), TextSize = 22, ZIndex = 31 })
	local line = label(window, { Size = UDim2.new(1, -24, 0, 44), Position = UDim2.fromOffset(12, 44), Font = Enum.Font.GothamMedium, ZIndex = 31 })
	local body = Instance.new("ScrollingFrame") -- the card list can run to 52 cards: it scrolls instead of running past the window
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ScrollBarThickness = 6
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.CanvasSize = UDim2.new(0, 0, 0, 0)
	body.ZIndex = 31
	body.Parent = window
	local note = label(window, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -62), Size = UDim2.new(1, -24, 0, 22),
		TextColor3 = Color3.fromRGB(120, 84, 24), ZIndex = 31,
	})
	local leave = button(window, {
		Name = "Leave", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(180, Rules.MIN_TARGET),
		Text = "Leave", BackgroundColor3 = BROWN, ZIndex = 31,
	}, roundCorner)

	local lay -- Engine/MapEventLayout.market for the current screen size
	local function place(inst, r) inst.Position, inst.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h) end
	local function placeWindow()
		local sz = root.AbsoluteSize
		lay = Layout.market(sz.X > 0 and sz.X or 1280, sz.Y > 0 and sz.Y or 720)
		window.AnchorPoint = Vector2.new(0, 0)
		place(window, lay.window)
		place(title, lay.title); place(line, lay.line); place(body, lay.body); place(note, lay.note)
		note.AnchorPoint, leave.AnchorPoint = Vector2.new(0, 0), Vector2.new(0, 0)
		place(leave, lay.leave)
	end
	placeWindow()
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeWindow)

	local function clearBody()
		for _, c in ipairs(body:GetChildren()) do c:Destroy() end
	end

	local function grid(cellW, cellH)
		local g = Instance.new("UIGridLayout")
		g.CellSize = UDim2.fromOffset(cellW, cellH)
		g.CellPadding = UDim2.fromOffset(Layout.GAP, Layout.GAP)
		g.SortOrder = Enum.SortOrder.LayoutOrder
		g.Parent = body
	end

	local function render()
		local view = latest and latest.mapEvents and latest.mapEvents.market
		local spec = Rules.marketWindow(view, latest and latest.tips)
		if not spec or not open then
			backdrop.Visible = false
			if not spec then open, pickedMark = false, nil end
			return
		end
		backdrop.Visible = true
		placeWindow()
		clearBody()
		title.Text = spec.title
		note.Text = spec.note
		if not pickedMark then
			line.Text = spec.line
			grid(lay.markCell.w, lay.markCell.h)
			for i, m in ipairs(spec.marks) do
				local b = button(body, {
					LayoutOrder = i, Text = ((m.text or ""):sub(1, #m.name + 2) == m.name .. ": ") and m.text or (m.name .. ": " .. (m.text or "")), -- packText already starts with the Mark name
					ZIndex = 32,
					BackgroundColor3 = spec.canAfford and GREEN or DIM,
				}, roundCorner)
				b.MouseButton1Click:Connect(function()
					if not spec.canAfford then return end
					playClickSfx()
					pickedMark = m.id
					render()
				end)
			end
		else
			line.Text = "Pick the card that gets the mark."
			grid(lay.cardCell.w, lay.cardCell.h)
			for i, c in ipairs(Rules.marketCards(latest.deckView)) do
				local names = Card.RankNames
				local b = button(body, {
					LayoutOrder = i, ZIndex = 32, TextSize = 16,
					Text = string.format("%s %s", tostring(names and names[c.rank] and string.sub(names[c.rank], 1, 2) or c.rank), SUIT_MARK[c.suit] or c.suit),
				}, roundCorner)
				b.MouseButton1Click:Connect(function()
					playClickSfx()
					local id = pickedMark
					pickedMark, open = nil, false
					backdrop.Visible = false
					fire("market", id, c.rank, c.suit)
				end)
			end
		end
	end

	chip.MouseButton1Click:Connect(function()
		playClickSfx()
		open, pickedMark = true, nil
		render()
	end)
	leave.MouseButton1Click:Connect(function()
		playClickSfx()
		open, pickedMark = false, nil
		backdrop.Visible = false
	end)

	local M = { chip = chip, window = window, backdrop = backdrop }
	function M.update(state)
		latest = state
		local view = type(state) == "table" and state.phase == "roundSelect" and not state.choice and state.mapEvents and state.mapEvents.market
		chip.Visible = view ~= nil and view ~= false
		if not chip.Visible then
			open, pickedMark = false, nil
			backdrop.Visible = false
			return
		end
		render()
	end
	return M
end

return MapEventPanel
