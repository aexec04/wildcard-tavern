--[[
	Client/PackRecipeTray.lua
	The Recipes tray on the pack screen. A pack covers the whole Counter, so the My Recipes tab was out of reach exactly when a Recipe
	pick (or a Make room choice) depends on what you already hold. A "Recipes" plate at the top left of the pack screen opens this
	read only list: the Recipe box count, the last Recipe you used (what Second Helping would copy), then every Recipe held, each with
	its kind, name and full text at 15 px or more. Using a Recipe still happens in My Recipes once the pack is done. Words and rows
	come from Engine/RecipeTray (tested). No tweens at all, so Calm mode and Reduce motion need nothing special.

	PackRecipeTray.new({ parent, z, playClick, polishButton }) -> { button, panel, update(state), close() }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RecipeTray = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RecipeTray"))

local PackRecipeTray = {}

local INK = Color3.fromRGB(60, 40, 22)
local CREAM = Color3.fromRGB(250, 235, 200)
local PARCHMENT = Color3.fromRGB(226, 208, 168)
local WOOD = Color3.fromRGB(110, 72, 34)
local GOLD = Color3.fromRGB(150, 110, 52)

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
end

local function text(parent, name, props)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = props.font or Enum.Font.GothamBold
	l.TextSize = props.size or 15
	l.TextColor3 = props.color or INK
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	l.TextWrapped = true
	l.TextXAlignment = props.alignX or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.Size = props.size2 or UDim2.new(1, 0, 0, 20)
	l.AutomaticSize = props.auto and Enum.AutomaticSize.Y or Enum.AutomaticSize.None
	l.LayoutOrder = props.order or 0
	l.Text = props.text or ""
	l.ZIndex = props.z
	l.Parent = parent
	return l
end

function PackRecipeTray.new(deps)
	local parent, z = deps.parent, deps.z or 60
	local self = {}

	local button = Instance.new("TextButton")
	button.Name = "PackRecipesButton"
	local B = RecipeTray.BUTTON
	button.Position = UDim2.fromOffset(B.x, B.y)
	button.Size = UDim2.fromOffset(B.w, B.h) -- 44 px touch target
	button.BackgroundColor3 = WOOD
	button.Font = Enum.Font.GothamBold
	button.TextSize = 16
	button.TextColor3 = CREAM
	button.TextStrokeTransparency = 1
	button.AutoButtonColor = true
	button.Text = "Recipes"
	button.ZIndex = z + 1
	button.Visible = false
	button.Parent = parent
	corner(button, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	if deps.polishButton then pcall(deps.polishButton, button, 8) end

	local panel = Instance.new("Frame")
	panel.Name = "PackRecipeTray"
	panel.Position = UDim2.fromOffset(6, 64)
	panel.Size = UDim2.fromOffset(440, 360)
	panel.BackgroundColor3 = PARCHMENT
	panel.BorderSizePixel = 0
	panel.Active = true -- sinks clicks on the paper
	panel.ZIndex = z
	panel.Visible = false
	panel.Parent = parent
	corner(panel, 10)
	local pst = Instance.new("UIStroke")
	pst.Color = GOLD
	pst.Thickness = 2.5
	pst.Parent = panel

	text(panel, "Title", { text = "Your Recipes", size = 18, z = z + 1, size2 = UDim2.new(1, -16, 0, 24) }).Position = UDim2.fromOffset(10, 8)
	local boxLine = text(panel, "BoxLine", { text = "", size = 15, z = z + 1, size2 = UDim2.new(1, -20, 0, 20) })
	boxLine.Position = UDim2.fromOffset(10, 34)
	local lastLine = text(panel, "LastUsed", { text = "", size = 15, z = z + 1, size2 = UDim2.new(1, -20, 0, 40), font = Enum.Font.Gotham })
	lastLine.Position = UDim2.fromOffset(10, 56)

	local list = Instance.new("ScrollingFrame")
	list.Name = "RecipeList"
	list.Position = UDim2.fromOffset(8, 100)
	list.Size = UDim2.new(1, -16, 1, -100 - 56)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ZIndex = z + 1
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -6)
	closeButton.Size = UDim2.fromOffset(120, 44)
	closeButton.BackgroundColor3 = WOOD
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 16
	closeButton.TextColor3 = CREAM
	closeButton.TextStrokeTransparency = 1
	closeButton.Text = "Close"
	closeButton.ZIndex = z + 2
	closeButton.Parent = panel
	corner(closeButton, 8)

	local lastState = nil
	local function fit()
		local area = parent.AbsoluteSize
		local w = area.X > 0 and math.min(440, area.X - 12) or 440
		local h = area.Y > 0 and math.min(380, area.Y - 64 - 70) or 360
		panel.Size = UDim2.fromOffset(w, math.max(200, h))
	end

	function self.update(state)
		lastState = state
		boxLine.Text = RecipeTray.boxLine(state)
		lastLine.Text = RecipeTray.lastUsedLine(state and state.lastRecipeUsed)
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end
		local rows = RecipeTray.rows(state)
		if #rows == 0 then
			text(list, "Empty", { text = RecipeTray.emptyLine, size = 15, z = z + 2, auto = true, order = 1, font = Enum.Font.Gotham })
			return
		end
		for i, r in ipairs(rows) do
			local item = text(list, "Row" .. i, { text = string.format("%s %s (%s)\n%s", r.icon or "", r.name, r.kindWord, r.description or ""),
				size = 15, z = z + 2, auto = true, order = i, size2 = UDim2.new(1, -12, 0, 40) })
		end
	end

	function self.close()
		panel.Visible = false
	end
	function self.setShown(on) -- the button only exists while a pack is open
		button.Visible = on
		if not on then panel.Visible = false end
	end

	button.MouseButton1Click:Connect(function()
		if deps.playClick then deps.playClick() end
		fit()
		panel.Visible = not panel.Visible
		if panel.Visible then self.update(lastState) end
	end)
	closeButton.MouseButton1Click:Connect(function()
		if deps.playClick then deps.playClick() end
		panel.Visible = false
	end)

	self.button, self.panel = button, panel
	return self
end

return PackRecipeTray
