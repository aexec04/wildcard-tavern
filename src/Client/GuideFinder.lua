--[[
	Client/GuideFinder.lua
	"Lost? Tap what confuses you": a scrolling grid of big picture cards. Tapping one calls deps.onPick(topicId, itemId)
	(the guide jumps there; page is Engine/GuideFinder.Cards[i].page, passed as a third argument).
	Rects come from Engine/GuideFinder.layout, the same function Tests/GuideFinderTests checks.

	GuideFinder.build(parent, deps) -> Frame
	  deps = { onPick = function(topicId, itemId, page) end }
	The Frame fills `parent` and lays itself out again when it is resized. In Calm / Reduce motion nothing tweens;
	otherwise a short press pulse is timed through Engine/GameSpeed.
]]

local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local GuideFinderData = require(Engine:WaitForChild("GuideFinder"))
local GameSpeed = require(Engine:WaitForChild("GameSpeed"))

local M = {}

local CREAM = Color3.fromRGB(250, 238, 210)
local CARD = Color3.fromRGB(74, 48, 30)
local CARD_EDGE = Color3.fromRGB(196, 150, 84)

local function motion()
	local calm, fast = false, false
	pcall(function()
		local CS = require(script.Parent.ClientSettings)
		calm = CS.get("reduceShake") == true
		fast = GameSpeed.isFast(CS.get("animSpeed"), true)
	end)
	return calm, fast
end

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end

local function drawCard(scroll, spec, rect, deps)
	local btn = Instance.new("TextButton")
	btn.Name = "Finder_" .. spec.id
	btn.Position = UDim2.fromOffset(rect.x, rect.y)
	btn.Size = UDim2.fromOffset(rect.w, rect.h)
	btn.BackgroundColor3 = CARD
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Text = ""
	btn.ZIndex = 3
	btn.Parent = scroll
	corner(btn, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = CARD_EDGE
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	local holder = Instance.new("Frame")
	holder.Name = "Picture"
	holder.Position = UDim2.fromOffset(rect.icon.x - rect.x, rect.icon.y - rect.y)
	holder.Size = UDim2.fromOffset(rect.icon.w, rect.icon.h)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 4
	holder.Parent = btn
	local emoji = Instance.new("TextLabel")
	emoji.Size = UDim2.fromScale(1, 1)
	emoji.BackgroundTransparency = 1
	emoji.Text = spec.emoji
	emoji.TextSize = 30
	emoji.Font = Enum.Font.GothamBold
	emoji.TextColor3 = CREAM
	emoji.ZIndex = 5
	emoji.Parent = holder
	pcall(function()
		require(script.Parent.ArtIcon).apply(holder, spec.icon[1], spec.icon[2], emoji, { cornerRadius = 8 })
	end)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Position = UDim2.fromOffset(rect.text.x - rect.x, rect.text.y - rect.y)
	label.Size = UDim2.fromOffset(rect.text.w, rect.text.h)
	label.BackgroundTransparency = 1
	label.Text = spec.label
	label.TextSize = GuideFinderData.TEXT_SIZE
	label.Font = Enum.Font.GothamMedium
	label.TextColor3 = CREAM
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 5
	label.Parent = btn

	btn.Activated:Connect(function()
		local calm, fast = motion()
		if not calm then
			pcall(function()
				local t = GameSpeed.dur(0.12, fast, calm)
				local TS = game:GetService("TweenService")
				stroke.Thickness = 4
				TS:Create(stroke, TweenInfo.new(t), { Thickness = 2 }):Play()
			end)
		end
		if deps and deps.onPick then deps.onPick(spec.topic, spec.item, spec.page) end
	end)
	return btn
end

function M.build(parent, deps)
	local root = Instance.new("Frame")
	root.Name = "GuideFinder"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Scroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = root

	local function relayout()
		local size = root.AbsoluteSize
		local w = size.X > 0 and size.X or 360
		local h = size.Y > 0 and size.Y or 400
		for _, c in ipairs(scroll:GetChildren()) do c:Destroy() end
		local L = GuideFinderData.layout(w, h)
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Position = UDim2.fromOffset(L.title.x, L.title.y)
		title.Size = UDim2.fromOffset(L.title.w, L.title.h)
		title.BackgroundTransparency = 1
		title.Text = GuideFinderData.TITLE
		title.TextSize = GuideFinderData.TITLE_SIZE
		title.Font = Enum.Font.GothamBold
		title.TextColor3 = CREAM
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 3
		title.Parent = scroll
		for i, spec in ipairs(GuideFinderData.Cards) do
			drawCard(scroll, spec, L.cells[i], deps)
		end
		scroll.CanvasSize = UDim2.fromOffset(0, L.contentH)
	end

	relayout()
	local lastW, lastH = root.AbsoluteSize.X, root.AbsoluteSize.Y
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local s = root.AbsoluteSize
		if s.X ~= lastW or s.Y ~= lastH then
			lastW, lastH = s.X, s.Y
			relayout()
		end
	end)
	return root
end

return M
