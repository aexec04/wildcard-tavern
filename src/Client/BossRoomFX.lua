--[[
	Client/BossRoomFX.lua
	The Boss Round changes the whole room: a crimson wash over the table and a darker edge, faded in when the boss appears and
	faded out when it is gone (numbers and words in Engine/BossRoom, tested). Display only, never takes input. Calm mode
	(Reduce Shake or Reduce Motion) places the wash at once and creates no tween.

	set(parent, on)   parent is the table layer; on = true shows the room change, false removes it. Safe to call every update.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BossRoom = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("BossRoom"))
local ClientSettings = require(script.Parent.ClientSettings)

local M = {}
local wash, edges

local function calm()
	local c = false
	pcall(function() c = ClientSettings.get("reduceShake") == true or ClientSettings.get("reduceMotion") == true end)
	return c
end

local function remove()
	local w, e = wash, edges
	wash, edges = nil, nil
	if not w then return end
	local spec = BossRoom.tint(calm())
	if spec.fadeOut > 0 and w.Parent then
		pcall(function()
			local tw = TweenService:Create(w, TweenInfo.new(spec.fadeOut), { BackgroundTransparency = 1 })
			tw.Completed:Connect(function() w:Destroy(); if e then e:Destroy() end end)
			tw:Play()
		end)
		task.delay(spec.fadeOut + 0.5, function() if w.Parent then w:Destroy() end; if e and e.Parent then e:Destroy() end end)
	else
		w:Destroy()
		if e then e:Destroy() end
	end
end

function M.set(parent, on)
	if not on or not parent then
		if wash then remove() end
		return
	end
	if wash and wash.Parent == parent then return end
	if wash then remove() end
	local spec = BossRoom.tint(calm())
	local w = Instance.new("Frame")
	w.Name = "BossRoomTint"
	w.Size = UDim2.fromScale(1, 1)
	w.BackgroundColor3 = Color3.fromRGB(spec.color[1], spec.color[2], spec.color[3])
	w.BorderSizePixel = 0
	w.Active = false
	w.ZIndex = 2 -- over the painted table, under every card, plate and button
	w.BackgroundTransparency = spec.fadeIn > 0 and 1 or spec.transparency
	w.Parent = parent
	wash = w
	pcall(function()
		edges = require(script.Parent.SmoothVignette).build(parent, {
			name = "BossRoomEdges", zIndex = 2, color = Color3.fromRGB(20, 2, 6),
			left = { strength = spec.edge, extent = 0.2 }, right = { strength = spec.edge, extent = 0.2 },
			top = { strength = spec.edge, extent = 0.16 }, bottom = { strength = spec.edge, extent = 0.16 },
		}).holder
	end)
	if spec.fadeIn > 0 then
		pcall(function() TweenService:Create(w, TweenInfo.new(spec.fadeIn), { BackgroundTransparency = spec.transparency }):Play() end)
	end
end

return M
