--[[
	Client/ConfettiFX.lua
	A short gold and purple confetti burst for a cleared round (spec in Engine/Confetti, tested). One Heartbeat loop moves every
	piece, nothing takes input, all pieces are gone after about 3 s. Calm mode (Reduce Motion / Reduce Shake) draws nothing.

	burst(screenGui, big) -> number of pieces drawn
	clearAll() -> number of bursts removed   (called when a full screen page opens or closes: Shop, Round Select, Haggle)

	Cleanup never depends on the Heartbeat loop alone: FxLoop pauses under a full screen page (Shop, Round Select), which used to
	freeze a burst in mid air and leave it drawn. So every burst also has a task.delay hard timer that destroys it, and clearAll
	destroys every live burst on a screen change.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Confetti = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Confetti"))
local ClientSettings = require(script.Parent.ClientSettings)

local M = {}
local LIFE = Confetti.LIFE
local HARD_LIFE = LIFE + Confetti.MAX_DELAY + 0.6 -- the hard timer: always after the last piece has faded
local live = {} -- holder -> true, every burst still drawn

local function remove(holder)
	live[holder] = nil
	if holder.Parent ~= nil then holder:Destroy() end
end

function M.clearAll()
	local n = 0
	for holder in pairs(live) do
		remove(holder)
		n = n + 1
	end
	return n
end

function M.liveCount()
	local n = 0
	for _ in pairs(live) do n = n + 1 end
	return n
end

function M.burst(screenGui, big, z) -- z: ZIndex of the burst (default 54); the round banner passes 11 so it falls under every plate
	local calm = ClientSettings.get("reduceShake") == true
	local n = Confetti.count(calm, ClientSettings.get("animSpeed") == "fast", big == true)
	if n == 0 or not screenGui then return 0 end
	local holder = Instance.new("Frame")
	holder.Name = "ConfettiBurst"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Active = false
	holder.ZIndex = z or 54 -- under the reward plate (55)
	holder.Parent = screenGui
	live[holder] = true
	task.delay(HARD_LIFE, function() remove(holder) end) -- runs even while FxLoop is paused or a tween was cancelled
	local spec = Confetti.pieces(n, math.floor(os.clock() * 1000))
	local parts = {}
	for i, p in ipairs(spec) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.Active = false
		f.BackgroundColor3 = Color3.fromRGB(p.color[1], p.color[2], p.color[3])
		f.Size = UDim2.fromOffset(p.size, math.max(4, math.floor(p.size * 0.6)))
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.ZIndex = z or 54
		f.Visible = false
		f.Parent = holder
		parts[i] = f
	end
	local t0 = os.clock()
	require(script.Parent.FxLoop).add(function()
		local t = os.clock() - t0
		if t > LIFE + 0.3 or not holder.Parent then
			remove(holder)
			return true
		end
		local h = holder.AbsoluteSize.Y
		for i, p in ipairs(spec) do
			local f = parts[i]
			local lt = t - p.delay
			if lt >= 0 and lt <= LIFE then
				f.Visible = true
				f.Position = UDim2.new(p.x, p.vx * lt, 0, h * 0.18 + p.vy * lt + 0.5 * Confetti.GRAVITY * lt * lt)
				f.Rotation = p.spin * lt
				f.BackgroundTransparency = math.max(0, (lt / LIFE - 0.6) / 0.4)
			else
				f.Visible = false
			end
		end
	end)
	return n
end

return M
