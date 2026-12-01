--[[
	Client/ActionRowGate.lua
	Keeps the Play Hand / Discard row (GameRoot.Actions, with its painted plates, KitLabel words, PlateLabel and FX labels) off every
	screen but the round. The words sit at a high ZIndex, so under ZIndexBehavior Global they floated over the Shop's own picture
	(DebugGoto shop:6:classic_tavern showed "Play Hand" and "Discard" over the green table). The rule is Engine/Gameplay2Layout.actionRowShown.

	ActionRowGate.sync(actionFrame, phase)  hides the row while the phase is not "playing", shows it again (only if this gate hid it, and
	                                        never while the Run Over screen has it parked) when the round is back. No tween, so Calm mode is the same.
	The row is also kept hidden if another module turns it back on while the phase still says it must stay hidden.
]]

local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local Layout = require(Engine:WaitForChild("Gameplay2Layout"))

local ActionRowGate = {}

local phases = setmetatable({}, { __mode = "k" }) -- actionFrame -> last phase seen

local function apply(frame)
	if not (frame and frame.Parent) then return end
	if Layout.actionRowShown(phases[frame]) then
		if frame:GetAttribute("ActionRowGated") == true then
			frame:SetAttribute("ActionRowGated", nil)
			if frame:GetAttribute("RunOverParked") == nil then frame.Visible = true end
		end
	elseif frame.Visible then
		frame:SetAttribute("ActionRowGated", true)
		frame.Visible = false
	end
end

function ActionRowGate.sync(frame, phase)
	if not frame then return end
	phases[frame] = phase
	if not frame:GetAttribute("ActionRowGateWired") then
		frame:SetAttribute("ActionRowGateWired", true)
		frame:GetPropertyChangedSignal("Visible"):Connect(function() -- another module showing the row off the table is undone at once
			if frame.Visible and not Layout.actionRowShown(phases[frame]) then apply(frame) end
		end)
	end
	apply(frame)
end

return ActionRowGate
