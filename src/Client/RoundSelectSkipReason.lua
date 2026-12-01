--[[
	Client/RoundSelectSkipReason.lua
	The short line on the current Round Select card that takes the place of the Skip button when skipping is not allowed
	("Boss rounds cannot be skipped"), so the player is never left wondering. The words come from Engine/SkipPlate.status.
	Plain text on the card's dark foot, in the Skip button's rect: no plate, no border.
	build(panel, skipRow) -> TextLabel   one per card; skipRow = { bottom, h } from Engine/RoundSelectLayout.offsets
	apply(entry, state, isCurrent)       shows the line on the current card when there is no Skip, hides it otherwise
]]

local SkipPlate = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SkipPlate"))

local M = {}

function M.build(panel, skipRow)
	skipRow = type(skipRow) == "table" and skipRow or { bottom = 10, h = SkipPlate.HEIGHT }
	local label = Instance.new("TextLabel")
	label.Name = "SkipReason"
	label.Size = UDim2.new(1, -20, 0, skipRow.h)
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -skipRow.bottom)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 15
	label.TextWrapped = true
	label.TextColor3 = Color3.fromRGB(235, 222, 195)
	label.TextStrokeTransparency = 0.4
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Text = ""
	label.ZIndex = 11
	label.Visible = false
	label.Parent = panel
	return label
end

function M.apply(entry, state, isCurrent)
	local allowed, why = SkipPlate.status(state)
	entry.skipReason.Visible = isCurrent and not allowed
	entry.skipReason.Text = why or ""
end

return M
