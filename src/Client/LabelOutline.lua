-- LabelOutline: the shared heavy dark outline for labels that sit over art, tinted paper or a painted plate (Store, Season, passes).
-- One UIStroke per label (Contextual, so it hugs the letters, never a box), 15 px or larger. Numbers live in Engine/StoreStyle.STROKE.
-- Calm mode and Reduce motion are unaffected: a stroke is static, nothing tweens.
local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local StoreStyle = require(Engine:WaitForChild("StoreStyle"))

local LabelOutline = {}

-- Outlines `label` (a TextLabel or TextButton) and lifts its text to at least the minimum size. Returns the stroke.
function LabelOutline.apply(label, opts)
	if not label then return nil end
	local S = StoreStyle.STROKE
	if label.TextSize < S.minSize then label.TextSize = S.minSize end
	local stroke = label:FindFirstChild("LabelOutline")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Name = "LabelOutline"
		stroke.Parent = label
	end
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = Color3.fromRGB(S.color[1], S.color[2], S.color[3])
	stroke.Thickness = (opts and opts.thickness) or S.thickness
	return stroke
end

-- A small rounded pill chip (tag or count badge): dark fill, thin gold-brown rim, outlined cream words. Returns the pill frame and its label.
function LabelOutline.pill(parent, text, fill, rect, zIndex)
	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Position = UDim2.fromOffset(rect.x, rect.y)
	pill.Size = UDim2.fromOffset(rect.w, rect.h)
	pill.BackgroundColor3 = Color3.fromRGB(fill[1], fill[2], fill[3])
	pill.BorderSizePixel = 0
	pill.ZIndex = zIndex
	pill.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(StoreStyle.STROKE.color[1], StoreStyle.STROKE.color[2], StoreStyle.STROKE.color[3])
	rim.Thickness = 1.5
	rim.Parent = pill
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = StoreStyle.STROKE.minSize
	label.TextColor3 = Color3.fromRGB(StoreStyle.CREAM[1], StoreStyle.CREAM[2], StoreStyle.CREAM[3])
	label.TextStrokeTransparency = 1
	label.Text = text
	label.ZIndex = zIndex + 1
	label.Parent = pill
	LabelOutline.apply(label, { thickness = 2 })
	return pill, label
end

return LabelOutline
