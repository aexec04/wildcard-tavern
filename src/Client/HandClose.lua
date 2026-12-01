--[[
	Client/HandClose.lua
	Play Hand closes the hand row at once (numbers in Engine/HandClose, tested). The played cards already fly off as copies in
	the flight layer (init.client buildScoreSourceInfo), so each played slot leaves the row (Visible false: the list layout skips
	it) and the cards that stay slide together and re-fan to a closed fan, instead of standing around an empty slot until the
	server reply rebuilds the hand.

	Cost rules: no Instance is created here, no tween objects; one FxLoop step moves every kept card (one Position and one Rotation
	write per card per step, nothing looked up per frame). Calm mode (Reduce Motion / Reduce Shake) and Fast speed snap into the
	closed fan with no loop at all.

	close(handFrame, playedIndices, opts?) -> number of slots removed
	    playedIndices: { [rawHandIndex] = true } (the slot attribute HandIndex); opts.gap overrides the list padding
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HC = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HandClose"))
local ClientSettings = require(script.Parent.ClientSettings)
local FxLoop = require(script.Parent.FxLoop)

local M = {}

function M.close(handFrame, playedIndices, opts)
	opts = opts or {}
	local slots = {}
	for _, c in ipairs(handFrame:GetChildren()) do
		if c:IsA("Frame") and c:GetAttribute("HandIndex") and c.Visible then slots[#slots + 1] = c end
	end
	table.sort(slots, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	if #slots == 0 then return 0 end
	local gap = opts.gap
	if gap == nil then
		local list = handFrame:FindFirstChildOfClass("UIListLayout")
		gap = list and list.Padding.Offset or 6
	end
	local widths, removed, removedCount = {}, {}, 0
	for i, slot in ipairs(slots) do
		widths[i] = slot.AbsoluteSize.X
		if playedIndices[slot:GetAttribute("HandIndex")] then removed[i] = true; removedCount = removedCount + 1 end
	end
	if removedCount == 0 then return 0 end
	local calm = ClientSettings.get("reduceShake") == true or ClientSettings.get("animSpeed") == "fast"
	local plan = HC.plan(handFrame.AbsoluteSize.X, widths, gap, removed, calm)

	local movers = {}
	for i, slot in ipairs(slots) do
		if removed[i] then
			slot:SetAttribute("Played", true)
			slot.Visible = false -- the list layout skips an invisible slot: the row closes up this frame
		else
			local pose = plan.fan[i]
			local btn = slot:FindFirstChildOfClass("TextButton")
			local oldX, oldY = slot:GetAttribute("FanX") or 0, slot:GetAttribute("FanY") or 0
			local oldRot = slot:GetAttribute("FanRot") or 0
			slot:SetAttribute("FanX", pose.x); slot:SetAttribute("FanY", pose.y); slot:SetAttribute("FanRot", pose.rot)
			local us = slot:FindFirstChild("DepthScale")
			if us and us.Scale ~= pose.scale then us.Scale = pose.scale end
			if btn and not slot:GetAttribute("Dealing") then
				if calm then
					btn.Position = UDim2.new(0.5, pose.x, 0.5, pose.y)
					btn.Rotation = pose.rot
				else
					slot:SetAttribute("Closing", os.clock()) -- the depth pass leaves this card's position and tilt to the slide
					local dx = plan.dx[i]
					btn.Position = UDim2.new(0.5, oldX + dx, 0.5, oldY) -- starts where it stood: the row closing moved its slot by dx
					movers[#movers + 1] = { slot = slot, btn = btn, x0 = oldX + dx, y0 = oldY, r0 = oldRot, x1 = pose.x, y1 = pose.y, r1 = pose.rot }
				end
			end
		end
	end
	if #movers > 0 then
		local t0 = os.clock()
		FxLoop.add(function()
			local t = (os.clock() - t0) / HC.DURATION
			local e = HC.ease(t)
			local live = 0
			for _, m in ipairs(movers) do
				local btn = m.btn
				if btn.Parent then
					live = live + 1
					if m.slot:GetAttribute("Closing") then
						btn.Position = UDim2.new(0.5, m.x0 + (m.x1 - m.x0) * e, 0.5, m.y0 + (m.y1 - m.y0) * e)
						btn.Rotation = m.r0 + (m.r1 - m.r0) * e
						if t >= 1 then m.slot:SetAttribute("Closing", nil) end
					end
				end
			end
			return t >= 1 or live == 0
		end)
	end
	return removedCount
end

return M
