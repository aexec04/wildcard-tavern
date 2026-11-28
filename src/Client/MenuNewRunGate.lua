--[[
	Client/MenuNewRunGate.lua
	Hides the main menu's "New Run..." button until the first hand has been played (Engine/NewRunGate). The button still exists, so RunSetup,
	the tutorial and DebugGoto keep their reference; it is only not visible. Panels that hide and restore menu pieces cannot bring it back early.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Gate = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("NewRunGate"))

local M = {}
local wired = {}

function M.update(state, button)
	if not button or not state or not state.profileStats then return end
	local show = Gate.show(state.profileStats)
	button:SetAttribute("GatedOff", not show)
	if not wired[button] then
		wired[button] = true
		button:GetPropertyChangedSignal("Visible"):Connect(function()
			if button.Visible and button:GetAttribute("GatedOff") then button.Visible = false end
		end)
	end
	if not show then
		button.Visible = false
	elseif not button.Visible then
		button.Visible = true
	end
end

return M
