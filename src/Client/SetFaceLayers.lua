--[[
	Client/SetFaceLayers.lua
	The Card Set theme on a card FACE, drawn over the readable painted ivory face (Engine/SetFaceTheme has the data and the
	contrast rule). A thin themed border just inside the painted one (optionally doubled) and two small ornaments in the
	corners the index leaves free. Code only: a handful of plain Frames per face, no tweens (Calm mode and Reduce motion are
	unaffected), no art ids, nothing to fail to load. The default set has no theme and gets nothing from here.

	SetFaceLayers.draw(face, zIndex, rankText, setId) -> true when themed layers were drawn
	SetFaceLayers.tint(setId)                         -> Color3 to multiply over the painted face, or nil
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SetFaceTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SetFaceTheme"))

local SetFaceLayers = {}

local function c3(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

function SetFaceLayers.tint(setId)
	local theme = SetFaceTheme.of(setId)
	if not theme then return nil end
	return c3(theme.tint)
end

local function border(face, name, size, color, thick, z, radius)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = size
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = face
	if radius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, radius)
		c.Parent = f
	end
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thick
	s.Transparency = 0.1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return f
end

local function ornament(face, name, shape, at, scale, color, z)
	local w, h = 0.1 * scale, 0.067 * scale -- a square on a 2:3 card
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(at[1], at[2])
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = face
	if shape == "diamond" then
		f.Size = UDim2.fromScale(w * 0.8, h * 0.8)
		f.Rotation = 45
		f.BackgroundColor3 = color
	elseif shape == "ring" then
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundTransparency = 1
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = f
		local s = Instance.new("UIStroke"); s.Color = color; s.Thickness = 2; s.Parent = f
	elseif shape == "dot" then
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = f
	elseif shape == "bar" then
		f.Size = UDim2.fromScale(w * 1.5, h * 0.45)
		f.BackgroundColor3 = color
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = f
	else -- square
		f.Size = UDim2.fromScale(w * 0.85, h * 0.85)
		f.BackgroundColor3 = color
	end
	return f
end

function SetFaceLayers.draw(face, zIndex, rankText, setId)
	local theme = SetFaceTheme.of(setId)
	if not theme or not face then return false end
	local z = zIndex + 2
	local edge, accent = c3(theme.edge), c3(theme.accent)
	border(face, "SetFaceEdge", UDim2.fromScale(0.93, 0.95), edge, theme.thick, z, 5)
	if theme.double then
		border(face, "SetFaceEdge2", UDim2.fromScale(0.86, 0.89), accent, 1, z, nil)
	end
	local k = SetFaceTheme.ornamentScale(rankText)
	ornament(face, "SetFaceOrnTR", theme.shape, { 0.84, 0.095 }, k, accent, z)
	ornament(face, "SetFaceOrnBL", theme.shape, { 0.16, 0.905 }, k, accent, z)
	return true
end

return SetFaceLayers
