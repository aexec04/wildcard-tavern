--[[
	Client/BossPresenceFX.lua
	Boss Round presentation on the Concept T play screen (numbers in Engine/BossPresence, tested): a dark red plate with the boss
	name and one line rule slides in under the Round banner (clear of the Patron row), a slow red pulse breathes on the room
	edges, and a boss clear fires the big confetti. The plate and the edge pulse never take input. Calm mode (Reduce Motion /
	Reduce Shake) shows the plate in place with no slide and no pulse; Fast speed skips the slide.

	show(root, boss)   hide()   fanfare(root)
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local BossPresence = require(Engine:WaitForChild("BossPresence"))
local Layout = require(Engine:WaitForChild("ConceptTLayout"))
local ClientSettings = require(script.Parent.ClientSettings)

local M = {}
local plate, edges, conn

local function calm() return ClientSettings.get("reduceShake") == true end
local function fast() return ClientSettings.get("animSpeed") == "fast" end

function M.hide()
	if conn then conn.cancel(); conn = nil end
	if plate then plate:Destroy(); plate = nil end
	if edges then edges:Destroy(); edges = nil end
end

function M.show(root, boss)
	M.hide()
	if not root or type(boss) ~= "table" then return end
	-- the Gameplay v2 table shows the boss once (intro, then one slim rule plate in Gameplay2MomentsFX): no second red plate here
	local g2 = root:FindFirstChild("Gameplay2")
	if g2 and g2:IsA("GuiObject") and g2.Visible then return end
	-- no red name and rule plate any more: the one rule chip on the table (Gameplay2MomentsFX) is the only place the rule is read
	if BossPresence.pulse(0, calm()) then
		-- one smooth gradient frame per edge (SmoothVignette), tinted red; its strength follows the sine
		local v = require(script.Parent.SmoothVignette).build(root, {
			name = "BossEdgePulse", zIndex = 3, color = Color3.fromRGB(150, 20, 24),
			left = { strength = 0.16, extent = 0.16 }, right = { strength = 0.16, extent = 0.16 },
			top = { strength = 0.16, extent = 0.14 }, bottom = { strength = 0.16, extent = 0.14 },
		})
		edges = v.holder
		local t0 = os.clock()
		conn = require(script.Parent.FxLoop).add(function()
			local a = BossPresence.pulse(os.clock() - t0, calm())
			if not a or not edges or not edges.Parent then return end
			for edge in pairs(v.frames) do v.setStrength(edge, a) end
		end, 1 / 30)
	end
end

-- the stronger clear when the boss falls: the big confetti burst (none in Calm mode)
function M.fanfare(root)
	M.hide()
	local f = BossPresence.fanfare(calm(), fast())
	if f and root then pcall(function() require(script.Parent.ConfettiFX).burst(root, f.big) end) end
end

return M
