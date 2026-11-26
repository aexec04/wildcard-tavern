--[[
	Client/BossRoomDress.lua
	The part of the Boss Round room change that goes beyond the crimson wash: two ember lights in the top corners and a crimson rope
	just inside the table edge (numbers in Engine/BossRoom.dress, tested). One CanvasGroup holds all of it, so it fades in and out as one.
	Display only, never takes input, sits under every card, plate and button. Calm mode (Reduce Shake or Reduce Motion) places it at
	once, holds the lights still and creates no tween.

	build(parent, spec) -> the holder (a CanvasGroup), or nil. spec = BossRoom.dress(calm). The caller removes it with holder:Destroy().
	fade(holder, toTransparency, seconds)  tweens the whole group (seconds 0 = at once, no tween)
]]

local TweenService = game:GetService("TweenService")

local M = {}

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

local function light(parent, spec, right)
	local f = Instance.new("Frame")
	f.Name = right and "EmberLightRight" or "EmberLightLeft"
	f.AnchorPoint = Vector2.new(right and 1 or 0, 0)
	f.Position = UDim2.fromScale(right and 1 or 0, 0)
	f.Size = UDim2.fromScale(spec.lightSize.w, spec.lightSize.h)
	f.BackgroundColor3 = rgb(spec.lightColor)
	f.BackgroundTransparency = 1 - spec.lightStrength
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 2
	local g = Instance.new("UIGradient") -- brightest in the corner, clear by the far edge: no hard rectangle shows
	g.Rotation = right and 135 or 45
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(0.7, 0.9), NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	f.Parent = parent
	return f
end

function M.build(parent, spec)
	if not parent or type(spec) ~= "table" then return nil end
	local holder = Instance.new("CanvasGroup")
	holder.Name = "BossRoomDress"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = 2
	holder.GroupTransparency = spec.fadeIn > 0 and 1 or 0
	holder.Parent = parent
	local rope = Instance.new("Frame")
	rope.Name = "BossRope"
	rope.Position = UDim2.fromOffset(spec.ropeInset, spec.ropeInset)
	rope.Size = UDim2.new(1, -2 * spec.ropeInset, 1, -2 * spec.ropeInset)
	rope.BackgroundTransparency = 1
	rope.BorderSizePixel = 0
	rope.Active = false
	rope.ZIndex = 2
	local st = Instance.new("UIStroke")
	st.Color = rgb(spec.ropeColor)
	st.Thickness = spec.ropeThickness
	st.Transparency = spec.ropeTransparency
	st.Parent = rope
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 14)
	rc.Parent = rope
	rope.Parent = holder
	local lights = { light(holder, spec, false), light(holder, spec, true) }
	if spec.pulse then -- one slow breath of the lights; Calm mode has spec.pulse = nil and nothing runs
		for _, l in ipairs(lights) do
			pcall(function()
				TweenService:Create(l, TweenInfo.new(spec.pulse / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ BackgroundTransparency = 1 - spec.lightStrength * spec.pulseTo }):Play()
			end)
		end
	end
	return holder
end

function M.fade(holder, to, seconds)
	if not holder or not holder.Parent then return end
	if not seconds or seconds <= 0 then
		holder.GroupTransparency = to
		return
	end
	pcall(function() TweenService:Create(holder, TweenInfo.new(seconds), { GroupTransparency = to }):Play() end)
end

return M
