--[[
	Client/RoomGrade.lua
	A Card Set whose painted table room is not in the set's colours is graded in code (CosmeticSets.roomGradeOf, no art, no tween):
	  wash          a colour Frame over the room picture (Winter Welcome Table: crisp ice blue)
	  hideVignette  the loud vignette frames go off, they showed as a lighter rectangle over the graded room
	  snow          white mist fading in smoothly toward the bottom edge (one transparency ramp) (Snowy Hearth keeps its warm room)
	RoomGrade.apply(scene, layer): scene is Gameplay2's room ImageLabel, layer the Gameplay2 frame holding it. Safe to call on every render.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CosmeticSets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("CosmeticSets"))

local RoomGrade = {}

local function c3(t) return Color3.fromRGB(t[1], t[2], t[3]) end

local function frame(parent, name, z)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = z
	f.Parent = parent
	return f
end

function RoomGrade.apply(scene, layer)
	local okG, skin = pcall(function() return require(script.Parent.HudTheme).skin() end)
	local grade = okG and CosmeticSets.roomGradeOf(skin and skin.id) or nil
	local wash = scene:FindFirstChild("SetRoomGrade")
	if grade and grade.wash then
		if not wash then wash = frame(scene, "SetRoomGrade", 1); wash.Size = UDim2.fromScale(1, 1) end
		wash.BackgroundColor3 = c3(grade.wash)
		wash.BackgroundTransparency = grade.washTransparency
	elseif wash then
		wash:Destroy()
	end
	local vig = layer:FindFirstChild("SceneVignette")
	if vig then vig.Visible = not (grade and grade.hideVignette == true) end
	local snow = scene:FindFirstChild("SetRoomSnow")
	if grade and grade.snow then
		if not snow then
			snow = frame(scene, "SetRoomSnow", 1) -- one Frame from `from` to the bottom edge, its transparency a smooth multi-stop ramp (no hard edges)
			snow.AnchorPoint = Vector2.new(0, 1)
			snow.Position = UDim2.fromScale(0, 1)
			snow.Size = UDim2.fromScale(1, 1 - grade.snow.from)
			snow.BackgroundColor3 = c3(grade.snow.color)
			local g = Instance.new("UIGradient")
			g.Rotation = 90
			local pts = {}
			for _, k in ipairs(grade.snow.ramp) do pts[#pts + 1] = NumberSequenceKeypoint.new(k[1], k[2]) end
			g.Transparency = NumberSequence.new(pts)
			g.Parent = snow
		end
	elseif snow then
		snow:Destroy()
	end
end

return RoomGrade
