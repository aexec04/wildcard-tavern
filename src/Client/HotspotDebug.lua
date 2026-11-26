--[[
	Client/HotspotDebug.lua
	Studio-only fit check for the painted rooms (DebugGoto keys hotspots:on / hotspots:off). Draws every hotspot outlined in magenta:
	a 2 px line on the click area of each Hotspot_<id> frame (the 44 px minimum hit rect) and a 1 px line on its tight rect (the
	"Hug" frame of the Menu room, the "Glow" frame of the Collection and Badges rooms), so the lead can see where the highlight
	sits on the art. The lines are children of the hotspot frames, so they follow every layout. Nothing is drawn outside Studio.

	HotspotDebug.set(root, on) -> how many hotspot frames were marked (0 when turned off)
]]

local RunService = game:GetService("RunService")

local HotspotDebug = {}

local MAGENTA = Color3.fromRGB(255, 0, 255)
local TAGS = { "DebugHotspotHit", "DebugHotspotTight" }

local function outline(parent, name, thickness, z)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = z
	f.Parent = parent
	local s = Instance.new("UIStroke")
	s.Color = MAGENTA
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return f
end

function HotspotDebug.set(root, on)
	if not RunService:IsStudio() or not root then return 0 end
	local marked = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiObject") and (d.Name == TAGS[1] or d.Name == TAGS[2]) then d:Destroy() end
	end
	if not on then return 0 end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Frame") and d.Name:sub(1, 8) == "Hotspot_" then
			outline(d, TAGS[1], 2, 200)
			local tight = d:FindFirstChild("Hug") or d:FindFirstChild("Glow")
			if tight and tight:IsA("Frame") then
				local t = outline(tight, TAGS[2], 1, 201)
				t.Size = UDim2.fromScale(1, 1)
			end
			marked += 1
		end
	end
	return marked
end

return HotspotDebug
