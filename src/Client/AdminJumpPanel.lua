--[[
	Client/AdminJumpPanel.lua
	Studio-only developer cockpit. Built ONLY when RunService:IsStudio() (Keys.shouldBuild). Docked at the LEFT edge, collapsed to a
	small "Go" tab by default, so it never covers Play Hand or Discard. Open: a draggable dark plate with a "where am I" header
	(phase, Night, Round, Tips, seed), a search box that filters every key as you type, a window size row (scale:WxH), a Recent row
	(last 8 keys), a Favorites row (pin with a click), group tabs and one-click jump buttons. All lists come from Engine/AdminJumpKeys.
	A click sets the DebugGoto attribute (cleared first, then set after a short wait so the same key can repeat), starting a run first
	when none is live. No remotes are created here. Open or closed, position, recent, favorites and tab live in AdminJumpPanel.session
	for the rest of the Studio session. Prints "[AdminJump] <key>".
	AdminJumpPanel.init(gui, getState)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local AdminJumpPanel = {}

local Layers = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Layers"))
local Z = Layers.effect + 20 -- under the corner toasts (effect + 40)

-- survives for the whole Studio session (this module is required once), so a re-init keeps the open state, lists and position
AdminJumpPanel.session = { open = false, recent = {}, favs = {}, tab = "Screens", query = "", pos = nil }

local function rgb(c) return Color3.fromRGB(c[1], c[2], c[3]) end

function AdminJumpPanel.init(gui, getState)
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local Keys = require(Engine:WaitForChild("AdminJumpKeys"))
	if not Keys.shouldBuild(RunService:IsStudio()) then return nil end
	if not gui then return nil end
	local player = Players.LocalPlayer
	local ids = {}
	pcall(function()
		ids.bosses = {}
		for _, b in ipairs(require(Engine.BossRounds).Definitions) do ids.bosses[#ids.bosses + 1] = { id = b.id, name = b.name } end
	end)
	pcall(function()
		ids.recipes = {}
		for _, r in ipairs(require(Engine.Recipes).HouseRecipes) do ids.recipes[#ids.recipes + 1] = r.id end
	end)
	pcall(function()
		ids.sets = {}
		for _, d in ipairs(require(Engine.CosmeticSets).Definitions) do ids.sets[#ids.sets + 1] = { id = d.id, name = d.name } end
	end)
	pcall(function()
		ids.tags = {}
		for _, t in ipairs(require(Engine.Tags).Definitions) do ids.tags[#ids.tags + 1] = t.id end
	end)

	local S = AdminJumpPanel.session
	local P = Keys.PALETTE
	local groups = Keys.grouped(ids)
	local allEntries, byValue = {}, {}
	for _, e in ipairs(Keys.list(ids)) do
		if not e.heading then allEntries[#allEntries + 1] = e; byValue[e.value] = e end
	end
	local FONT, TS, SMALL = Enum.Font.GothamMedium, Keys.TEXT_SIZE, Keys.SMALL_ROW
	local PANEL_W = 360

	local old = gui:FindFirstChild("AdminJumpPanel")
	if old then old:Destroy() end
	local root = Instance.new("Frame")
	root.Name = "AdminJumpPanel"
	root.Size = UDim2.new(1, 0, 1, 0)
	root.BackgroundTransparency = 1
	root.Active = false
	root.ZIndex = Z
	root.Parent = gui

	local function style(b, text, fill, textColor)
		b.BackgroundColor3 = rgb(fill or P.row)
		b.BackgroundTransparency = 0
		b.BorderSizePixel = 0
		b.TextColor3 = rgb(textColor or P.text)
		b.TextTransparency = 0
		b.TextStrokeTransparency = 1
		b.Font = FONT
		b.TextSize = TS
		b.Text = text
		b.AutoButtonColor = true
		b.ZIndex = Z + 1
	end
	local function corner(inst, r)
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 4); c.Parent = inst
	end
	local function label(parent, text, size, color, bold)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = bold and Enum.Font.GothamBold or FONT
		l.TextSize = size or TS
		l.TextColor3 = rgb(color or P.text)
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.ZIndex = Z + 1
		l.Active = false
		l.Parent = parent
		return l
	end

	-- jumping ------------------------------------------------------------------------------------------------------------
	local token = 0
	local function setKey(value)
		player:SetAttribute("DebugGoto", nil)
		task.wait(Keys.REPEAT_GAP)
		player:SetAttribute("DebugGoto", value)
	end
	local refreshChips -- forward
	local function jump(entry)
		if not entry then return end
		Keys.pushRecent(S.recent, entry.value)
		if refreshChips then refreshChips() end
		token += 1
		local mine = token
		task.spawn(function()
			local state = getState and getState()
			if entry.needsRun and not (state and state.night ~= nil) then
				setKey("round1") -- no live run yet: start one first
				local t0 = os.clock()
				while os.clock() - t0 < Keys.RUN_WAIT do
					local st = getState and getState()
					if st and st.night ~= nil and st.phase == "playing" then break end
					task.wait(0.2)
				end
				if token ~= mine then return end
			end
			setKey(entry.value)
			print("[AdminJump] " .. entry.value)
		end)
	end

	-- collapsed tab (left edge, small) ----------------------------------------------------------------------------------
	local tab = Instance.new("TextButton")
	tab.Name = "Tab"
	tab.AnchorPoint = Vector2.new(0, 0.5)
	tab.Position = UDim2.new(0, 0, 0.5, 0)
	tab.Size = UDim2.new(0, 34, 0, 88)
	style(tab, "Go", P.plate, P.accent)
	tab.Font = Enum.Font.GothamBold
	tab.Parent = root
	corner(tab, 6)

	-- the open plate ----------------------------------------------------------------------------------------------------
	local viewH = (gui.AbsoluteSize and gui.AbsoluteSize.Y > 0) and gui.AbsoluteSize.Y or 720
	local panelH = math.max(300, math.min(600, viewH - 60))
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.new(0, PANEL_W, 0, panelH)
	panel.BackgroundColor3 = rgb(P.plate)
	panel.BorderSizePixel = 0
	panel.Active = true -- swallows clicks so nothing behind the plate is pressed
	panel.ZIndex = Z
	panel.Visible = false
	panel.Parent = root
	corner(panel, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = panel

	local y = 0
	local function nextY(h) local at = y; y = y + h + 4; return at end

	-- title bar: drag handle + collapse
	local titleY = nextY(SMALL)
	local title = Instance.new("TextButton")
	title.Name = "TitleBar"
	title.Position = UDim2.new(0, 0, 0, titleY)
	title.Size = UDim2.new(1, -SMALL - 4, 0, SMALL)
	style(title, "  Jump cockpit  (drag me)", P.row, P.accent)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.AutoButtonColor = false
	title.Font = Enum.Font.GothamBold
	title.Parent = panel
	corner(title)
	local collapse = Instance.new("TextButton")
	collapse.Name = "Collapse"
	collapse.Position = UDim2.new(1, -SMALL, 0, titleY)
	collapse.Size = UDim2.new(0, SMALL, 0, SMALL)
	style(collapse, "<", P.row, P.text)
	collapse.Parent = panel
	corner(collapse)

	-- where am I
	local whereY = nextY(52)
	local where = Instance.new("Frame")
	where.Name = "WhereAmI"
	where.Position = UDim2.new(0, 0, 0, whereY)
	where.Size = UDim2.new(1, 0, 0, 52)
	where.BackgroundColor3 = rgb(P.row)
	where.BorderSizePixel = 0
	where.ZIndex = Z + 1
	where.Parent = panel
	corner(where)
	local line1 = label(where, "", 18, P.accent, true)
	line1.Name = "Line1"
	line1.Position = UDim2.new(0, 8, 0, 4)
	line1.Size = UDim2.new(1, -16, 0, 22)
	local line2 = label(where, "", 16, P.text, false)
	line2.Name = "Line2"
	line2.Position = UDim2.new(0, 8, 0, 27)
	line2.Size = UDim2.new(1, -16, 0, 20)

	-- search
	local searchY = nextY(SMALL)
	local search = Instance.new("TextBox")
	search.Name = "Search"
	search.Position = UDim2.new(0, 0, 0, searchY)
	search.Size = UDim2.new(1, 0, 0, SMALL)
	search.BackgroundColor3 = rgb(P.row)
	search.BorderSizePixel = 0
	search.Font = FONT
	search.TextSize = TS
	search.TextColor3 = rgb(P.text)
	search.PlaceholderText = "Search keys (night, boss, tips, scale...)"
	search.PlaceholderColor3 = rgb(P.dim)
	search.Text = S.query or ""
	search.ClearTextOnFocus = false
	search.TextXAlignment = Enum.TextXAlignment.Left
	search.ZIndex = Z + 1
	search.Parent = panel
	corner(search)

	-- a horizontal row of chips: "Name" label then one chip per key
	local function chipRow(name, rowY)
		local row = Instance.new("ScrollingFrame")
		row.Name = name
		row.Position = UDim2.new(0, 0, 0, rowY)
		row.Size = UDim2.new(1, 0, 0, SMALL + 4)
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.ScrollBarThickness = 3
		row.ScrollingDirection = Enum.ScrollingDirection.X
		row.AutomaticCanvasSize = Enum.AutomaticSize.X
		row.CanvasSize = UDim2.new()
		row.ZIndex = Z + 1
		row.Parent = panel
		local l = Instance.new("UIListLayout")
		l.FillDirection = Enum.FillDirection.Horizontal
		l.SortOrder = Enum.SortOrder.LayoutOrder
		l.Padding = UDim.new(0, 4)
		l.Parent = row
		return row
	end
	local function chip(row, text, order, fill, textColor, onClick)
		local b = Instance.new("TextButton")
		b.LayoutOrder = order
		b.Size = UDim2.new(0, 0, 0, SMALL)
		b.AutomaticSize = Enum.AutomaticSize.X
		style(b, text, fill, textColor)
		b.Parent = row
		local p = Instance.new("UIPadding"); p.PaddingLeft = UDim.new(0, 10); p.PaddingRight = UDim.new(0, 10); p.Parent = b
		corner(b)
		if onClick then b.Activated:Connect(onClick) end
		return b
	end

	local sizesRow = chipRow("Sizes", nextY(SMALL + 4))
	chip(sizesRow, "Window", 0, P.plate, P.dim)
	for i, sz in ipairs(Keys.SIZE_PRESETS) do
		local key = "scale:" .. sz.w .. "x" .. sz.h
		chip(sizesRow, sz.w .. "x" .. sz.h, i, P.row, P.text, function() jump(byValue[key] or { value = key, needsRun = false }) end)
	end
	chip(sizesRow, "Full", 99, P.row, P.text, function() jump(byValue["scale:off"]) end)

	local recentRow = chipRow("Recent", nextY(SMALL + 4))
	local favRow = chipRow("Favorites", nextY(SMALL + 4))
	local tabsRow = chipRow("Tabs", nextY(SMALL + 4))

	-- the key list
	local listY = y
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Keys"
	scroll.Position = UDim2.new(0, 0, 0, listY)
	scroll.Size = UDim2.new(1, 0, 1, -listY)
	scroll.BackgroundColor3 = rgb(P.plate)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = Z + 1
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = scroll

	local function clearChildren(parent)
		for _, c in ipairs(parent:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
	end

	local refreshList
	local function entryRow(entry, order)
		local isFav = table.find(S.favs, entry.value) ~= nil
		local row = Instance.new("Frame")
		row.Name = "Row_" .. entry.value
		row.LayoutOrder = order
		row.Size = UDim2.new(1, -10, 0, Keys.ROW_HEIGHT)
		row.BackgroundTransparency = 1
		row.ZIndex = Z + 1
		row.Parent = scroll
		local b = Instance.new("TextButton")
		b.Name = "Jump_" .. entry.value
		b.Size = UDim2.new(1, -60, 1, 0)
		style(b, "  " .. entry.label, P.row, P.text)
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Parent = row
		corner(b)
		local k = label(b, entry.value, 12, P.dim, false)
		k.TextXAlignment = Enum.TextXAlignment.Right
		k.Size = UDim2.new(1, -8, 1, 0)
		k.Position = UDim2.new(0, 0, 0, 0)
		b.Activated:Connect(function() jump(entry) end)
		local pin = Instance.new("TextButton")
		pin.Name = "Pin_" .. entry.value
		pin.Position = UDim2.new(1, -56, 0, 0)
		pin.Size = UDim2.new(0, 56, 1, 0)
		style(pin, isFav and "Unpin" or "Pin", isFav and P.accentFill or P.row, isFav and P.accentOn or P.dim)
		pin.Parent = row
		corner(pin)
		pin.Activated:Connect(function()
			Keys.toggleFavorite(S.favs, entry.value)
			refreshChips()
			refreshList()
		end)
	end

	function refreshList()
		clearChildren(scroll)
		local q = search.Text
		local entries
		if q:match("%S") then
			entries = Keys.search(allEntries, q) -- searching looks through every group
		else
			for _, g in ipairs(groups) do
				if g.name == S.tab then entries = g.entries end
			end
			entries = entries or {}
		end
		for i, e in ipairs(entries) do entryRow(e, i) end
		if #entries == 0 then
			local none = label(scroll, "  No key matches.", TS, P.dim, false)
			none.Size = UDim2.new(1, -10, 0, SMALL)
		end
	end

	function refreshChips()
		clearChildren(recentRow)
		clearChildren(favRow)
		chip(recentRow, "Recent", 0, P.plate, P.dim)
		for i, key in ipairs(S.recent) do
			chip(recentRow, (byValue[key] and byValue[key].label) or key, i, P.row, P.text, function() jump(byValue[key]) end)
		end
		chip(favRow, "Favorites", 0, P.plate, P.accent)
		if #S.favs == 0 then chip(favRow, "Pin a key with Pin", 1, P.plate, P.dim) end
		for i, key in ipairs(S.favs) do
			chip(favRow, (byValue[key] and byValue[key].label) or key, i, P.row, P.accent, function() jump(byValue[key]) end)
		end
	end

	local function refreshTabs()
		clearChildren(tabsRow)
		for i, g in ipairs(groups) do
			local on = g.name == S.tab
			chip(tabsRow, g.name .. " " .. #g.entries, i, on and P.accentFill or P.row, on and P.accentOn or P.text, function()
				S.tab = g.name
				search.Text = ""
				refreshTabs()
				refreshList()
			end)
		end
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		S.query = search.Text
		refreshList()
	end)

	-- open / collapse -----------------------------------------------------------------------------------------------------
	local function place()
		local pos = S.pos or Vector2.new(40, 30)
		local vs = gui.AbsoluteSize
		local x = math.clamp(pos.X, 0, math.max(0, vs.X - PANEL_W))
		local yy = math.clamp(pos.Y, 0, math.max(0, vs.Y - panelH))
		S.pos = Vector2.new(x, yy)
		panel.Position = UDim2.fromOffset(x, yy)
	end
	local function setOpen(open)
		S.open = open and true or false
		panel.Visible = S.open
		tab.Visible = not S.open
		if S.open then place() end
	end
	tab.Activated:Connect(function() setOpen(true) end)
	collapse.Activated:Connect(function() setOpen(false) end)

	-- drag by the title bar
	local dragging, grab = false, Vector2.zero
	title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			grab = Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(panel.AbsolutePosition.X, panel.AbsolutePosition.Y)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local rel = Vector2.new(input.Position.X, input.Position.Y) - grab - gui.AbsolutePosition
			S.pos = rel
			place()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end)

	-- where am I: refreshed twice a second while the plate is open
	task.spawn(function()
		while root.Parent do
			if S.open then
				local l1, l2 = Keys.headerLines(getState and getState())
				line1.Text, line2.Text = l1, l2
			end
			task.wait(0.5)
		end
	end)

	refreshChips()
	refreshTabs()
	refreshList()
	setOpen(S.open) -- collapsed to the small tab by default
	return root
end

return AdminJumpPanel
