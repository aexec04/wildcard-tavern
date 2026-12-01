--[[
	Client/GuideFinder.lua
	"Lost? Tap what confuses you": picture-first cards (a 64 px picture over a 16 px label) filling the guide, 2 to 3 rows tall. Tapping one calls deps.onPick(topicId, itemId)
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
local GOLD = Color3.fromRGB(255, 214, 130)
local CARD = Color3.fromRGB(86, 56, 32)
local CARD_HI = Color3.fromRGB(124, 82, 44)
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
	local top = rect.mode == "top"
	local btn = Instance.new("TextButton")
	btn.Name = "Finder_" .. spec.id
	btn.Position = UDim2.fromOffset(rect.x, rect.y)
	btn.Size = UDim2.fromOffset(rect.w, rect.h)
	btn.BackgroundColor3 = CARD
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 3
	btn.Parent = scroll
	corner(btn, 12)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 188, 176))
	grad.Parent = btn
	local stroke = Instance.new("UIStroke")
	stroke.Color = CARD_EDGE
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	-- picture first: a round parchment medallion behind the 64 px picture
	local holder = Instance.new("Frame")
	holder.Name = "Picture"
	holder.Position = UDim2.fromOffset(rect.icon.x - rect.x, rect.icon.y - rect.y)
	holder.Size = UDim2.fromOffset(rect.icon.w, rect.icon.h)
	holder.BackgroundColor3 = Color3.fromRGB(244, 230, 200)
	holder.BorderSizePixel = 0
	holder.ZIndex = 4
	holder.Parent = btn
	corner(holder, rect.icon.w)
	local ring = Instance.new("UIStroke")
	ring.Color = CARD_EDGE
	ring.Thickness = 3
	ring.Parent = holder
	local emoji = Instance.new("TextLabel")
	emoji.Size = UDim2.fromScale(1, 1)
	emoji.BackgroundTransparency = 1
	emoji.Text = spec.emoji
	emoji.TextSize = 38
	emoji.Font = Enum.Font.GothamBold
	emoji.TextColor3 = Color3.fromRGB(58, 40, 24)
	emoji.ZIndex = 5
	emoji.Parent = holder
	-- the guide_picks picture finder_<id> first, then the older painted icon, else the emoji
	pcall(function()
		local ArtIcon = require(script.Parent.ArtIcon)
		if ArtIcon.has("guide_picks", "finder_" .. spec.id) then
			ArtIcon.apply(holder, "guide_picks", "finder_" .. spec.id, emoji, { cornerRadius = rect.icon.w })
		else
			ArtIcon.apply(holder, spec.icon[1], spec.icon[2], emoji, { cornerRadius = rect.icon.w })
		end
	end)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Position = UDim2.fromOffset(rect.text.x - rect.x, rect.text.y - rect.y)
	label.Size = UDim2.fromOffset(rect.text.w, rect.text.h)
	label.BackgroundTransparency = 1
	label.Text = spec.label
	label.TextSize = GuideFinderData.TEXT_SIZE
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = CREAM
	label.TextWrapped = true
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextXAlignment = top and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
	label.TextYAlignment = top and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center
	label.ZIndex = 5
	label.Parent = btn

	-- tap highlight: a lighter card and a gold edge while the finger or mouse is on it
	local function lit(on)
		btn.BackgroundColor3 = on and CARD_HI or CARD
		stroke.Color = on and GOLD or CARD_EDGE
		stroke.Thickness = on and 3 or 2
	end
	btn.MouseEnter:Connect(function() lit(true) end)
	btn.MouseLeave:Connect(function() lit(false) end)
	btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then lit(true) end
	end)
	btn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then lit(false) end
	end)

	btn.Activated:Connect(function()
		local calm, fast = motion()
		if not calm then
			pcall(function()
				local t = GameSpeed.dur(0.12, fast, calm)
				local TS = game:GetService("TweenService")
				stroke.Thickness = 5
				TS:Create(stroke, TweenInfo.new(t), { Thickness = 2 }):Play()
			end)
		end
		lit(false)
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
		title.TextColor3 = GOLD
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 3
		title.Parent = scroll
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.Position = UDim2.fromOffset(L.subtitle.x, L.subtitle.y)
		sub.Size = UDim2.fromOffset(L.subtitle.w, L.subtitle.h)
		sub.BackgroundTransparency = 1
		sub.Text = GuideFinderData.SUBTITLE
		sub.TextSize = GuideFinderData.SUB_SIZE
		sub.Font = Enum.Font.Gotham
		sub.TextColor3 = CREAM
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.ZIndex = 3
		sub.Parent = scroll
		for i, spec in ipairs(GuideFinderData.Cards) do
			local cell = L.cells[i]
			cell.mode = L.mode
			drawCard(scroll, spec, cell, deps)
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
